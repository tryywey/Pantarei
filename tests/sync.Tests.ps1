$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$project = Split-Path $PSScriptRoot -Parent
. "$project\sync-safety.ps1"
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('pantarei-security-test-' + [guid]::NewGuid().ToString('N'))
$repo = Join-Path $fixture 'repo'; $source = Join-Path $fixture 'source'
$passes = 0; $peak = 0
function Check([bool]$Condition, [string]$Name) {
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passes++; Write-Host "PASS: $Name"
}
function Reject([scriptblock]$Action, [string]$Pattern, [string]$Name) {
    $rejected = $false
    try { & $Action | Out-Null } catch { $rejected = $_.Exception.Message -match $Pattern }
    Check $rejected $Name
}
function Snapshot([string]$Root) {
    $lines = foreach ($p in Get-ChildItem -LiteralPath $Root -File -Recurse -Force | Sort-Object FullName) {
        $rel = $p.FullName.Substring($Root.Length + 1)
        # Git reads may refresh implementation-specific stat data; compare the index separately.
        if ($rel -like '.git\*') { continue }
        "$rel`t$(Get-Hash $p.FullName)"
    }
    Get-TextHash ($lines -join "`n")
}
function Approve {
    $state = Get-SourceState $source
    $jars = @($state.Jars.Keys | Sort-Object | ForEach-Object { @{ file=$_; sha256=$state.Jars[$_] } })
    $manifest = @{ schema=1; approvedBy='synthetic test only'; baseline='synthetic fixture'; source=$source; baseCommit=$head; sourceContentSha256=$state.ContentSha256; jars=$jars }
    Write-Utf8 "$fixture\approval.json" ($manifest | ConvertTo-Json -Depth 6)
}
try {
    foreach ($dir in @("$repo\mods","$source\mods","$source\config","$source\kubejs\config")) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    foreach ($name in @('sync.ps1','sync-safety.ps1','sync-candidate.ps1','personal-configs.json','.packwizignore')) { Copy-Item -LiteralPath "$project\$name" -Destination $repo }
    $syncSource = [IO.File]::ReadAllText("$repo\sync.ps1")
    $syncParameters = @((Get-Command "$repo\sync.ps1").Parameters.Keys)
    Check (-not ($syncParameters -contains 'Publish') -and -not ($syncParameters -contains 'Message')) 'sync exposes no publication parameters'
    Check (-not ($syncSource -match '(?i)git[^\r\n]*[''"](commit|push)[''"]')) 'sync contains no automatic Git commit or push command'
    Write-Utf8 "$repo\download-policy.json" '{"preferModrinth":[],"directJars":[]}'
    Copy-Item -LiteralPath "$project\pack.toml" -Destination $repo
    Write-Utf8 "$repo\index.toml" "hash-format = `"sha256`"`n"
    Write-Utf8 "$repo\mods\raw.jar" 'AAAA'
    Write-Utf8 "$source\mods\raw.jar" 'BBBB'
    Write-Utf8 "$repo\mods\obsolete.jar" 'old'
    Write-Utf8 "$source\mods\added.jar" 'new'
    Write-Utf8 "$source\mods\tracked.jar" 'tracked-content'
    $sha1 = (Get-FileHash -LiteralPath "$source\mods\tracked.jar" -Algorithm SHA1).Hash.ToLowerInvariant()
    Write-Utf8 "$repo\mods\tracked.pw.toml" "name = `"Tracked`"`nfilename = `"tracked.jar`"`nside = `"both`"`n[download]`nhash-format = `"sha1`"`nhash = `"$sha1`"`nurl = `"https://example.invalid/tracked.jar`"`n"
    $metadataBefore = Get-Hash "$repo\mods\tracked.pw.toml"
    Write-Utf8 "$source\config\demo-client.toml" 'personal = true'
    Write-Utf8 "$source\config\demo-server.toml" 'gameplay = true'
    # A marker file, not an authentication credential or a copy of real configuration.
    Write-Utf8 "$source\kubejs\config\web_server.json" '{}'
    Invoke-Checked 'git' @('-C',$repo,'init','--quiet')
    # Borrow existing baseline objects read-only; create no commits and copy no pack.
    $objects = & git -C $project rev-parse --path-format=absolute --git-path objects
    if ($LASTEXITCODE) { throw 'Cannot locate baseline object store.' }
    Write-Utf8 "$repo\.git\objects\info\alternates" ($objects.Replace('\','/') + "`n")
    $head = & git -C $project rev-parse HEAD
    Invoke-Checked 'git' @('-C',$repo,'update-ref','HEAD',$head)
    Invoke-Checked 'git' @('-C',$repo,'read-tree','HEAD')
    Approve
    $draft = Get-Content -LiteralPath "$fixture\approval.json" -Raw | ConvertFrom-Json
    $draft.approvedBy = ''
    Reject { Assert-Approval $draft $source (Get-SourceState $source) $head } 'Approval requires' 'approval without a human reviewer is rejected'
    Check ((Test-SensitivePath 'kubejs/config/WEB_SERVER.JSON') -and (Test-SensitivePath 'kubejs\config\web_server.json.bak') -and (Test-SensitivePath 'config/web_server.json/child') -and -not (Test-SensitivePath 'config/notes.txt')) 'sensitive path aliases are rejected case-insensitively'
    Check ((-not (Test-PackPath 'config/../../secret')) -and (-not (Test-PackPath 'config\secret')) -and (-not (Test-PackPath 'C:/outside')) -and (-not (Test-PackPath '../config/x')) -and (Test-PackPath 'config/demo-client.toml')) 'path traversal and foreign paths are rejected'
    $before = Snapshot $repo; $sourceBefore = Snapshot $source; $indexBefore = Get-Hash "$repo\.git\index"
    function Invoke-WebRequest { throw 'Dry run attempted network access.' }
    function Invoke-RestMethod { throw 'Dry run attempted network access.' }
    $plan = @(& "$repo\sync.ps1" -Source $source -DryRun -SkipDetection) -join "`n"
    Check (($before -ceq (Snapshot $repo)) -and ($sourceBefore -ceq (Snapshot $source)) -and ($indexBefore -ceq (Get-Hash "$repo\.git\index"))) 'dry run preserves source, repository bytes and Git index'
    Check ($plan -match 'Added mod: added.jar' -and $plan -match 'Removed mod: obsolete.jar' -and $plan -match 'Replaced mod contents: raw.jar') 'dry run reports additions, removals and same-filename content changes'
    Check ($plan -match 'Preserved configuration default' -and $plan -match 'Changed managed file' -and $plan -match 'Excluded path \(contents unread\): kubejs/config/web_server.json' -and $plan -match 'Handling added.jar: direct JAR') 'dry run reports config policy, exclusions and handling without network'
    Reject { & "$repo\sync.ps1" -Source $source -SkipDetection } 'requires explicit -Source and a reviewed -Approval' 'apply without approval is rejected'
    Remove-Item Function:\Invoke-WebRequest,Function:\Invoke-RestMethod
    $headBeforeApply = & git -C $repo rev-parse HEAD
    $applyOutput = @(& "$repo\sync.ps1" -Source $source -SkipDetection -Approval "$fixture\approval.json")
    $candidateMeasurement = ($applyOutput | Where-Object { $_ -like 'Candidate applied.*' }) -join ''
    Write-Host "MEASUREMENT: $candidateMeasurement"
    Check ((Get-Content -LiteralPath "$repo\mods\raw.jar" -Raw) -ceq 'BBBB' -and (Test-Path "$repo\mods\added.jar") -and -not (Test-Path "$repo\mods\obsolete.jar")) 'candidate applies hash-based replacement, addition and removal'
    Check (((& git -C $repo rev-parse HEAD) -ceq $headBeforeApply) -and -not (@(& git -C $repo diff --cached --name-only).Count)) 'approved apply neither commits nor stages'
    Check (-not (Test-Path "$repo\kubejs\config\web_server.json")) 'sensitive path is excluded from mirroring and candidate'
    Check ((Get-Hash "$repo\mods\tracked.pw.toml") -ceq $metadataBefore -and -not (Test-Path "$repo\mods\tracked.jar")) 'matching metadata bytes remain unchanged and metadata-backed'
    $index = Get-Content -LiteralPath "$repo\index.toml" -Raw
    Check ($index -match '(?s)file = "config/demo-client.toml"[^\[]+preserve = true' -and $index -notmatch '(?s)file = "config/demo-server.toml"[^\[]+preserve = true') 'personal defaults preserved; gameplay managed'
    Check ($index -notmatch 'web_server') 'sensitive path absent from generated Packwiz index'
    Check ((Get-Content -LiteralPath "$repo\.packwizignore" -Raw) -match 'dryrun-report\.txt') 'dry-run report is excluded from distribution input'
    # Exercise real Packwiz ignore semantics on synthetic sidecars; normal packs must remain eligible.
    $ignoreFixture = Join-Path $fixture 'ignore-fixture'
    New-Item -ItemType Directory -Path "$ignoreFixture\resourcepacks\sub" -Force | Out-Null
    Copy-Item -LiteralPath "$project\pack.toml","$project\.packwizignore" -Destination $ignoreFixture
    Write-Utf8 "$ignoreFixture\index.toml" "hash-format = `"sha256`"`n"
    foreach ($name in @('example.zip.rpo','EXAMPLE.ZIP.RPO','Mixed.Zip.Rpo','normal.zip','normal2.ZIP')) { Write-Utf8 "$ignoreFixture\resourcepacks\$name" 'synthetic' }
    Write-Utf8 "$ignoreFixture\resourcepacks\sub\nested.ZIP.RPO" 'synthetic'
    Push-Location $ignoreFixture
    try { Invoke-Checked 'packwiz' @('refresh') } finally { Pop-Location }
    $ignoreIndex = Get-Content -LiteralPath "$ignoreFixture\index.toml" -Raw
    Check ($ignoreIndex -match 'resourcepacks/normal\.zip' -and $ignoreIndex -match 'resourcepacks/normal2\.ZIP' -and $ignoreIndex -notmatch '(?i)resourcepacks/[^"]*\.zip\.rpo') 'resource-pack sidecar exclusion is case-insensitive and keeps normal packs'
    Assert-Distribution $repo
    $safeIndex = [IO.File]::ReadAllText("$repo\index.toml")
    try {
        Write-Utf8 "$repo\index.toml" ($safeIndex + "`n[[files]]`nfile = `"kubejs/config/web_server.json`"`nhash = `"$('0'*64)`"`n")
        Reject { Assert-Distribution $repo } 'Sensitive, excluded, duplicate or unsupported indexed path' 'sensitive path in index is rejected before reading'
    } finally { Write-Utf8 "$repo\index.toml" $safeIndex }
    Assert-Distribution $repo
    $before = Snapshot $repo
    & "$repo\sync.ps1" -Source $source -SkipDetection -Approval "$fixture\approval.json" | Out-Null
    Check ($before -ceq (Snapshot $repo)) 'repeated candidate preparation is stable'
    # Inject a synthetic tracked sensitive candidate; do not use an auth value.
    New-Item -ItemType Directory -Path "$repo\kubejs\config" -Force | Out-Null
    Write-Utf8 "$repo\kubejs\config\web_server.json" '{}'
    Reject { Assert-Distribution $repo } 'Sensitive path' 'tracked sensitive candidate is rejected even when not indexed'
    Remove-Item -LiteralPath "$repo\kubejs\config\web_server.json"
    Write-Utf8 "$source\config\demo-server.toml" 'gameplay = false'
    Approve
    $before = Snapshot $repo; $indexBefore = Get-Hash "$repo\.git\index"
    function packwiz { $global:LASTEXITCODE = 9 }
    Reject { & "$repo\sync.ps1" -Source $source -SkipDetection -Approval "$fixture\approval.json" } 'packwiz failed' 'candidate validation failure stops apply'
    Remove-Item Function:\packwiz
    Check (($before -ceq (Snapshot $repo)) -and ($indexBefore -ceq (Get-Hash "$repo\.git\index"))) 'failed candidate preserves repository bytes and index'
    function packwiz { $global:LASTEXITCODE = 0 }
    Reject { & "$repo\sync.ps1" -Source $source -SkipDetection -Approval "$fixture\approval.json" } 'Candidate index content hash mismatch' 'successful tool exit with invalid candidate content is rejected'
    Remove-Item Function:\packwiz
    Check (($before -ceq (Snapshot $repo)) -and ($indexBefore -ceq (Get-Hash "$repo\.git\index"))) 'candidate integrity validation failure preserves repository bytes and index'
    Write-Utf8 "$source\mods\unexpected.jar" 'unexpected'
    Reject { & "$repo\sync.ps1" -Source $source -SkipDetection -Approval "$fixture\approval.json" } 'Unexpected source' 'unapproved source inventory rejected'
    Remove-Item -LiteralPath "$source\mods\unexpected.jar"
    $approvedJar = [IO.File]::ReadAllText("$source\mods\raw.jar")
    Write-Utf8 "$source\mods\raw.jar" 'CCCC'
    Reject { & "$repo\sync.ps1" -Source $source -SkipDetection -Approval "$fixture\approval.json" } 'Unexpected source' 'same-filename unapproved JAR contents rejected'
    Write-Utf8 "$source\mods\raw.jar" $approvedJar
    Remove-Item -LiteralPath "$source\mods\added.jar"
    Reject { & "$repo\sync.ps1" -Source $source -SkipDetection -Approval "$fixture\approval.json" } 'Unexpected source' 'unapproved removed JAR rejected'
    Write-Utf8 "$source\mods\added.jar" 'new'
    $approvedConfig = [IO.File]::ReadAllText("$source\config\demo-client.toml")
    Write-Utf8 "$source\config\demo-client.toml" 'personal = false'
    Reject { & "$repo\sync.ps1" -Source $source -SkipDetection -Approval "$fixture\approval.json" } 'Unexpected source content' 'changed source configuration invalidates approval'
    Write-Utf8 "$source\config\demo-client.toml" $approvedConfig
    Write-Utf8 "$repo\unrelated.txt" 'unrelated'
    Invoke-Checked 'git' @('-C',$repo,'add','--','unrelated.txt')
    $indexBefore = Get-Hash "$repo\.git\index"
    Reject { & "$repo\sync.ps1" -Source $source -SkipDetection -Approval "$fixture\approval.json" } 'Existing staged changes' 'unrelated staged file rejected before apply'
    Check ($indexBefore -ceq (Get-Hash "$repo\.git\index")) 'rejected apply leaves staged changes untouched'
    Invoke-Checked 'git' @('-C',$repo,'read-tree','HEAD')
    $wrongSource = Get-Content "$fixture\approval.json" -Raw | ConvertFrom-Json
    $wrongSource.source = Join-Path $fixture 'unapproved-instance'
    Reject { Assert-Approval $wrongSource $source (Get-SourceState $source) $head } 'source or base commit' 'approval for another instance is rejected'
    $build = Join-Path $fixture 'builder'
    New-Item -ItemType Directory -Path "$build\windows","$build\installer-assets" -Force | Out-Null
    Copy-Item "$project\build-installer.ps1","$project\pack.toml" -Destination $build
    foreach ($name in @('Pantarei.Core.ps1','Pantarei.Update.ps1','Pantarei.Run.ps1')) { Copy-Item "$project\windows\$name" -Destination "$build\windows" }
    Write-Utf8 "$build\installer-assets\Pantarei.png" 'synthetic icon'
    function Invoke-WebRequest { param([switch]$UseBasicParsing,[string]$Uri,[string]$OutFile) Write-Utf8 $OutFile 'checksum mismatch fixture' }
    Reject { & "$build\build-installer.ps1" } 'checksum' 'Prism builder rejects bootstrap checksum mismatch'
    Check (-not (Test-Path "$build\dist\Pantarei-Installer.zip") -and -not @(Get-ChildItem "$build\.build" -Recurse -File).Count) 'checksum mismatch leaves no installer or bootstrap partial'
    Remove-Item Function:\Invoke-WebRequest
    $peak = (Get-ChildItem $fixture -Recurse -File -Force | Measure-Object Length -Sum).Sum
    Check ($peak -lt 5MB) 'synthetic fixture disk usage stays under 5 MiB'
    Write-Host "RESULT: $passes checks passed. Fixture bytes before cleanup: $peak. Candidate + backup runtime cap: 512 MiB. No commits, pushes, real-instance sync or pack downloads."
} finally {
    $resolved = [IO.Path]::GetFullPath($fixture)
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    if (-not $resolved.StartsWith($tempRoot + '\pantarei-security-test-', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe fixture cleanup path.' }
    if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}

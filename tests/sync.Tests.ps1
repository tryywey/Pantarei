$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$project = Split-Path $PSScriptRoot -Parent
. "$project\sync-safety.ps1"
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('pantarei-sync-test-' + [guid]::NewGuid().ToString('N'))
$repo = Join-Path $fixture 'repo'; $source = Join-Path $fixture 'source'
$passes = 0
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
        if ($rel -like '.git\*' -or (Test-SensitivePath $rel)) { continue }
        "$rel`t$(Get-Hash $p.FullName)"
    }
    Get-TextHash ($lines -join "`n")
}
try {
    foreach ($dir in @("$repo\mods","$repo\config","$repo\resourcepacks","$repo\kubejs\config","$source\mods","$source\config","$source\resourcepacks","$source\kubejs\config")) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    foreach ($name in @('sync.ps1','sync-safety.ps1','sync-candidate.ps1','personal-configs.json','.packwizignore','.gitignore','pack.toml')) { Copy-Item -LiteralPath "$project\$name" -Destination $repo }
    $syncSource = [IO.File]::ReadAllText("$repo\sync.ps1")
    $syncParameters = @((Get-Command "$repo\sync.ps1").Parameters.Keys)
    Check (-not ($syncParameters -contains 'Approval') -and $syncSource -match 'PrismLauncher\\instances\\Pantarei\\minecraft' -and $syncSource -match '16GB') 'sync has a default Prism source, no Approval manifest and a 16 GiB budget'
    Check (($syncParameters -contains 'Yes') -and ($syncParameters -contains 'Force')) 'sync exposes -Yes and -Force automation switches'
    Check (-not ($syncSource -match '(?i)git[^\r\n]*[''"](commit|push)[''"]')) 'sync contains no automatic Git commit or push command'
    Write-Utf8 "$repo\download-policy.json" '{"preferModrinth":[],"directJars":["direct-*.jar"]}'
    Write-Utf8 "$repo\index.toml" "hash-format = `"sha256`"`n"
    # Keep the synthetic pack's index hash consistent with its initial index.
    $indexHash = Get-Hash "$repo\index.toml"
    $pack = [IO.File]::ReadAllText("$repo\pack.toml")
    $pack = [regex]::Replace($pack, '(?m)^hash\s*=\s*"[a-fA-F0-9]+"', "hash = `"$indexHash`"")
    Write-Utf8 "$repo\pack.toml" $pack
    Write-Utf8 "$repo\mods\raw.jar" 'AAAA'
    Write-Utf8 "$source\mods\raw.jar" 'BBBB'
    Write-Utf8 "$repo\mods\obsolete.jar" 'old'
    Write-Utf8 "$source\mods\added.jar" 'new'
    Write-Utf8 "$source\mods\direct-mod.jar" 'direct-content'
    Write-Utf8 "$source\mods\tracked.jar" 'tracked-content'
    $sha1 = (Get-FileHash -LiteralPath "$source\mods\tracked.jar" -Algorithm SHA1).Hash.ToLowerInvariant()
    Write-Utf8 "$repo\mods\tracked.pw.toml" "name = `"Tracked`"`nfilename = `"tracked.jar`"`nside = `"both`"`n[download]`nhash-format = `"sha1`"`nhash = `"$sha1`"`nurl = `"https://example.invalid/tracked.jar`"`n"
    $metadataBefore = Get-Hash "$repo\mods\tracked.pw.toml"
    Write-Utf8 "$source\config\demo-client.toml" 'personal = true'
    Write-Utf8 "$source\config\demo-server.toml" 'gameplay = true'
    Write-Utf8 "$source\resourcepacks\keep.zip" 'resource'
    Write-Utf8 "$source\resourcepacks\new.zip" 'new-resource'
    Write-Utf8 "$source\options.txt" 'synthetic options'
    # Synthetic marker only; this is never a real credential and its contents must not be printed.
    $secretMarker = 'SYNTHETIC-NOT-A-REAL-CREDENTIAL'
    Write-Utf8 "$source\kubejs\config\web_server.json" $secretMarker
    Write-Utf8 "$repo\kubejs\config\web_server.json" $secretMarker
    Write-Utf8 "$repo\resourcepacks\keep.zip" 'resource'
    Write-Utf8 "$repo\resourcepacks\old.zip.rpo" 'stale-sidecar'
    Write-Utf8 "$source\resourcepacks\source.zip.rpo" 'source-sidecar'
    Invoke-Checked 'git' @('-C',$repo,'init','--quiet')
    Invoke-Checked 'git' @('-C',$repo,'read-tree','--empty')
    Check ((Test-SensitivePath 'kubejs/config/WEB_SERVER.JSON') -and (Test-SensitivePath 'kubejs\config\web_server.json.bak') -and (Test-SensitivePath 'config/web_server.json/child') -and -not (Test-SensitivePath 'config/notes.txt')) 'sensitive path aliases are rejected case-insensitively'
    Check ((Test-SidecarPath 'resourcepacks/a.zip.rpo') -and (Test-SidecarPath 'resourcepacks/A.ZIP.RPO') -and -not (Test-SidecarPath 'resourcepacks/a.zip')) 'resource-pack sidecar detection is case-insensitive'
    Check ((-not (Test-PackPath 'config/../../secret')) -and (-not (Test-PackPath 'config\secret')) -and (-not (Test-PackPath 'C:/outside')) -and (-not (Test-PackPath '../config/x')) -and (Test-PackPath 'config/demo-client.toml')) 'path traversal and foreign paths are rejected'
    Check (-not (Get-PackFiles $repo).ContainsKey('kubejs/config/web_server.json')) 'sensitive path is excluded from pack file enumeration'
    $before = Snapshot $repo; $sourceBefore = Snapshot $source; $indexBefore = Get-Hash "$repo\.git\index"
    function Invoke-WebRequest { throw 'Dry run attempted network access.' }
    function Invoke-RestMethod { throw 'Dry run attempted network access.' }
    $plan = (& "$repo\sync.ps1" -Source $source -DryRun -SkipDetection) -join "`n"
    Check (($before -ceq (Snapshot $repo)) -and ($sourceBefore -ceq (Snapshot $source)) -and ($indexBefore -ceq (Get-Hash "$repo\.git\index"))) 'dry run preserves source, repository bytes and Git index'
    Check ($plan -match 'Added mod: added.jar' -and $plan -match 'Removed mod: obsolete.jar' -and $plan -match 'Replaced mod contents: raw.jar') 'dry run reports additions, removals and same-filename content changes'
    Check ($plan -match 'Preserved configuration default' -and $plan -match 'Changed managed file' -and $plan -match 'Excluded credential path present' -and $plan -notmatch [regex]::Escape($secretMarker) -and $plan -notmatch 'web_server') 'dry run reports policy without reading or printing the credential path or contents'
    Check ($plan -match 'Removed resource-pack sidecar: resourcepacks/old\.zip\.rpo' -and $plan -match 'Summary:') 'dry run reports sidecar cleanup and a short summary'
    Check ($plan -match 'Handling added\.jar: direct JAR') 'dry run reports direct-JAR handling without network'
    Remove-Item Function:\Invoke-WebRequest,Function:\Invoke-RestMethod
    $applyOutput = (& "$repo\sync.ps1" -Source $source -SkipDetection -Yes) -join "`n"
    Check ((Get-Content -LiteralPath "$repo\mods\raw.jar" -Raw) -ceq 'BBBB' -and (Test-Path "$repo\mods\added.jar") -and -not (Test-Path "$repo\mods\obsolete.jar")) 'apply performs hash-based replacement, addition and removal'
    Check (-not (@(& git -C $repo diff --cached --name-only).Count)) 'apply does not stage or commit anything'
    Check (((Get-Content -LiteralPath "$repo\kubejs\config\web_server.json" -Raw) -ceq $secretMarker) -and ((Get-Content -LiteralPath "$source\kubejs\config\web_server.json" -Raw) -ceq $secretMarker)) 'credential file is untouched in repository and source and never copied into the candidate'
    Check ((Get-Hash "$repo\mods\tracked.pw.toml") -ceq $metadataBefore -and -not (Test-Path "$repo\mods\tracked.jar")) 'matching metadata bytes remain unchanged and metadata-backed'
    $index = Get-Content -LiteralPath "$repo\index.toml" -Raw
    Check ($index -match '(?s)file = "config/demo-client.toml"[^\[]+preserve = true' -and $index -notmatch '(?s)file = "config/demo-server.toml"[^\[]+preserve = true') 'personal defaults preserved; gameplay managed'
    Check ($index -notmatch '(?i)web_server|\.zip\.rpo') 'credential and sidecar paths absent from generated Packwiz index'
    Check (-not (Test-Path "$repo\resourcepacks\old.zip.rpo") -and -not (Test-Path "$repo\resourcepacks\source.zip.rpo") -and (Test-Path "$source\resourcepacks\source.zip.rpo") -and (Test-Path "$source\resourcepacks\keep.zip")) 'stale and source sidecars removed from repository while Prism source stays intact'
    Check ((Test-Path "$repo\resourcepacks\new.zip") -and (Get-Content "$repo\resourcepacks\new.zip" -Raw) -ceq 'new-resource') 'normal resource packs are mirrored'
    Check ((Get-Content "$repo\pack.toml" -Raw) -match '(?m)^version = "0\.5\.1"' -and (Get-Content "$repo\pack.toml" -Raw) -match '(?m)^minecraft = "1\.21\.1"' -and (Get-Content "$repo\pack.toml" -Raw) -match '(?m)^neoforge = "21\.1\.265"') 'protected pack and loader versions are unchanged'
    Check ($applyOutput -match 'Applied \d+ file change' -and $applyOutput -match 'sidecars removed from the repository') 'apply prints a concise completion summary'
    $before = Snapshot $repo
    & "$repo\sync.ps1" -Source $source -SkipDetection -Yes | Out-Null
    Check ($before -ceq (Snapshot $repo)) 'repeated synchronization is stable'
    Write-Utf8 "$source\config\demo-server.toml" 'gameplay = false'
    $before = Snapshot $repo; $indexBefore = Get-Hash "$repo\.git\index"
    function packwiz { $global:LASTEXITCODE = 9 }
    Reject { & "$repo\sync.ps1" -Source $source -SkipDetection -Yes } 'packwiz failed' 'candidate validation failure stops apply'
    Remove-Item Function:\packwiz
    Check (($before -ceq (Snapshot $repo)) -and ($indexBefore -ceq (Get-Hash "$repo\.git\index"))) 'failed candidate preserves repository bytes and index'
    Invoke-Checked 'git' @('-C',$repo,'add','-f','--','kubejs/config/web_server.json')
    Reject { & "$repo\sync.ps1" -Source $source -DryRun -SkipDetection } 'tracked by Git' 'tracked sensitive path is rejected by path without reading its contents'
    Write-Host "RESULT: $passes checks passed. Synthetic fixture only; no commits, pushes, network or real-instance sync."
} finally {
    $resolved = [IO.Path]::GetFullPath($fixture)
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    if (-not $resolved.StartsWith($tempRoot + '\pantarei-sync-test-', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe fixture cleanup path.' }
    if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}

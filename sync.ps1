[CmdletBinding()]
param(
    [string]$Source = 'C:\Users\ADMIN\AppData\Roaming\PrismLauncher\instances\Pantarei\minecraft',
    [switch]$SkipDetection,
    [switch]$DryRun,
    [string]$Approval
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot\sync-safety.ps1"
. "$PSScriptRoot\sync-candidate.ps1"
$repo = [IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\')
$explicitSource = $PSBoundParameters.ContainsKey('Source')
$Source = (Resolve-Path -LiteralPath $Source).Path.TrimEnd('\')
if ($Source -ieq $repo -or $Source.StartsWith($repo + '\', [StringComparison]::OrdinalIgnoreCase) -or $repo.StartsWith($Source + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Source and repository must be separate directories.' }
foreach ($root in @($Source,$repo)) {
    $cursor = Get-Item -LiteralPath $root -Force
    while ($null -ne $cursor) {
        if ($cursor.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Source/repository ancestors must not be reparse points.' }
        $cursor = $cursor.Parent
    }
}
foreach ($required in @('mods','config')) { if (-not (Test-Path -LiteralPath (Join-Path $Source $required) -PathType Container)) { throw "Invalid source: missing $required." } }
$gitRoot = & git -C $repo rev-parse --show-toplevel
if ($LASTEXITCODE -ne 0 -or [IO.Path]::GetFullPath($gitRoot).TrimEnd('\') -ine $repo) { throw 'Invalid pack repository root.' }
$head = & git -C $repo rev-parse HEAD
if ($LASTEXITCODE -ne 0) { throw 'Repository must have a baseline commit.' }
$state = Get-SourceState $Source
$before = Get-PackFiles $repo
$beforeHashes = @{}
foreach ($path in $before.Keys) { $beforeHashes[$path] = Get-Hash $before[$path] }
$policy = Get-Content -LiteralPath "$repo\personal-configs.json" -Raw | ConvertFrom-Json
$downloads = Get-Content -LiteralPath "$repo\download-policy.json" -Raw | ConvertFrom-Json
$metadata = @{}; $oldMods = @{}; $retainedMetadata = @{}
foreach ($path in $before.Keys | Where-Object { $_ -like 'mods/*.pw.toml' }) {
    $meta = Read-ModMetadata ([IO.File]::ReadAllText($before[$path])) $path
    $name = $meta.Filename
    if ($oldMods.ContainsKey($name)) { throw 'Duplicate metadata filename.' }
    $oldMods[$name] = @{ Algorithm=$meta.Algorithm; Hash=$meta.Hash }
    $metadata[$name] = $path
}
foreach ($path in $before.Keys | Where-Object { $_ -match '^mods/[^/]+\.jar$' }) {
    $name = $path.Substring(5)
    if ($oldMods.ContainsKey($name)) { throw 'Both metadata and direct JAR exist for one mod.' }
    $oldMods[$name] = @{ Algorithm='sha256'; Hash=(Get-Hash $before[$path]) }
}
# Report names and hashes only. Never read or hash excluded credential contents.
foreach ($name in @($oldMods.Keys | Sort-Object)) { if (-not $state.Jars.ContainsKey($name)) { Write-Output "Removed mod: $name" } }
foreach ($name in @($state.Jars.Keys | Sort-Object)) {
    $same = $false
    if (-not $oldMods.ContainsKey($name)) { Write-Output "Added mod: $name" }
    else {
        $same = (Get-FileHash -LiteralPath $state.Files["mods/$name"] -Algorithm $oldMods[$name].Algorithm).Hash -ieq $oldMods[$name].Hash
        if (-not $same) { Write-Output "Replaced mod contents: $name" }
    }
    $direct = @($downloads.directJars | Where-Object { $name -like $_ }).Count -gt 0
    if ($same -and $metadata.ContainsKey($name) -and -not $direct) { $retainedMetadata[$name] = $true }
    $handling = if ($same -and $metadata.ContainsKey($name) -and -not $direct) { 'retain exact existing metadata' } elseif ($SkipDetection -or $direct) { 'direct JAR; enforce size limit' } else { 'CurseForge detection; policy-listed exact Modrinth conversion; otherwise size-limited direct JAR' }
    Write-Verbose "Handling ${name}: $handling"
    if (-not $same -or $direct) { Write-Output "Handling ${name}: $handling" }
}
foreach ($path in @($state.Files.Keys | Sort-Object)) {
    if ($path -like 'mods/*' -or $path -in @('pack.toml','index.toml')) { continue }
    if (-not $before.ContainsKey($path) -or (Get-Hash $before[$path]) -cne (Get-Hash $state.Files[$path])) {
        $personal = @($policy.preserve | Where-Object { $path -like $_ }).Count -gt 0
        if ($path -like 'defaultconfigs/*' -or $path -match '-server\.|/(server|common)\.') { $personal = $false }
        $label = if ($personal) { 'Preserved configuration default / personal file' } else { 'Changed managed file' }
        Write-Output "${label}: $path"
    }
}
foreach ($path in @($before.Keys | Sort-Object)) {
    if ($path -like 'mods/*' -or $path -in @('pack.toml','index.toml') -or $state.Files.ContainsKey($path)) { continue }
    $top = $path.Split('/')[0]
    if ($top -ne 'CustomSkinLoader' -and $path -ne 'options.txt' -and (Test-Path -LiteralPath (Join-Path $Source $top))) { Write-Output "Removed managed file: $path" }
}
foreach ($root in @($Source,$repo)) {
    $all = Get-PackFiles $root -IncludeExcluded
    foreach ($path in @($all.Keys | Sort-Object)) { if (Test-ExcludedPath $path) { Write-Output "Excluded path (contents unread): $path" } }
}
Write-Output "Source: $Source"
Write-Output "Base commit: $head"
Write-Output "Source content SHA256: $($state.ContentSha256)"
if ($Approval) {
    $approvalData = Get-Content -LiteralPath $Approval -Raw | ConvertFrom-Json
    Assert-Approval $approvalData $Source $state $head
}
if ($DryRun) { Write-Output 'Dry run complete. No files, Git index, network or staging directories changed.'; return }
if (-not $explicitSource -or -not $Approval) { throw 'Applying a candidate requires explicit -Source and a reviewed -Approval manifest.' }
Assert-EmptyIndex $repo
foreach ($command in @('packwiz','robocopy')) { Get-Command $command -ErrorAction Stop | Out-Null }
# Preflight bounds candidate + backup; metadata-backed installed JARs are never copied.
$budget = 512MB
$estimate = 16MB
foreach ($p in $before.Values) { $estimate += 2 * (Get-Item -LiteralPath $p).Length }
foreach ($path in $state.Files.Keys) {
    if ($path -notlike 'mods/*' -or -not $retainedMetadata.ContainsKey($path.Substring(5))) { $estimate += (Get-Item -LiteralPath $state.Files[$path]).Length }
}
if ($estimate -gt $budget) { throw 'Candidate and backup estimate exceeds the 512 MiB temporary budget. Nothing changed.' }
$stage = Join-Path ([IO.Path]::GetTempPath()) ('pantarei-candidate-' + [guid]::NewGuid().ToString('N'))
$candidate = Join-Path $stage 'candidate'; $backup = Join-Path $stage 'backup'
New-Item -ItemType Directory -Path $candidate,$backup -Force | Out-Null
try {
    foreach ($path in $before.Keys) {
        $dest = Join-Path $candidate $path
        New-Item -ItemType Directory -Path (Split-Path $dest -Parent) -Force | Out-Null
        Copy-Item -LiteralPath $before[$path] -Destination $dest
    }
    foreach ($file in @('.packwizignore','personal-configs.json','download-policy.json')) { Copy-Item -LiteralPath (Join-Path $repo $file) -Destination $candidate }
    Add-Content -LiteralPath "$candidate\.packwizignore" -Value "`nkubejs/config/web_server.json`n"
    Invoke-SyncCandidate $Source $candidate $policy $downloads -SkipDetection:$SkipDetection
    Assert-Distribution $candidate
    foreach ($field in @('version','minecraft','neoforge')) {
        $pattern = '(?m)^' + $field + '\s*=\s*"[^"\r\n]+"'
        $original = [regex]::Matches([IO.File]::ReadAllText("$repo\pack.toml"),$pattern).Value -join "`n"
        $generated = [regex]::Matches([IO.File]::ReadAllText("$candidate\pack.toml"),$pattern).Value -join "`n"
        if ($original -cne $generated) { throw 'Candidate changed protected pack or loader versions.' }
    }
    $next = Get-PackFiles $candidate
    Assert-CandidateSource $next $state
    $paths = @(Get-ChangedFiles $before $next)
    # Remove previously tracked authentication without reading or backing it up.
    $trackedSensitive = @(& git -C $repo ls-files -- $script:SensitivePath)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect sensitive tracked paths.' }
    if ($trackedSensitive.Count -or (Test-Path -LiteralPath (Join-Path $repo $script:SensitivePath))) { $paths = @(@($paths) + $script:SensitivePath | Sort-Object -Unique) }
    $current = Get-SourceState $Source
    Assert-Approval $approvalData $Source $current $head
    $now = Get-PackFiles $repo
    if ($now.Count -ne $beforeHashes.Count) { throw 'Repository files changed during candidate preparation.' }
    foreach ($path in $now.Keys) {
        if (-not $beforeHashes.ContainsKey($path) -or (Get-Hash $now[$path]) -cne $beforeHashes[$path]) { throw 'Repository files changed during candidate preparation.' }
    }
    $bytes = (Get-ChildItem -LiteralPath $stage -File -Recurse | Measure-Object -Property Length -Sum).Sum
    if ($bytes -gt ($budget / 2)) { throw 'Candidate exceeds bounded temporary budget before backup.' }
    foreach ($path in $paths) {
        if ((Test-SensitivePath $path) -or -not $before.ContainsKey($path)) { continue }
        $dest = Join-Path $backup $path
        New-Item -ItemType Directory -Path (Split-Path $dest -Parent) -Force | Out-Null
        Copy-Item -LiteralPath $before[$path] -Destination $dest
    }
    $applied = @()
    try {
        foreach ($path in $paths) {
            $applied += $path
            $dest = Join-Path $repo $path
            if ($next.ContainsKey($path)) {
                New-Item -ItemType Directory -Path (Split-Path $dest -Parent) -Force | Out-Null
                Copy-Item -LiteralPath $next[$path] -Destination $dest -Force
            } elseif (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Force }
        }
        Assert-Distribution $repo
    } catch {
        foreach ($path in $applied) {
            if (Test-SensitivePath $path) { continue }
            $dest = Join-Path $repo $path; $saved = Join-Path $backup $path
            if (Test-Path -LiteralPath $saved) { Copy-Item -LiteralPath $saved -Destination $dest -Force }
            elseif (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Force }
        }
        throw
    }
    foreach ($path in $paths) {
        $hash = if ($next.ContainsKey($path)) { Get-Hash $next[$path] } else { $null }
        [pscustomobject]@{ path=$path; sha256=$hash } | ConvertTo-Json -Compress | Write-Output
    }
    Write-Output "Candidate applied. Temporary candidate bytes: $bytes (total budget 512 MiB)."
    Write-Output 'Review the working-tree diff before publishing.'
} finally {
    $resolved = [IO.Path]::GetFullPath($stage)
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    if (-not $resolved.StartsWith($tempRoot + '\pantarei-candidate-', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe candidate cleanup path.' }
    if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}

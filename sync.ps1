[CmdletBinding()]
param(
    [string]$Source = 'C:\Users\ADMIN\AppData\Roaming\PrismLauncher\instances\Pantarei\minecraft',
    [switch]$SkipDetection,
    [switch]$DryRun,
    [switch]$Yes,
    [switch]$Force
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot\sync-safety.ps1"
. "$PSScriptRoot\sync-candidate.ps1"
$repo = [IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\')

function Get-ModChangeSet($OldMods, $State) {
    $added = [Collections.Generic.List[string]]::new()
    $removed = [Collections.Generic.List[string]]::new()
    $replaced = [Collections.Generic.List[string]]::new()
    foreach ($name in @($OldMods.Keys | Sort-Object)) { if (-not $State.Jars.ContainsKey($name)) { $removed.Add($name) } }
    foreach ($name in @($State.Jars.Keys | Sort-Object)) {
        if (-not $OldMods.ContainsKey($name)) { $added.Add($name); continue }
        $same = (Get-FileHash -LiteralPath $State.Files["mods/$name"] -Algorithm $OldMods[$name].Algorithm).Hash -ieq $OldMods[$name].Hash
        if (-not $same) { $replaced.Add($name) }
    }
    [pscustomobject]@{ Added = $added.ToArray(); Removed = $removed.ToArray(); Replaced = $replaced.ToArray() }
}
function Get-ManagedChangeSet([string]$SourceRoot, $Before, $After) {
    $changed = [Collections.Generic.List[string]]::new()
    $removed = [Collections.Generic.List[string]]::new()
    foreach ($path in @($After.Keys | Sort-Object)) {
        if ($path -like 'mods/*' -or $path -in @('pack.toml','index.toml')) { continue }
        if (-not $Before.ContainsKey($path) -or (Get-Hash $Before[$path]) -cne (Get-Hash $After[$path])) { $changed.Add($path) }
    }
    foreach ($path in @($Before.Keys | Sort-Object)) {
        if ($path -like 'mods/*' -or $path -in @('pack.toml','index.toml') -or $After.ContainsKey($path)) { continue }
        $top = $path.Split('/')[0]
        if ($top -ne 'CustomSkinLoader' -and $path -ne 'options.txt' -and (Test-Path -LiteralPath (Join-Path $SourceRoot $top))) { $removed.Add($path) }
    }
    [pscustomobject]@{ Changed = $changed.ToArray(); Removed = $removed.ToArray() }
}
function Write-PlanReport($ModChanges, $ManagedChanges, $Policy) {
    foreach ($name in $ModChanges.Removed) { Write-Output "Removed mod: $name" }
    foreach ($name in $ModChanges.Added) { Write-Output "Added mod: $name" }
    foreach ($name in $ModChanges.Replaced) { Write-Output "Replaced mod contents: $name" }
    foreach ($path in $ManagedChanges.Changed) {
        $personal = @($Policy.preserve | Where-Object { $path -like $_ }).Count -gt 0
        if ($path -like 'defaultconfigs/*' -or $path -match '-server\.|/(server|common)\.') { $personal = $false }
        $label = if ($personal) { 'Preserved configuration default / personal file' } else { 'Changed managed file' }
        Write-Output "${label}: $path"
    }
    foreach ($path in $ManagedChanges.Removed) {
        if (Test-SidecarPath $path) { Write-Output "Removed resource-pack sidecar: $path" }
        else { Write-Output "Removed managed file: $path" }
    }
}
function Write-ChangeSummary($ModChanges, $ManagedChanges, [int]$SidecarCount) {
    $changedManaged = @($ManagedChanges.Changed | Where-Object { $_ -notlike 'mods/*' })
    $removedManaged = @($ManagedChanges.Removed | Where-Object { -not (Test-SidecarPath $_) })
    $configChanged = @($changedManaged | Where-Object { $_ -match '^(config|defaultconfigs|kubejs|resourcepacks|shaderpacks|bivrik|CustomSkinLoader)/' -or $_ -eq 'options.txt' })
    Write-Output ''
    Write-Output ('Summary: mods +{0} / -{1} / ~{2}; config/resourcepack {3} changed, {4} removed; sidecars removed: {5}.' -f $ModChanges.Added.Count, $ModChanges.Removed.Count, $ModChanges.Replaced.Count, $configChanged.Count, $removedManaged.Count, $SidecarCount)
    if ($configChanged.Count) {
        Write-Output 'Changed config/resourcepack:'
        $limit = [Math]::Min(30, $configChanged.Count)
        for ($i = 0; $i -lt $limit; $i++) { Write-Output "  $($configChanged[$i])" }
        if ($configChanged.Count -gt $limit) { Write-Output "  ... and $($configChanged.Count - $limit) more" }
    }
}
function Get-ProtectedPackFields([string]$Path) {
    $text = [IO.File]::ReadAllText($Path)
    $result = @{}
    foreach ($field in @('version','minecraft','neoforge')) {
        $match = [regex]::Match($text, '(?m)^' + $field + '\s*=\s*"([^"]*)"')
        if (-not $match.Success) { throw "Missing protected pack field: $field" }
        $result[$field] = $match.Groups[1].Value
    }
    return $result
}
function Assert-AppliedState([string]$RepoRoot, $Files, [string[]]$Paths) {
    foreach ($path in $Paths) {
        $dest = Join-Path $RepoRoot $path
        if ($Files.ContainsKey($path)) {
            if (-not (Test-Path -LiteralPath $dest -PathType Leaf) -or (Get-Hash $dest) -cne (Get-Hash $Files[$path])) { throw "Applied file mismatch: $path" }
        } elseif (Test-Path -LiteralPath $dest) { throw "File was not removed: $path" }
    }
}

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
Assert-SensitiveUntracked $repo
$state = Get-SourceState $Source
$before = Get-PackFiles $repo
$beforeHashes = @{}
foreach ($path in $before.Keys) { $beforeHashes[$path] = Get-Hash $before[$path] }
$policy = Get-Content -LiteralPath "$repo\personal-configs.json" -Raw | ConvertFrom-Json
$downloads = Get-Content -LiteralPath "$repo\download-policy.json" -Raw | ConvertFrom-Json
$metadata = @{}; $oldMods = @{}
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
$modChanges = Get-ModChangeSet $oldMods $state
foreach ($name in $modChanges.Added) {
    $direct = @($downloads.directJars | Where-Object { $name -like $_ }).Count -gt 0
    $handling = if ($SkipDetection -or $direct) { 'direct JAR; enforce size limit' } else { 'CurseForge detection; policy-listed exact Modrinth conversion; otherwise size-limited direct JAR' }
    Write-Output "Handling ${name}: $handling"
}
$managedChanges = Get-ManagedChangeSet $Source $before $state.Files
Write-PlanReport $modChanges $managedChanges $policy
$excluded = @{}; $sensitivePresent = $false
foreach ($root in @($Source,$repo)) {
    $all = Get-PackFiles $root -IncludeExcluded
    foreach ($path in $all.Keys) {
        if (Test-SensitivePath $path) { $sensitivePresent = $true; continue }
        if (Test-ExcludedPath $path) { $excluded[$path] = $true }
    }
}
foreach ($path in @($excluded.Keys | Sort-Object)) { Write-Output "Excluded path (contents unread): $path" }
if ($sensitivePresent) { Write-Output 'Excluded credential path present (contents unread).' }
$sidecarCount = @($before.Keys | Where-Object { Test-SidecarPath $_ }).Count
Write-Output "Source: $Source"
Write-Output "Repository: $repo"
Write-ChangeSummary $modChanges $managedChanges $sidecarCount
if ($DryRun) { Write-Output 'Dry run complete. No files, Git index, network or staging directories changed.'; return }

Assert-SensitiveUntracked $repo
foreach ($command in @('packwiz','robocopy')) { Get-Command $command -ErrorAction Stop | Out-Null }
# Generous preflight; the old 512 MiB ceiling blocked packs with many resource packs and direct JARs.
$budget = 16GB
$estimate = 16MB
foreach ($p in $before.Values) { $estimate += 2 * (Get-Item -LiteralPath $p).Length }
foreach ($path in $state.Files.Keys) {
    if ($path -notlike 'mods/*' -or -not $metadata.ContainsKey($path.Substring(5))) { $estimate += (Get-Item -LiteralPath $state.Files[$path]).Length }
}
if ($estimate -gt $budget) { throw 'Candidate and backup estimate exceeds the 16 GiB temporary budget. Nothing changed.' }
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
    $candidateStats = Invoke-SyncCandidate $Source $candidate $policy $downloads -SkipDetection:$SkipDetection
    Assert-Distribution $candidate
    $protectedBefore = Get-ProtectedPackFields "$repo\pack.toml"
    $protectedAfter = Get-ProtectedPackFields "$candidate\pack.toml"
    foreach ($field in @('version','minecraft','neoforge')) {
        if ($protectedBefore[$field] -cne $protectedAfter[$field]) { throw 'Candidate changed protected pack or loader versions.' }
    }
    $next = Get-PackFiles $candidate
    Assert-CandidateSource $next $state
    $paths = @(Get-ChangedFiles $before $next)
    $current = Get-SourceState $Source
    if ($current.ContentSha256 -cne $state.ContentSha256) { throw 'Source changed during candidate preparation. Re-run sync.' }
    $now = Get-PackFiles $repo
    if ($now.Count -ne $beforeHashes.Count) { throw 'Repository files changed during candidate preparation.' }
    foreach ($path in $now.Keys) {
        if (-not $beforeHashes.ContainsKey($path) -or (Get-Hash $now[$path]) -cne $beforeHashes[$path]) { throw 'Repository files changed during candidate preparation.' }
    }
    $candidateManaged = Get-ManagedChangeSet $Source $before $next
    $candidateSidecars = @($before.Keys | Where-Object { Test-SidecarPath $_ }).Count
    Write-ChangeSummary $modChanges $candidateManaged $candidateSidecars
    if (-not ($Yes -or $Force)) {
        $answer = Read-Host 'Apply these changes to the repository? [Y/N]'
        if ($answer -notmatch '^(?i:y|yes)$') { Write-Output 'Apply cancelled. No files changed.'; return }
    } else { Write-Output 'Applying without confirmation (-Yes/-Force).' }
    Assert-SensitiveUntracked $repo
    foreach ($path in $paths) {
        if ((Test-SensitivePath $path) -or -not $before.ContainsKey($path)) { continue }
        $dest = Join-Path $backup $path
        New-Item -ItemType Directory -Path (Split-Path $dest -Parent) -Force | Out-Null
        Copy-Item -LiteralPath $before[$path] -Destination $dest
    }
    $applied = [Collections.Generic.List[string]]::new()
    try {
        foreach ($path in $paths) {
            $applied.Add($path)
            $dest = Join-Path $repo $path
            if ($next.ContainsKey($path)) {
                New-Item -ItemType Directory -Path (Split-Path $dest -Parent) -Force | Out-Null
                Copy-Item -LiteralPath $next[$path] -Destination $dest -Force
            } elseif (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Force }
        }
        Assert-AppliedState $repo $next $paths
    } catch {
        foreach ($path in $applied) {
            if (Test-SensitivePath $path) { continue }
            $dest = Join-Path $repo $path; $saved = Join-Path $backup $path
            if (Test-Path -LiteralPath $saved) { Copy-Item -LiteralPath $saved -Destination $dest -Force }
            elseif (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Force }
        }
        throw
    }
    Write-Output "Applied $($paths.Count) file change(s) to the repository."
    Write-Output "Resource-pack sidecars removed from the repository: $($candidateStats.SidecarsRemoved)"
    Write-Output 'Review with: git diff; git status --short. sync.ps1 never commits or pushes.'
} finally {
    $resolved = [IO.Path]::GetFullPath($stage)
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    if (-not $resolved.StartsWith($tempRoot + '\pantarei-candidate-', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe candidate cleanup path.' }
    if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}

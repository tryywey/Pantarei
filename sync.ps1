[CmdletBinding()]
param(
    [string]$Source = 'C:\Users\ADMIN\AppData\Roaming\PrismLauncher\instances\Pantarei\minecraft',
    [switch]$SkipDetection,
    [switch]$Publish,
    [string]$Message
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = [IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\')
$Source = (Resolve-Path -LiteralPath $Source).Path.TrimEnd('\')
if ($Source -eq $repo -or $Source.StartsWith($repo + '\', [StringComparison]::OrdinalIgnoreCase) -or $repo.StartsWith($Source + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Source and repository must be separate directories.'
}
foreach ($required in @('mods', 'config')) {
    if (-not (Test-Path -LiteralPath (Join-Path $Source $required) -PathType Container)) { throw "Invalid source: missing $required. No files were changed." }
}
$sourceJars = @(Get-ChildItem -LiteralPath "$Source\mods" -Filter '*.jar' -File)
if ($sourceJars.Count -eq 0) { throw 'Source has no active mod JARs. Refusing to remove repository mods.' }
if ($Publish -and [string]::IsNullOrWhiteSpace($Message)) { throw 'Use -Publish -Message "description".' }
foreach ($command in @('git', 'packwiz', 'robocopy')) { Get-Command $command -ErrorAction Stop | Out-Null }
function Invoke-Checked {
    param([string]$Command, [string[]]$Arguments)
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed (exit $LASTEXITCODE). Publication stopped." }
}
function Write-Utf8([string]$Path, [string]$Text) { [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false)) }
Push-Location $repo
try {
    $gitRoot = & git rev-parse --show-toplevel
    if ($LASTEXITCODE -ne 0 -or [IO.Path]::GetFullPath($gitRoot).TrimEnd('\') -ine $repo) { throw 'Invalid pack repository root.' }
    if (-not (Test-Path -LiteralPath "$repo\pack.toml")) { throw 'Missing pack.toml.' }
    Write-Host '[1/4] Sync pack files from the author instance...' -ForegroundColor Cyan
    foreach ($directory in @('config','defaultconfigs','kubejs','resourcepacks','shaderpacks','bivrik')) {
        $from = Join-Path $Source $directory
        $to = [IO.Path]::GetFullPath((Join-Path $repo $directory))
        if (-not $to.StartsWith($repo + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe destination.' }
        if ((Test-Path -LiteralPath $to) -and ((Get-Item -LiteralPath $to).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Destination must not be a junction or symbolic link: $to" }
        if (-not (Test-Path -LiteralPath $from -PathType Container)) { Write-Warning "Source folder absent; keeping repository folder: $directory"; continue }
        # Recursive mirroring is restricted to the validated repository subdirectory.
        & robocopy $from $to /MIR /FFT /NFL /NDL /NJH /NJS /NC /NS /NP /XJ /XF '*.bak' '*.bak.*' '*.backup' '*.log' sodium-fingerprint.json players.json last-world-panorama.json /XD cache caches last-world-panorama panoramas | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "Robocopy failed for $directory (exit $LASTEXITCODE)." }
    }
    $skinConfig = "$Source\CustomSkinLoader\CustomSkinLoader.json"
    if (Test-Path -LiteralPath $skinConfig) {
        New-Item -ItemType Directory -Path "$repo\CustomSkinLoader" -Force | Out-Null
        Copy-Item -LiteralPath $skinConfig -Destination "$repo\CustomSkinLoader\CustomSkinLoader.json" -Force
    }
    if (Test-Path -LiteralPath "$Source\options.txt") { Copy-Item -LiteralPath "$Source\options.txt" -Destination "$repo\options.txt" -Force }
    Write-Host '[2/4] Compare mod contents, additions and removals...' -ForegroundColor Cyan
    New-Item -ItemType Directory -Path "$repo\mods" -Force | Out-Null
    $byName = @{}
    foreach ($jar in $sourceJars) { $byName[$jar.Name] = $jar }
    $tracked = @{}
    foreach ($metadata in Get-ChildItem -LiteralPath "$repo\mods" -Filter '*.pw.toml' -File) {
        $text = [IO.File]::ReadAllText($metadata.FullName)
        if ($text -notmatch '(?m)^filename\s*=\s*"([^"\\/]+)"\s*$') { throw "Invalid filename in $($metadata.Name)." }
        $jarName = $Matches[1]
        if (-not $byName.ContainsKey($jarName)) { Remove-Item -LiteralPath $metadata.FullName -Force; continue }
        if ($text -notmatch '(?m)^hash-format\s*=\s*"(sha1|sha256|sha512|md5)"\s*$') { throw "Unsupported hash in $($metadata.Name)." }
        $algorithm = $Matches[1]
        if ($text -notmatch '(?m)^hash\s*=\s*"([a-fA-F0-9]+)"\s*$') { throw "Missing hash in $($metadata.Name)." }
        $expectedHash = $Matches[1]
        if ((Get-FileHash -LiteralPath $byName[$jarName].FullName -Algorithm $algorithm).Hash -ieq $expectedHash) {
            if ($tracked.ContainsKey($jarName)) { throw "Duplicate metadata for $jarName." }
            $tracked[$jarName] = $true
        } else { Write-Host "Content changed: $jarName"; Remove-Item -LiteralPath $metadata.FullName -Force }
    }
    foreach ($jar in Get-ChildItem -LiteralPath "$repo\mods" -Filter '*.jar' -File) {
        if (-not $byName.ContainsKey($jar.Name) -or $tracked.ContainsKey($jar.Name)) { Remove-Item -LiteralPath $jar.FullName -Force }
    }
    $copied = 0
    foreach ($jar in $sourceJars) {
        if ($tracked.ContainsKey($jar.Name)) { continue }
        $target = Join-Path "$repo\mods" $jar.Name
        if (-not (Test-Path -LiteralPath $target) -or (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ine (Get-FileHash -LiteralPath $jar.FullName -Algorithm SHA256).Hash) {
            Copy-Item -LiteralPath $jar.FullName -Destination $target -Force
            $copied++
        }
    }
    if ($copied -gt 0 -and -not $SkipDetection) { Invoke-Checked 'packwiz' @('curseforge','detect','-y') }
    # CurseForge can normalize filenames. Keep source names to avoid false removals next sync.
    $sourceBySha1 = @{}
    foreach ($jar in $sourceJars) {
        $sha1 = (Get-FileHash -LiteralPath $jar.FullName -Algorithm SHA1).Hash
        if ($sourceBySha1.ContainsKey($sha1)) { throw "Duplicate mod contents: $($jar.Name)." }
        $sourceBySha1[$sha1] = $jar.Name
    }
    foreach ($metadata in Get-ChildItem -LiteralPath "$repo\mods" -Filter '*.pw.toml' -File) {
        $text = [IO.File]::ReadAllText($metadata.FullName)
        if ($text -match '(?m)^hash-format\s*=\s*"sha1"' -and $text -match '(?m)^hash\s*=\s*"([a-fA-F0-9]+)"') {
            if ($sourceBySha1.ContainsKey($Matches[1])) {
                $filename = $sourceBySha1[$Matches[1]]
                $text = [regex]::Replace($text, '(?m)^filename\s*=\s*"[^"]+"', ('filename = "' + $filename + '"'))
                Write-Utf8 $metadata.FullName $text
            }
        }
    }
    $downloads = Get-Content -LiteralPath "$repo\download-policy.json" -Raw | ConvertFrom-Json
    foreach ($metadataName in $downloads.preferModrinth) {
        $metadataPath = Join-Path "$repo\mods" $metadataName
        if (-not (Test-Path -LiteralPath $metadataPath)) { continue }
        $text = [IO.File]::ReadAllText($metadataPath)
        if ($text -notmatch 'metadata:curseforge') { continue }
        if ($text -notmatch '(?m)^hash\s*=\s*"([a-fA-F0-9]+)"') { throw "Missing hash in $metadataName." }
        $sha1 = $Matches[1]
        $version = Invoke-RestMethod -Uri "https://api.modrinth.com/v2/version_file/${sha1}?algorithm=sha1" -Headers @{ 'User-Agent' = 'PantareiPackMaintenance/1.0 (github.com/tryywey/Pantarei)' }
        $file = @($version.files | Where-Object { $_.hashes.sha1 -ieq $sha1 })
        if ($file.Count -ne 1 -or $file[0].url -notlike 'https://cdn.modrinth.com/*') { throw "No exact official Modrinth file for $metadataName." }
        $header = ($text -split '(?m)^\[download\]', 2)[0].TrimEnd()
        $url = $file[0].url | ConvertTo-Json -Compress
        $replacement = $header + "`n`n[download]`nhash-format = `"sha1`"`nhash = `"$sha1`"`nurl = $url`n`n[update.modrinth]`nmod-id = `"$($version.project_id)`"`nversion = `"$($version.id)`"`n"
        Write-Utf8 $metadataPath $replacement
    }
    foreach ($pattern in $downloads.directJars) {
        foreach ($sourceJar in $sourceJars | Where-Object { $_.Name -like $pattern }) {
            foreach ($metadata in Get-ChildItem -LiteralPath "$repo\mods" -Filter '*.pw.toml' -File) {
                $text = [IO.File]::ReadAllText($metadata.FullName)
                if ($text -match '(?m)^filename\s*=\s*"([^"]+)"' -and $Matches[1] -ieq $sourceJar.Name) { Remove-Item -LiteralPath $metadata.FullName -Force }
            }
            Copy-Item -LiteralPath $sourceJar.FullName -Destination (Join-Path "$repo\mods" $sourceJar.Name) -Force
        }
    }
    foreach ($jar in Get-ChildItem -LiteralPath "$repo\mods" -Filter '*.jar' -File) { if ($jar.Length -ge 100MB) { throw "JAR exceeds GitHub file limit: $($jar.Name). Use download metadata." } }
    Write-Host '[3/4] Refresh index and preserve personal config...' -ForegroundColor Cyan
    Invoke-Checked 'packwiz' @('refresh')
    $policy = Get-Content -LiteralPath "$repo\personal-configs.json" -Raw | ConvertFrom-Json
    $blocks = [regex]::Split([IO.File]::ReadAllText("$repo\index.toml"), '(?m)(?=^\[\[files\]\])')
    $preserved = 0
    for ($i = 1; $i -lt $blocks.Count; $i++) {
        $block = [regex]::Replace($blocks[$i], '(?m)^preserve\s*=\s*[^\r\n]+\r?\n?', '')
        if ($block -notmatch '(?m)^file = "([^"]+)"') { throw 'Unexpected index structure.' }
        $path = $Matches[1]
        $personal = $false
        foreach ($pattern in $policy.preserve) { if ($path -like $pattern) { $personal = $true; break } }
        if ($path -like 'defaultconfigs/*' -or $path -match '-server\.' -or $path -match '/(server|common)\.') { $personal = $false }
        if ($personal) { $block = $block.TrimEnd() + "`npreserve = true`n`n"; $preserved++ }
        $blocks[$i] = $block
    }
    Write-Utf8 "$repo\index.toml" ($blocks -join '')
    $indexHash = (Get-FileHash -LiteralPath "$repo\index.toml" -Algorithm SHA256).Hash.ToLowerInvariant()
    $pack = [IO.File]::ReadAllText("$repo\pack.toml")
    if ([regex]::Matches($pack, '(?m)^hash\s*=\s*"[a-fA-F0-9]+"').Count -ne 1) { throw 'Unexpected pack hash fields.' }
    $pack = [regex]::Replace($pack, '(?m)^hash\s*=\s*"[a-fA-F0-9]+"', "hash = `"$indexHash`"")
    Write-Utf8 "$repo\pack.toml" $pack
    Write-Host "Preserved personal defaults: $preserved files. Gameplay configs remain managed."
    Write-Host '[4/4] Local changes (publish only with -Publish):' -ForegroundColor Cyan
    Invoke-Checked 'git' @('status','--short')
    if ($Publish) {
        Invoke-Checked 'git' @('add','--all')
        & git diff --cached --quiet
        $diffExit = $LASTEXITCODE
        if ($diffExit -eq 1) { Invoke-Checked 'git' @('commit','-m',$Message) }
        elseif ($diffExit -ne 0) { throw 'Cannot inspect staged changes.' }
        Invoke-Checked 'git' @('push')
    }
} finally { Pop-Location }

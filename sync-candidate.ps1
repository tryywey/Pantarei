# Internal candidate builder. Called only after sync.ps1 creates an isolated directory.
function Invoke-SyncCandidate {
    param([string]$Source, [string]$Candidate, $Policy, $Downloads, [switch]$SkipDetection)
    $sourceJars = @(Get-ChildItem -LiteralPath "$Source\mods" -Filter '*.jar' -File)
    $stats = [pscustomobject]@{ SidecarsRemoved = 0; CopiedJars = 0; RetainedMetadata = 0; Preserved = 0 }
    Push-Location $Candidate
    try {
    Write-Host '[1/4] Mirror pack files from the author instance...' -ForegroundColor Cyan
    foreach ($directory in @('config','defaultconfigs','kubejs','resourcepacks','shaderpacks','bivrik')) {
        $from = Join-Path $Source $directory
        $to = [IO.Path]::GetFullPath((Join-Path $Candidate $directory))
        if (-not $to.StartsWith($Candidate + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe destination.' }
        if ((Test-Path -LiteralPath $to) -and ((Get-Item -LiteralPath $to).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Destination must not be a junction or symbolic link: $to" }
        if (-not (Test-Path -LiteralPath $from -PathType Container)) { Write-Warning "Source folder absent; keeping repository folder: $directory"; continue }
        # Recursive mirroring is restricted to the validated candidate subdirectory.
        & robocopy $from $to /MIR /IS /IT /NFL /NDL /NJH /NJS /NC /NS /NP /XJ /XF '*.bak' '*.bak.*' '*.backup' '*.log' sodium-fingerprint.json players.json last-world-panorama.json web_server.json '*.zip.rpo' /XD cache caches last-world-panorama panoramas | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "Robocopy failed for $directory (exit $LASTEXITCODE)." }
    }
    # Prism writes sidecars next to resource packs. They are never distribution content.
    $sidecars = @(Get-ChildItem -LiteralPath $Candidate -Filter '*.zip.rpo' -File -Recurse -Force)
    foreach ($sidecar in $sidecars) { Remove-Item -LiteralPath $sidecar.FullName -Force }
    $stats.SidecarsRemoved = $sidecars.Count
    Write-Host "Removed resource-pack sidecars: $($sidecars.Count)"
    $skinConfig = "$Source\CustomSkinLoader\CustomSkinLoader.json"
    if (Test-Path -LiteralPath $skinConfig) {
        New-Item -ItemType Directory -Path "$Candidate\CustomSkinLoader" -Force | Out-Null
        Copy-Item -LiteralPath $skinConfig -Destination "$Candidate\CustomSkinLoader\CustomSkinLoader.json" -Force
    }
    if (Test-Path -LiteralPath "$Source\options.txt") { Copy-Item -LiteralPath "$Source\options.txt" -Destination "$Candidate\options.txt" -Force }
    Write-Host '[2/4] Compare mod contents, additions and removals...' -ForegroundColor Cyan
    New-Item -ItemType Directory -Path "$Candidate\mods" -Force | Out-Null
    $byName = @{}
    foreach ($jar in $sourceJars) { $byName[$jar.Name] = $jar }
    $tracked = @{}
    foreach ($metadata in Get-ChildItem -LiteralPath "$Candidate\mods" -Filter '*.pw.toml' -File) {
        $text = [IO.File]::ReadAllText($metadata.FullName)
        $meta = Read-ModMetadata $text $metadata.Name
        $jarName = $meta.Filename
        if (-not $byName.ContainsKey($jarName)) { Remove-Item -LiteralPath $metadata.FullName -Force; continue }
        if ((Get-FileHash -LiteralPath $byName[$jarName].FullName -Algorithm $meta.Algorithm).Hash -ieq $meta.Hash) {
            if ($tracked.ContainsKey($jarName)) { throw "Duplicate metadata for $jarName." }
            $tracked[$jarName] = $true
            $stats.RetainedMetadata++
        } else { Write-Host "Content changed: $jarName"; Remove-Item -LiteralPath $metadata.FullName -Force }
    }
    foreach ($jar in Get-ChildItem -LiteralPath "$Candidate\mods" -Filter '*.jar' -File) {
        if (-not $byName.ContainsKey($jar.Name) -or $tracked.ContainsKey($jar.Name)) { Remove-Item -LiteralPath $jar.FullName -Force }
    }
    foreach ($jar in $sourceJars) {
        if ($tracked.ContainsKey($jar.Name)) { continue }
        $target = Join-Path "$Candidate\mods" $jar.Name
        if (-not (Test-Path -LiteralPath $target) -or (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ine (Get-FileHash -LiteralPath $jar.FullName -Algorithm SHA256).Hash) {
            Copy-Item -LiteralPath $jar.FullName -Destination $target -Force
            $stats.CopiedJars++
        }
    }
    if ($stats.CopiedJars -gt 0 -and -not $SkipDetection) { Invoke-Checked 'packwiz' @('curseforge','detect','-y') | Out-Null }
    # CurseForge can normalize filenames. Keep source names to avoid false removals next sync.
    $sourceBySha1 = @{}
    foreach ($jar in $sourceJars) {
        $sha1 = (Get-FileHash -LiteralPath $jar.FullName -Algorithm SHA1).Hash
        if ($sourceBySha1.ContainsKey($sha1)) { throw "Duplicate mod contents: $($jar.Name)." }
        $sourceBySha1[$sha1] = $jar.Name
    }
    foreach ($metadata in Get-ChildItem -LiteralPath "$Candidate\mods" -Filter '*.pw.toml' -File) {
        $text = [IO.File]::ReadAllText($metadata.FullName)
        if ($text -match '(?m)^hash-format\s*=\s*"sha1"' -and $text -match '(?m)^hash\s*=\s*"([a-fA-F0-9]+)"') {
            if ($sourceBySha1.ContainsKey($Matches[1])) {
                $filename = $sourceBySha1[$Matches[1]]
                $text = [regex]::Replace($text, '(?m)^filename\s*=\s*"[^"]+"', ('filename = "' + $filename + '"'))
                Write-Utf8 $metadata.FullName $text
            }
        }
    }
    foreach ($metadataName in $Downloads.preferModrinth) {
        $metadataPath = Join-Path "$Candidate\mods" $metadataName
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
    foreach ($pattern in $Downloads.directJars) {
        foreach ($sourceJar in $sourceJars | Where-Object { $_.Name -like $pattern }) {
            foreach ($metadata in Get-ChildItem -LiteralPath "$Candidate\mods" -Filter '*.pw.toml' -File) {
                $text = [IO.File]::ReadAllText($metadata.FullName)
                if ($text -match '(?m)^filename\s*=\s*"([^"]+)"' -and $Matches[1] -ieq $sourceJar.Name) { Remove-Item -LiteralPath $metadata.FullName -Force }
            }
            Copy-Item -LiteralPath $sourceJar.FullName -Destination (Join-Path "$Candidate\mods" $sourceJar.Name) -Force
        }
    }
    foreach ($jar in Get-ChildItem -LiteralPath "$Candidate\mods" -Filter '*.jar' -File) { if ($jar.Length -ge 100MB) { throw "JAR exceeds GitHub file limit: $($jar.Name). Use download metadata." } }
    Write-Host '[3/4] Refresh index and preserve personal config...' -ForegroundColor Cyan
    Invoke-Checked 'packwiz' @('refresh') | Out-Null
    $blocks = [regex]::Split([IO.File]::ReadAllText("$Candidate\index.toml"), '(?m)(?=^\[\[files\]\])')
    for ($i = 1; $i -lt $blocks.Count; $i++) {
        $block = [regex]::Replace($blocks[$i], '(?m)^preserve\s*=\s*[^\r\n]+\r?\n?', '')
        if ($block -notmatch '(?m)^file = "([^"]+)"') { throw 'Unexpected index structure.' }
        $path = $Matches[1]
        $personal = $false
        foreach ($pattern in $Policy.preserve) { if ($path -like $pattern) { $personal = $true; break } }
        if ($path -like 'defaultconfigs/*' -or $path -match '-server\.' -or $path -match '/(server|common)\.') { $personal = $false }
        if ($personal) { $block = $block.TrimEnd() + "`npreserve = true`n`n"; $stats.Preserved++ }
        $blocks[$i] = $block
    }
    Write-Utf8 "$Candidate\index.toml" ($blocks -join '')
    $indexHash = (Get-FileHash -LiteralPath "$Candidate\index.toml" -Algorithm SHA256).Hash.ToLowerInvariant()
    $pack = [IO.File]::ReadAllText("$Candidate\pack.toml")
    if ([regex]::Matches($pack, '(?m)^hash\s*=\s*"[a-fA-F0-9]+"').Count -ne 1) { throw 'Unexpected pack hash fields.' }
    $pack = [regex]::Replace($pack, '(?m)^hash\s*=\s*"[a-fA-F0-9]+"', "hash = `"$indexHash`"")
    Write-Utf8 "$Candidate\pack.toml" $pack
    Write-Host "Preserved personal defaults: $($stats.Preserved) files. Gameplay configs remain managed."
    return $stats
    } finally { Pop-Location }
}

[CmdletBinding()]
param(
    [string]$PackUrl = 'https://raw.githubusercontent.com/tryywey/Pantarei/main/pack.toml',
    [string]$PackFile = "$PSScriptRoot\pack.toml"
)
$ErrorActionPreference = 'Stop'
if ($PackUrl -notmatch '^https://raw\.githubusercontent\.com/tryywey/Pantarei/(main|[a-f0-9]{40})/pack\.toml$') { throw 'Use an official main or commit-pinned pack URL.' }
$repo = $PSScriptRoot
. "$repo\windows\Pantarei.Core.ps1"
# Both assemblies are required before any archive type or bootstrap helper is used.
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
function New-PantareiZip([string]$Source,[string]$Destination) {
    $root = [IO.Path]::GetFullPath($Source).TrimEnd('\')
    $archive = [IO.Compression.ZipFile]::Open($Destination,[IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($file in Get-ChildItem -LiteralPath $root -File -Recurse -Force) {
            $name = $file.FullName.Substring($root.Length + 1).Replace('\','/')
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$file.FullName,$name,[IO.Compression.CompressionLevel]::Optimal) | Out-Null
        }
    } finally { $archive.Dispose() }
}
$pack = [IO.File]::ReadAllText($PackFile)
if ($pack -notmatch '(?m)^minecraft\s*=\s*"([^"]+)"') { throw 'Missing Minecraft version.' }
$minecraft = $Matches[1]
if ($pack -notmatch '(?m)^neoforge\s*=\s*"([^"]+)"') { throw 'Missing NeoForge version.' }
$neoforge = $Matches[1]
$iconPath = Join-Path $repo 'installer-assets\Pantarei.png'
if (-not (Test-Path -LiteralPath $iconPath -PathType Leaf)) { throw 'Missing Pantarei instance icon.' }
$stage = Join-Path $repo ('.build\installer-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path "$stage\.minecraft" -Force | Out-Null
try {
Copy-Item -LiteralPath $iconPath -Destination "$stage\Pantarei.png"
foreach ($name in @('Pantarei.Core.ps1','Pantarei.Update.ps1','Pantarei.Run.ps1')) { Copy-Item -LiteralPath "$repo\windows\$name" -Destination "$stage\.minecraft" }
$settings=@{packUrl=$PackUrl; minecraft=$minecraft; neoforge=$neoforge; side='client'} | ConvertTo-Json
[IO.File]::WriteAllText("$stage\.minecraft\Pantarei.Settings.json",$settings,[Text.UTF8Encoding]::new($false))
New-Item -ItemType Directory -Path "$repo\dist" -Force | Out-Null
Save-PantareiBootstrap "$stage\.minecraft\packwiz-installer-bootstrap.jar"
$jar = [IO.Compression.ZipFile]::OpenRead("$stage\.minecraft\packwiz-installer-bootstrap.jar")
try {
    if (-not $jar.GetEntry('META-INF/MANIFEST.MF')) { throw 'Invalid bootstrap JAR.' }
} finally { $jar.Dispose() }
$components = @(
    @{ uid = 'org.lwjgl3'; version = '3.3.3'; dependencyOnly = $true },
    @{ uid = 'net.minecraft'; version = $minecraft; important = $true },
    @{ uid = 'net.neoforged'; version = $neoforge }
)
$manifest = @{ formatVersion = 1; components = $components } | ConvertTo-Json -Depth 5
[IO.File]::WriteAllText("$stage\mmc-pack.json", $manifest, [Text.UTF8Encoding]::new($false))
$instance = @"
[General]
InstanceType=OneSix
name=Pantarei
iconKey=Pantarei
OverrideCommands=true
PreLaunchCommand=powershell.exe -NoProfile -ExecutionPolicy Bypass -File "`$INST_MC_DIR/Pantarei.Update.ps1"
PostExitCommand=
WrapperCommand=powershell.exe -NoProfile -ExecutionPolicy Bypass -File "`$INST_MC_DIR/Pantarei.Run.ps1"
OverrideJavaLocation=false
OverrideJavaArgs=false
OverrideMemory=true
MinMemAlloc=1024
MaxMemAlloc=6144
"@
[IO.File]::WriteAllText("$stage\instance.cfg", $instance, [Text.UTF8Encoding]::new($false))
$zipPath = Join-Path $repo 'dist\Pantarei-Installer.zip'
$temporaryZip = Join-Path $repo ('dist\installer-' + [guid]::NewGuid().ToString('N') + '.zip')
New-PantareiZip $stage $temporaryZip
Move-Item -LiteralPath $temporaryZip -Destination $zipPath -Force
$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText("$zipPath.sha256", "$hash  Pantarei-Installer.zip`n", [Text.UTF8Encoding]::new($false))
Write-Host "Built: $zipPath ($((Get-Item -LiteralPath $zipPath).Length) bytes)"
Write-Host "First Play downloads the full pack from: $PackUrl"
Write-Host 'The ZIP follows the published branch. Commit and push the prepared repository changes before sharing.'
} finally {
    $buildRoot = [IO.Path]::GetFullPath((Join-Path $repo '.build')).TrimEnd('\')
    $stagePath = [IO.Path]::GetFullPath($stage)
    if (-not $stagePath.StartsWith($buildRoot + '\installer-', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe staging cleanup path.' }
    if (Test-Path -LiteralPath $stagePath) { Remove-Item -LiteralPath $stagePath -Recurse -Force }
}

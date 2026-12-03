[CmdletBinding()]
param(
    [string]$PackUrl = 'https://raw.githubusercontent.com/tryywey/Pantarei/main/pack.toml'
)
$ErrorActionPreference = 'Stop'
if ($PackUrl -notmatch '^https://[^\s"<>]+/pack\.toml$') { throw 'PackUrl must be an HTTPS pack.toml URL without spaces or quotes.' }
$repo = $PSScriptRoot
$pack = [IO.File]::ReadAllText("$repo\pack.toml")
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
New-Item -ItemType Directory -Path "$repo\dist" -Force | Out-Null
$bootstrapUrl = 'https://github.com/packwiz/packwiz-installer-bootstrap/releases/download/v0.0.3/packwiz-installer-bootstrap.jar'
Invoke-WebRequest -Uri $bootstrapUrl -OutFile "$stage\.minecraft\packwiz-installer-bootstrap.jar"
Add-Type -AssemblyName System.IO.Compression.FileSystem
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
PreLaunchCommand="`$INST_JAVA" -jar packwiz-installer-bootstrap.jar $PackUrl
PostExitCommand=
WrapperCommand=
OverrideJavaLocation=false
OverrideJavaArgs=false
OverrideMemory=true
MinMemAlloc=1024
MaxMemAlloc=6144
"@
[IO.File]::WriteAllText("$stage\instance.cfg", $instance, [Text.UTF8Encoding]::new($false))
$zipPath = Join-Path $repo 'dist\Pantarei-Installer.zip'
$temporaryZip = Join-Path $repo ('dist\installer-' + [guid]::NewGuid().ToString('N') + '.zip')
[IO.Compression.ZipFile]::CreateFromDirectory($stage, $temporaryZip, [IO.Compression.CompressionLevel]::Optimal, $false)
Move-Item -LiteralPath $temporaryZip -Destination $zipPath -Force
$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText("$zipPath.sha256", "$hash  Pantarei-Installer.zip`n", [Text.UTF8Encoding]::new($false))
Write-Host "Built: $zipPath ($((Get-Item -LiteralPath $zipPath).Length) bytes)"
Write-Host "First Play downloads the full pack from: $PackUrl"
Write-Host 'The ZIP follows the published branch. Publish the prepared repository changes before sharing.'
} finally {
    $buildRoot = [IO.Path]::GetFullPath((Join-Path $repo '.build')).TrimEnd('\')
    $stagePath = [IO.Path]::GetFullPath($stage)
    if (-not $stagePath.StartsWith($buildRoot + '\installer-', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe staging cleanup path.' }
    if (Test-Path -LiteralPath $stagePath) { Remove-Item -LiteralPath $stagePath -Recurse -Force }
}

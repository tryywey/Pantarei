param([ValidateSet('player','server')][string]$Edition='player',[string]$PackFile="$PSScriptRoot\pack.toml",[string]$PackUrl='')
$ErrorActionPreference = 'Stop'
if (-not $PackUrl) { $PackUrl='https://raw.githubusercontent.com/tryywey/Pantarei/main/pack.toml' }
if ($PackUrl -notmatch '^https://raw\.githubusercontent\.com/tryywey/Pantarei/(main|[a-f0-9]{40})/pack\.toml$') { throw 'Use an official main or commit-pinned pack URL.' }
$pack=[IO.File]::ReadAllText($PackFile)
if ($pack -notmatch '(?m)^minecraft\s*=\s*"([^"]+)"') { throw 'Missing Minecraft version.' }; $mc=$Matches[1]
if ($pack -notmatch '(?m)^neoforge\s*=\s*"([^"]+)"') { throw 'Missing NeoForge version.' }; $nf=$Matches[1]
$repo=$PSScriptRoot
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$stage=Join-Path $repo ('.build\windows-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage -Force | Out-Null
try {
    New-Item -ItemType Directory -Path "$repo\dist" -Force | Out-Null
    foreach ($name in @('Pantarei.cmd','Pantarei.ps1','Pantarei.Core.ps1','Huong dan.txt')) { Copy-Item -LiteralPath "$repo\windows\$name" -Destination $stage }
    Copy-Item -LiteralPath "$repo\installer-assets\Pantarei.ico" -Destination $stage
    $settings=@{packUrl=$PackUrl; minecraft=$mc; neoforge=$nf; side=$(if ($Edition -eq 'server') {'server'} else {'client'})} | ConvertTo-Json
    [IO.File]::WriteAllText("$stage\Pantarei.Settings.json",$settings,[Text.UTF8Encoding]::new($false))
    $outputName=if ($Edition -eq 'server') {'Pantarei-Server-Windows.zip'} else {'Pantarei-Windows.zip'}
    $zip=Join-Path $repo "dist\$outputName"
    $temporaryZip=Join-Path $repo ('dist\windows-' + [guid]::NewGuid().ToString('N') + '.zip')
    [IO.Compression.ZipFile]::CreateFromDirectory($stage,$temporaryZip,[IO.Compression.CompressionLevel]::Optimal,$false)
    Move-Item -LiteralPath $temporaryZip -Destination $zip -Force
    $hash=(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText("$zip.sha256","$hash  $outputName`n",[Text.UTF8Encoding]::new($false))
    Write-Host "Built: $zip ($((Get-Item -LiteralPath $zip).Length) bytes)"
} finally {
    $resolved=[IO.Path]::GetFullPath($stage)
    if (-not $resolved.StartsWith([IO.Path]::GetFullPath("$repo\.build").TrimEnd('\') + '\windows-', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe staging cleanup path.' }
    if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}

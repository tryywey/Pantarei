$ErrorActionPreference = 'Stop'
$repo=$PSScriptRoot
Add-Type -AssemblyName System.IO.Compression.FileSystem
$stage=Join-Path $repo ('.build\windows-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage -Force | Out-Null
try {
    foreach ($name in @('Pantarei.cmd','Pantarei.ps1','Pantarei.Core.ps1','Huong dan.txt')) { Copy-Item -LiteralPath "$repo\windows\$name" -Destination $stage }
    Copy-Item -LiteralPath "$repo\installer-assets\Pantarei.ico" -Destination $stage
    $zip=Join-Path $repo 'dist\Pantarei-Windows.zip'
    $temporaryZip=Join-Path $repo ('dist\windows-' + [guid]::NewGuid().ToString('N') + '.zip')
    [IO.Compression.ZipFile]::CreateFromDirectory($stage,$temporaryZip,[IO.Compression.CompressionLevel]::Optimal,$false)
    Move-Item -LiteralPath $temporaryZip -Destination $zip -Force
    $hash=(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText("$zip.sha256","$hash  Pantarei-Windows.zip`n",[Text.UTF8Encoding]::new($false))
    Write-Host "Built: $zip ($((Get-Item -LiteralPath $zip).Length) bytes)"
} finally {
    $resolved=[IO.Path]::GetFullPath($stage)
    if (-not $resolved.StartsWith([IO.Path]::GetFullPath("$repo\.build").TrimEnd('\') + '\windows-', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe staging cleanup path.' }
    if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}

$ErrorActionPreference='Stop'
$project=Split-Path $PSScriptRoot -Parent
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('pantarei-installers-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path "$fixture\windows","$fixture\installer-assets","$fixture\dist" -Force | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
try {
    Copy-Item "$project\build-installer.ps1","$project\build-windows-installer.ps1","$project\pack.toml" -Destination $fixture
    Copy-Item "$project\windows\*" -Destination "$fixture\windows"
    Copy-Item "$project\installer-assets\Pantarei.png","$project\installer-assets\Pantarei.ico" -Destination "$fixture\installer-assets"
    # Package layout test only. Real verifier mismatch and backend pin are tested separately.
    $stub=@'
function Save-PantareiBootstrap([string]$Path) {
    $archive=[IO.Compression.ZipFile]::Open($Path,[IO.Compression.ZipArchiveMode]::Create)
    try { $entry=$archive.CreateEntry('META-INF/MANIFEST.MF'); $writer=[IO.StreamWriter]::new($entry.Open()); try { $writer.Write('Manifest-Version: 1.0') } finally { $writer.Dispose() } } finally { $archive.Dispose() }
}
'@
    [IO.File]::WriteAllText("$fixture\windows\Pantarei.Core.ps1",$stub)
    & "$fixture\build-installer.ps1"
    $zip=[IO.Compression.ZipFile]::OpenRead("$fixture\dist\Pantarei-Installer.zip")
    try {
        foreach ($name in @('.minecraft/Pantarei.Update.ps1','.minecraft/Pantarei.Run.ps1','.minecraft/Pantarei.Core.ps1','.minecraft/Pantarei.Settings.json','mmc-pack.json','instance.cfg')) { if (-not $zip.GetEntry($name)) { throw "Missing $name" } }
        $reader=[IO.StreamReader]::new($zip.GetEntry('instance.cfg').Open()); try { $cfg=$reader.ReadToEnd() } finally { $reader.Dispose() }
        if ($cfg -notmatch 'PreLaunchCommand=.*Pantarei.Update.ps1' -or $cfg -notmatch 'WrapperCommand=.*Pantarei.Run.ps1') { throw 'Prism update/run workflow missing' }
        $reader=[IO.StreamReader]::new($zip.GetEntry('mmc-pack.json').Open()); try { $mmc=$reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
        if ((@($mmc.components | Where-Object uid -eq 'net.neoforged')[0]).version -ne '21.1.265') { throw 'Prism loader version mismatch' }
    } finally { $zip.Dispose() }
    & "$fixture\build-windows-installer.ps1"
    & "$fixture\build-windows-installer.ps1" -Edition server
    foreach ($name in @('Pantarei-Windows.zip','Pantarei-Server-Windows.zip')) {
        $zip=[IO.Compression.ZipFile]::OpenRead("$fixture\dist\$name")
        try {
            $reader=[IO.StreamReader]::new($zip.GetEntry('Pantarei.Settings.json').Open()); try { $settings=$reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
            $expected=if ($name -like '*Server*') {'server'} else {'client'}
            if ($settings.side -ne $expected -or $settings.minecraft -ne '1.21.1' -or $settings.neoforge -ne '21.1.265') { throw 'Windows edition settings mismatch' }
            if ($zip.Entries | Where-Object FullName -Like 'mods/*') { throw 'Unexpected full-pack payload' }
        } finally { $zip.Dispose() }
    }
    Write-Host 'PASS: synthetic Prism prelaunch/wrapper and loader definition; Windows Player/Server settings and ZIP workflows; no network or game launch.'
} finally {
    $resolved=[IO.Path]::GetFullPath($fixture)
    if (-not $resolved.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\pantarei-installers-',[StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe cleanup' }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}

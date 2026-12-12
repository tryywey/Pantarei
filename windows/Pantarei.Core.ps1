Set-StrictMode -Version Latest

function Test-Java21([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    $releaseFile=Join-Path (Split-Path (Split-Path $Path -Parent) -Parent) 'release'
    return (Test-Path -LiteralPath $releaseFile) -and ([IO.File]::ReadAllText($releaseFile) -match '(?m)^JAVA_VERSION="21(?:\.|\+|\")')
}

function Find-Java21([string]$Root) {
    $candidates=@()
    if (Test-Path -LiteralPath "$Root\java-path.txt") { $candidates+=[IO.File]::ReadAllText("$Root\java-path.txt").Trim() }
    if ($env:JAVA_HOME) { $candidates+=Join-Path $env:JAVA_HOME 'bin\java.exe' }
    $onPath=Get-Command java.exe -ErrorAction SilentlyContinue
    if ($onPath) { $candidates+=$onPath.Source }
    foreach ($base in @("$env:APPDATA\PrismLauncher\java","$env:APPDATA\.minecraft\runtime","$env:APPDATA\.tlauncher\jvms","$env:ProgramFiles\Eclipse Adoptium","$env:ProgramFiles\Microsoft","$env:ProgramFiles\Java")) {
        if (Test-Path -LiteralPath $base) { $candidates+=@(Get-ChildItem -LiteralPath $base -Filter java.exe -File -Recurse -Depth 4 -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName) }
    }
    foreach ($candidate in $candidates | Select-Object -Unique) { if (Test-Java21 $candidate) { return $candidate } }
    return $null
}

function Save-VerifiedDownload([string]$Url,[string]$Path,[string]$Sha256) {
    if ($Url -notmatch '^https://' -or $Sha256 -notmatch '^[a-fA-F0-9]{64}$') { throw 'Invalid download URL or checksum.' }
    $partial=$Path+'.partial'
    try {
        Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $partial
        if ((Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash -ine $Sha256) { throw 'File tải về không đúng checksum. Hãy thử lại.' }
        Move-Item -LiteralPath $partial -Destination $Path -Force
    } finally { if (Test-Path -LiteralPath $partial) { Remove-Item -LiteralPath $partial -Force } }
}

function Quote-WindowsArgument([string]$Value) {
    return '"'+[regex]::Replace([regex]::Replace($Value,'(\\*)"','$1$1\"'),'(\\+)$','$1$1')+'"'
}

function Invoke-JavaProcess([string]$Java,[string[]]$Arguments,[string]$WorkingDirectory,[string]$Log) {
    $info=New-Object Diagnostics.ProcessStartInfo
    $info.FileName=$Java; $info.WorkingDirectory=$WorkingDirectory
    $info.Arguments=($Arguments | ForEach-Object { Quote-WindowsArgument $_ }) -join ' '
    $info.UseShellExecute=$false; $info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$true; $info.RedirectStandardError=$true
    $process=New-Object Diagnostics.Process; $process.StartInfo=$info
    try {
        $process.Start() | Out-Null
        $stdout=$process.StandardOutput.ReadToEndAsync(); $stderr=$process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $output=$stdout.GetAwaiter().GetResult()+$stderr.GetAwaiter().GetResult()
        [IO.File]::WriteAllText($Log,$output,[Text.UTF8Encoding]::new($false))
        return $process.ExitCode
    } finally { $process.Dispose() }
}

function Get-BytesHash([byte[]]$Bytes) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-','').ToLowerInvariant() } finally { $sha.Dispose() }
}
function Get-RemoteBytes([string]$Url) {
    $response=Invoke-WebRequest -UseBasicParsing -Uri $Url
    return ,$response.RawContentStream.ToArray()
}
function Get-PackPlan([string]$PackUrl) {
    if ($PackUrl -notmatch '^https://raw\.githubusercontent\.com/tryywey/Pantarei/(main|[a-f0-9]{40})/pack\.toml$') { throw 'Use an official Pantarei main or full commit-pinned pack URL.' }
    $revision=$Matches[1]; $path='pack.toml'
    if ($revision -eq 'main') { $revision=(Invoke-RestMethod -Uri 'https://api.github.com/repos/tryywey/Pantarei/branches/main').commit.sha }
    if ($revision -notmatch '^[a-f0-9]{40}$') { throw 'Invalid release revision.' }
    $tree=Invoke-RestMethod -Uri "https://api.github.com/repos/tryywey/Pantarei/git/trees/${revision}?recursive=1"
    if ($tree.truncated -or @($tree.tree | Where-Object { $_.path -match '(?i)(^|/)web_server\.json($|\.)' }).Count) { throw 'Unsafe historical release: sensitive configuration path or incomplete tree. No credential was retrieved.' }
    $pinned="https://raw.githubusercontent.com/tryywey/Pantarei/$revision/$path"
    $pack=[Text.Encoding]::UTF8.GetString((Get-RemoteBytes $pinned))
    if ($pack -notmatch '(?m)^minecraft\s*=\s*"([^"\r\n]+)"') { throw 'Missing Minecraft version.' }; $mc=$Matches[1]
    if ($pack -notmatch '(?m)^neoforge\s*=\s*"([^"\r\n]+)"') { throw 'Missing NeoForge version.' }; $nf=$Matches[1]
    if ($pack -notmatch '(?m)^hash\s*=\s*"([a-f0-9]{64})"') { throw 'Invalid index checksum.' }; $hash=$Matches[1]
    if ($pack -notmatch '(?m)^file\s*=\s*"([^"\r\n]+)"') { throw 'Missing index path.' }
    $indexUrl=([Uri]::new([Uri]$pinned,$Matches[1])).AbsoluteUri
    if (-not $indexUrl.StartsWith("https://raw.githubusercontent.com/tryywey/Pantarei/$revision/",[StringComparison]::Ordinal)) { throw 'Index must stay in the pinned release.' }
    $bytes=Get-RemoteBytes $indexUrl
    if ((Get-BytesHash $bytes) -cne $hash) { throw 'Pack/index checksum mismatch.' }
    $index=[Uri]::UnescapeDataString([Text.Encoding]::UTF8.GetString($bytes))
    $index=[regex]::Replace($index,'\\u([a-fA-F0-9]{4})',{param($m) [char][Convert]::ToInt32($m.Groups[1].Value,16)})
    if ($index -match '(?i)web_server\.json') { throw 'Sensitive configuration in release index; update/rollback rejected.' }
    return [pscustomobject]@{PackUrl=$pinned; Commit=$revision; Minecraft=$mc; NeoForge=$nf}
}
function Enter-GameLease([string]$GameDirectory) {
    return [IO.File]::Open((Join-Path $GameDirectory '.pantarei-session.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
}
function Get-MinecraftProcesses {
    return @(Get-CimInstance Win32_Process -Filter "Name='java.exe' OR Name='javaw.exe'" -ErrorAction Stop)
}
function Assert-GameStopped([string]$GameDirectory) {
    $target=[IO.Path]::GetFullPath($GameDirectory).TrimEnd('\','/')
    foreach ($process in Get-MinecraftProcesses) {
        $line=[string]$process.CommandLine
        if (-not $line) { throw 'Cannot inspect a Java process. Close Java/Minecraft before updating.' }
        if ($line -notmatch 'net\.minecraft|modlauncher|neoforged|fabricmc|quiltmc') { continue }
        if ($line -match '--gameDir\s+(?:"([^"]+)"|(\S+))') {
            $dir=if ($Matches[1]) {$Matches[1]} else {$Matches[2]}
            if ([IO.Path]::GetFullPath($dir).TrimEnd('\','/') -ine $target) { continue }
        }
        throw 'Minecraft may be running for this installation. Close it before updating.'
    }
}
function Assert-LoaderVersions($Plan,[string]$Minecraft,[string]$NeoForge,[string]$PrismManifest='') {
    if ($PrismManifest) {
        $mmc=Get-Content -LiteralPath $PrismManifest -Raw | ConvertFrom-Json
        $Minecraft=(@($mmc.components | Where-Object uid -eq 'net.minecraft') | Select-Object -First 1).version
        $NeoForge=(@($mmc.components | Where-Object uid -eq 'net.neoforged') | Select-Object -First 1).version
    }
    if ($Minecraft -cne $Plan.Minecraft -or $NeoForge -cne $Plan.NeoForge) { throw "Set launcher versions to Minecraft $($Plan.Minecraft) / NeoForge $($Plan.NeoForge), then retry. Pack files have not been updated." }
}
function Invoke-PackUpdate([string]$Java,[string]$Bootstrap,[string]$PackUrl,[string]$GameDirectory,[string]$Minecraft='1.21.1',[string]$NeoForge='21.1.265',[string]$PrismManifest='',[ValidateSet('client','server')][string]$Side='client',[switch]$RestartRelease) {
    $lease=Enter-GameLease $GameDirectory
    try {
        Assert-GameStopped $GameDirectory
        if (-not (Test-Java21 $Java)) { throw 'Select Java 21 before updating.' }
        $pending=Join-Path $GameDirectory '.pantarei-pending-url.txt'
        if (-not $RestartRelease -and (Test-Path -LiteralPath $pending)) { $PackUrl=[IO.File]::ReadAllText($pending).Trim() }
        $plan=Get-PackPlan $PackUrl
        Assert-LoaderVersions $plan $Minecraft $NeoForge $PrismManifest
        $backend=Join-Path (Split-Path $Bootstrap -Parent) 'packwiz-installer-0.5.14.jar'
        $backendHash='c9f646908d340d84773948a9a7d98bc1dae250d35e1016dc6e2b8459760b5598'
        if (-not (Test-Path -LiteralPath $backend) -or (Get-FileHash -LiteralPath $backend -Algorithm SHA256).Hash -ine $backendHash) {
            Save-VerifiedDownload 'https://github.com/packwiz/packwiz-installer/releases/download/v0.5.14/packwiz-installer.jar' $backend $backendHash
        }
        if (-not (Test-Path -LiteralPath $Bootstrap) -or (Get-FileHash -LiteralPath $Bootstrap -Algorithm SHA256).Hash -ine (Get-PantareiBootstrapSha256)) { throw 'Bootstrap checksum mismatch; reinstall the verified updater.' }
        [IO.File]::WriteAllText($pending,$plan.PackUrl)
        # Keep Packwiz's own manifest and recovery. Never mirror/delete the user's mods directory.
        $exitCode=Invoke-JavaProcess $Java @('-jar',$Bootstrap,'--bootstrap-no-update','--bootstrap-main-jar',$backend,'-g','-s',$Side,$plan.PackUrl) $GameDirectory (Join-Path (Split-Path $Bootstrap -Parent) 'update.log')
        if ($exitCode -ne 0) { throw 'Update incomplete. Keep Minecraft closed and retry the same pinned release; retain packwiz.json. See update.log.' }
        Remove-Item -LiteralPath $pending -Force
        return $plan
    } finally { $lease.Dispose() }
}
function Invoke-GuardedGame([string]$GameDirectory,[string[]]$GameCommand) {
    if ($GameCommand.Count -lt 1) { throw 'Missing Prism game command.' }
    $lease=Enter-GameLease $GameDirectory
    try {
        Assert-GameStopped $GameDirectory
        if (Test-Path -LiteralPath (Join-Path $GameDirectory '.pantarei-pending-url.txt')) { throw 'A Packwiz update is incomplete. Retry the updater successfully before launching.' }
        $executable=$GameCommand[0]; $arguments=@($GameCommand | Select-Object -Skip 1)
        $info=New-Object Diagnostics.ProcessStartInfo
        $info.FileName=$executable; $info.WorkingDirectory=$GameDirectory
        $info.Arguments=($arguments | ForEach-Object { Quote-WindowsArgument $_ }) -join ' '
        $info.UseShellExecute=$false; $info.CreateNoWindow=$true
        $process=New-Object Diagnostics.Process; $process.StartInfo=$info
        try { $process.Start() | Out-Null; $process.WaitForExit(); return $process.ExitCode }
        finally { $process.Dispose() }
    } finally { $lease.Dispose() }
}

function Get-PantareiBootstrapSha256 { 'a8fbb24dc604278e97f4688e82d3d91a318b98efc08d5dbfcbcbcab6443d116c' }
function Save-PantareiBootstrap([string]$Path) {
    Save-VerifiedDownload 'https://github.com/packwiz/packwiz-installer-bootstrap/releases/download/v0.0.3/packwiz-installer-bootstrap.jar' $Path (Get-PantareiBootstrapSha256)
}

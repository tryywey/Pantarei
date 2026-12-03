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

function Invoke-PackUpdate([string]$Java,[string]$Bootstrap,[string]$PackUrl,[string]$GameDirectory) {
    $exitCode=Invoke-JavaProcess $Java @('-jar',$Bootstrap,'-s','client',$PackUrl) $GameDirectory (Join-Path (Split-Path $Bootstrap -Parent) 'update.log')
    if ($exitCode -ne 0) { throw 'Cập nhật chưa hoàn tất. Hãy thử lại khi mạng ổn định. Chi tiết trong update.log.' }
}

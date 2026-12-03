$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Windows.Forms
. "$PSScriptRoot\Pantarei.Core.ps1"
$root=Join-Path $env:LOCALAPPDATA 'Pantarei'
$game=Join-Path $root 'minecraft'
$mutex=New-Object Threading.Mutex($false,'Local\PantareiUpdater')
$locked=$false
try {
    try { $locked=$mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked=$true }
    if (-not $locked) { throw 'Pantarei đang cập nhật ở cửa sổ khác.' }
    $firstRun=-not (Test-Path -LiteralPath "$game\.pantarei-ready")
    New-Item -ItemType Directory -Path $root,$game -Force | Out-Null
    foreach ($name in @('Pantarei.ps1','Pantarei.Core.ps1','Pantarei.ico')) {
        $from=Join-Path $PSScriptRoot $name; $to=Join-Path $root $name
        if ([IO.Path]::GetFullPath($from) -ine [IO.Path]::GetFullPath($to)) { Copy-Item -LiteralPath $from -Destination $to -Force }
    }
    $java=Find-Java21 $root
    if (-not $java) {
        [Windows.Forms.MessageBox]::Show('Hãy chọn java.exe của Java 21 đã cài trên máy (có thể dùng Java đi kèm launcher). Pantarei không tự tải thêm Java.','Pantarei','OK','Information') | Out-Null
        $picker=New-Object Windows.Forms.OpenFileDialog
        $picker.Title='Chọn Java 21'; $picker.Filter='Java|java.exe'; $picker.FileName='java.exe'
        if ($picker.ShowDialog() -ne 'OK') { return }
        $java=$picker.FileName; $picker.Dispose()
        if (-not (Test-Java21 $java)) { throw 'File đã chọn không phải Java 21. Cài Java 21 rồi mở lại Pantarei.' }
    }
    [IO.File]::WriteAllText("$root\java-path.txt",$java,[Text.UTF8Encoding]::new($false))
    $bootstrap=Join-Path $root 'packwiz-installer-bootstrap.jar'
    $checksum='a8fbb24dc604278e97f4688e82d3d91a318b98efc08d5dbfcbcbcab6443d116c'
    if (-not (Test-Path -LiteralPath $bootstrap) -or (Get-FileHash -LiteralPath $bootstrap -Algorithm SHA256).Hash -ine $checksum) {
        Write-Host 'Đang tải bộ cập nhật Pantarei...'
        Save-VerifiedDownload 'https://github.com/packwiz/packwiz-installer-bootstrap/releases/download/v0.0.3/packwiz-installer-bootstrap.jar' $bootstrap $checksum
    }
    $shell=New-Object -ComObject WScript.Shell
    $shortcut=$shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Pantarei.lnk'))
    $shortcut.TargetPath="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $shortcut.Arguments='-NoProfile -ExecutionPolicy Bypass -File '+(Quote-WindowsArgument "$root\Pantarei.ps1")
    $shortcut.WorkingDirectory=$root; $shortcut.IconLocation="$root\Pantarei.ico,0"; $shortcut.Save()
    Write-Host 'Đang cập nhật Pantarei. Lần đầu sẽ tải cả pack; những lần sau chỉ tải thay đổi.'
    Invoke-PackUpdate $java $bootstrap 'https://raw.githubusercontent.com/tryywey/Pantarei/main/pack.toml' $game
    if ($firstRun) {
        [IO.File]::WriteAllText("$game\.pantarei-ready",'Pantarei')
        [Windows.Forms.Clipboard]::SetText($game)
        $message="Đã tải Pantarei.`n`nTrong launcher, chọn thư mục game này:`n$game`n`nĐường dẫn đã được chép để dán bằng Ctrl+V.`nDùng Minecraft 1.21.1 và NeoForge 21.1.265 (cài một lần qua launcher).`n`nTừ lần sau, mở shortcut Pantarei để cập nhật rồi mở launcher và chơi."
    } else { $message='Pantarei đã cập nhật xong. Bạn có thể mở launcher và chơi.' }
    [Windows.Forms.MessageBox]::Show($message,'Pantarei','OK','Information') | Out-Null
} catch {
    [Windows.Forms.MessageBox]::Show($_.Exception.Message,'Pantarei','OK','Error') | Out-Null
    exit 1
} finally {
    if ($locked) { $mutex.ReleaseMutex() }; $mutex.Dispose()
}

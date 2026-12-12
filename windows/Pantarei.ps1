param([string]$RollbackCommit,[string]$MinecraftVersion,[string]$NeoForgeVersion,[switch]$FollowStable)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Windows.Forms
. "$PSScriptRoot\Pantarei.Core.ps1"
$incoming=Get-Content -LiteralPath "$PSScriptRoot\Pantarei.Settings.json" -Raw | ConvertFrom-Json
$root=Join-Path $env:LOCALAPPDATA $(if ($incoming.side -eq 'server') {'Pantarei-Server'} else {'Pantarei'})
$game=Join-Path $root 'minecraft'
$mutex=New-Object Threading.Mutex($false,'Local\PantareiUpdater')
$locked=$false
try {
    try { $locked=$mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked=$true }
    if (-not $locked) { throw 'Pantarei đang cập nhật ở cửa sổ khác.' }
    $firstRun=-not (Test-Path -LiteralPath "$game\.pantarei-ready")
    New-Item -ItemType Directory -Path $root,$game -Force | Out-Null
    foreach ($name in @('Pantarei.ps1','Pantarei.Core.ps1','Pantarei.ico','Pantarei.Settings.json')) {
        $from=Join-Path $PSScriptRoot $name; $to=Join-Path $root $name
        if ([IO.Path]::GetFullPath($from) -ine [IO.Path]::GetFullPath($to)) { Copy-Item -LiteralPath $from -Destination $to -Force }
    }
    $settings=Get-Content -LiteralPath "$root\Pantarei.Settings.json" -Raw | ConvertFrom-Json
    if ($MinecraftVersion -or $NeoForgeVersion) {
        if (-not $MinecraftVersion -or -not $NeoForgeVersion) { throw 'Specify both configured launcher versions.' }
        [IO.File]::WriteAllText("$root\loader-versions.json",(@{minecraft=$MinecraftVersion;neoforge=$NeoForgeVersion} | ConvertTo-Json))
    }
    if (Test-Path -LiteralPath "$root\loader-versions.json") {
        $declared=Get-Content -LiteralPath "$root\loader-versions.json" -Raw | ConvertFrom-Json
        $settings.minecraft=$declared.minecraft; $settings.neoforge=$declared.neoforge
    }
    $url=$settings.packUrl
    if ($RollbackCommit) {
        if ($RollbackCommit -notmatch '^[a-f0-9]{40}$') { throw 'Use a full rollback commit SHA.' }
        $url=$url -replace '/(main|[a-f0-9]{40})/',"/$RollbackCommit/"
    } elseif (-not $FollowStable -and (Test-Path -LiteralPath "$root\release-url.txt")) { $url=[IO.File]::ReadAllText("$root\release-url.txt").Trim() }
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
    $checksum=Get-PantareiBootstrapSha256
    if (-not (Test-Path -LiteralPath $bootstrap) -or (Get-FileHash -LiteralPath $bootstrap -Algorithm SHA256).Hash -ine $checksum) {
        Write-Host 'Đang tải bộ cập nhật Pantarei...'
        Save-PantareiBootstrap $bootstrap
    }
    $shell=New-Object -ComObject WScript.Shell
    $shortcutName=if ($settings.side -eq 'server') {'Pantarei Server.lnk'} else {'Pantarei.lnk'}
    $shortcut=$shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) $shortcutName))
    $shortcut.TargetPath="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $shortcut.Arguments='-NoProfile -ExecutionPolicy Bypass -File '+(Quote-WindowsArgument "$root\Pantarei.ps1")
    $shortcut.WorkingDirectory=$root; $shortcut.IconLocation="$root\Pantarei.ico,0"; $shortcut.Save()
    Write-Host 'Đang cập nhật Pantarei. Lần đầu sẽ tải cả pack; những lần sau chỉ tải thay đổi.'
    Invoke-PackUpdate $java $bootstrap $url $game -Minecraft $settings.minecraft -NeoForge $settings.neoforge -Side $settings.side -RestartRelease:([bool]$RollbackCommit -or [bool]$FollowStable) | Out-Null
    if ($RollbackCommit) { [IO.File]::WriteAllText("$root\release-url.txt",$url) }
    if ($FollowStable -and (Test-Path -LiteralPath "$root\release-url.txt")) { Remove-Item -LiteralPath "$root\release-url.txt" -Force }
    if ($firstRun) {
        [IO.File]::WriteAllText("$game\.pantarei-ready",'Pantarei')
        [Windows.Forms.Clipboard]::SetText($game)
        $message="Đã tải Pantarei.`n`nThư mục game/server:`n$game`n`nĐường dẫn đã được chép để dán bằng Ctrl+V.`nDùng Minecraft $($settings.minecraft) và NeoForge $($settings.neoforge) qua launcher/server của bạn.`n`nTừ lần sau, mở shortcut Pantarei để cập nhật rồi mở launcher và chơi."
    } else { $message='Pantarei đã cập nhật xong. Bạn có thể mở launcher và chơi.' }
    [Windows.Forms.MessageBox]::Show($message,'Pantarei','OK','Information') | Out-Null
} catch {
    [Windows.Forms.MessageBox]::Show($_.Exception.Message,'Pantarei','OK','Error') | Out-Null
    exit 1
} finally {
    if ($locked) { $mutex.ReleaseMutex() }; $mutex.Dispose()
}

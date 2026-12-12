param([string]$RollbackCommit,[switch]$FollowStable)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\Pantarei.Core.ps1"
try {
    $settings=Get-Content -LiteralPath "$PSScriptRoot\Pantarei.Settings.json" -Raw | ConvertFrom-Json
    $url=$settings.packUrl
    if ($RollbackCommit) {
        if ($RollbackCommit -notmatch '^[a-f0-9]{40}$') { throw 'Use a full rollback commit SHA.' }
        $url=$url -replace '/(main|[a-f0-9]{40})/',"/$RollbackCommit/"
    } elseif (-not $FollowStable -and (Test-Path -LiteralPath "$PSScriptRoot\release-url.txt")) { $url=[IO.File]::ReadAllText("$PSScriptRoot\release-url.txt").Trim() }
    Invoke-PackUpdate $env:INST_JAVA "$PSScriptRoot\packwiz-installer-bootstrap.jar" $url $PSScriptRoot -PrismManifest (Join-Path (Split-Path $PSScriptRoot -Parent) 'mmc-pack.json') -RestartRelease:([bool]$RollbackCommit -or [bool]$FollowStable) | Out-Null
    if ($RollbackCommit) { [IO.File]::WriteAllText("$PSScriptRoot\release-url.txt",$url) }
    if ($FollowStable -and (Test-Path -LiteralPath "$PSScriptRoot\release-url.txt")) { Remove-Item -LiteralPath "$PSScriptRoot\release-url.txt" -Force }
} catch { Write-Error $_.Exception.Message; exit 1 }

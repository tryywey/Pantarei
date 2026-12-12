param([Parameter(ValueFromRemainingArguments=$true)][string[]]$GameCommand)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\Pantarei.Core.ps1"
try { $code=Invoke-GuardedGame $PSScriptRoot $GameCommand; exit $code }
catch { Write-Error $_.Exception.Message; exit 1 }

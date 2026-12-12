$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\windows\Pantarei.Core.ps1"
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('pantarei-runtime-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fixture -Force | Out-Null
$checks=0
function Check([bool]$Condition,[string]$Name) { if (-not $Condition) { throw "FAIL: $Name" }; $script:checks++; Write-Host "PASS: $Name" }
function Reject([scriptblock]$Action,[string]$Pattern) { $yes=$false; try { & $Action | Out-Null } catch { $yes=$_.Exception.Message -match $Pattern; if (-not $yes) { Write-Host $_.Exception.Message } }; Check $yes $Pattern }
try {
    function Get-MinecraftProcesses { @([pscustomobject]@{CommandLine='net.minecraft --gameDir "'+$fixture+'"'}) }
    Reject { Assert-GameStopped $fixture } 'Minecraft may be running'
    function Get-MinecraftProcesses { @() }
    $lease=Enter-GameLease $fixture
    Reject { Enter-GameLease $fixture } 'another process|being used'
    $lease.Dispose()
    $sha='f'*40
    $index="hash-format = `"sha256`"`n"
    $hash=Get-BytesHash ([Text.Encoding]::UTF8.GetBytes($index))
    $pack="[index]`nfile = `"index.toml`"`nhash = `"$hash`"`n[versions]`nminecraft = `"1.21.1`"`nneoforge = `"21.1.265`"`n"
    $unsafe=$false; $reads=0
    function Invoke-RestMethod([string]$Uri) {
        if ($Uri -like '*branches*') { return [pscustomobject]@{commit=[pscustomobject]@{sha=$sha}} }
        return [pscustomobject]@{truncated=$false;tree=@([pscustomobject]@{path=$(if ($unsafe) {'kubejs/config/web_server.json'} else {'pack.toml'})})}
    }
    function Get-RemoteBytes([string]$Url) { $script:reads++; return ,[Text.Encoding]::UTF8.GetBytes($(if ($Url.EndsWith('index.toml')) {$index} else {$pack})) }
    $plan=Get-PackPlan 'https://raw.githubusercontent.com/tryywey/Pantarei/main/pack.toml'
    Check ($plan.PackUrl -like "*/$sha/pack.toml") 'main resolved to immutable commit'
    Reject { Assert-LoaderVersions $plan '1.21.1' '21.1.264' } 'Set launcher versions'
    $unsafe=$true; $reads=0
    Reject { Get-PackPlan 'https://raw.githubusercontent.com/tryywey/Pantarei/main/pack.toml' } 'Unsafe historical release'
    Check ($reads -eq 0) 'unsafe rollback rejected before retrieving pack or credential contents'
    $unsafe=$false
    function Test-Java21 { return $true }
    function Save-VerifiedDownload { param($Url,$Path,$Sha256) [IO.File]::WriteAllText($Path,'synthetic backend') }
    function Get-PantareiBootstrapSha256 { return (Get-FileHash -LiteralPath "$fixture\fixture-bootstrap.jar" -Algorithm SHA256).Hash }
    [IO.File]::WriteAllText("$fixture\fixture-bootstrap.jar",'synthetic bootstrap')
    $exit=9
    function Invoke-JavaProcess { param($Java,$Arguments,$WorkingDirectory,$Log) return $exit }
    [IO.File]::WriteAllText("$fixture\packwiz.json",'retained recovery state')
    Reject { Invoke-PackUpdate 'fixture-java' "$fixture\fixture-bootstrap.jar" 'https://raw.githubusercontent.com/tryywey/Pantarei/main/pack.toml' $fixture } 'Update incomplete'
    Check ((Test-Path "$fixture\.pantarei-pending-url.txt") -and [IO.File]::ReadAllText("$fixture\packwiz.json") -eq 'retained recovery state') 'failure retains Packwiz state and pinned retry hint'
    Reject { Invoke-GuardedGame $fixture @('unused-executable') } 'update is incomplete'
    $exit=0
    Invoke-PackUpdate 'fixture-java' "$fixture\fixture-bootstrap.jar" 'https://raw.githubusercontent.com/tryywey/Pantarei/main/pack.toml' $fixture | Out-Null
    Check (-not (Test-Path "$fixture\.pantarei-pending-url.txt")) 'successful retry clears hint'
    $mmc=@{components=@(@{uid='net.minecraft';version='1.21.1'},@{uid='net.neoforged';version='21.1.265'})} | ConvertTo-Json -Depth 4
    [IO.File]::WriteAllText("$fixture\mmc-pack.json",$mmc)
    Assert-LoaderVersions $plan '' '' "$fixture\mmc-pack.json"
    Check $true 'Prism actual component versions match target'
    [IO.File]::WriteAllText("$fixture\child.ps1",'param([Parameter(ValueFromRemainingArguments=$true)][string[]]$Rest) if ($Rest -notcontains "argument with spaces") { exit 19 }; exit 7')
    # The product baseline is Windows PowerShell 5.1, so exercise that executable.
    $windowsPowerShell=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path -LiteralPath $windowsPowerShell -PathType Leaf)) { $windowsPowerShell=(Get-Command powershell.exe -ErrorAction Stop).Source }
    $childCode=Invoke-GuardedGame $fixture @($windowsPowerShell,'-NoProfile','-File',"$fixture\child.ps1",'argument with spaces')
    Check ($childCode -eq 7) 'guarded wrapper preserves spaced arguments and child exit code (synthetic process only)'
    Write-Host "RESULT: $checks runtime checks passed; no game launched."
} finally {
    $resolved=[IO.Path]::GetFullPath($fixture)
    if (-not $resolved.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\pantarei-runtime-',[StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe cleanup' }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}

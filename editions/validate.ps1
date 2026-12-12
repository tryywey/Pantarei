param(
    [Parameter(Mandatory=$true)][string]$Candidate,
    [string]$Policy = "$PSScriptRoot\policy.json"
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($Candidate).TrimEnd('\')
. "$PSScriptRoot\..\sync-safety.ps1"
Assert-Distribution $root
$edition = Split-Path $root -Leaf
if ($edition -eq 'server') {
    if (-not (Test-Path -LiteralPath $Policy -PathType Leaf)) { throw 'Missing edition policy.' }
    $policyObject = Get-Content -LiteralPath $Policy -Raw | ConvertFrom-Json
    $excluded = @($policyObject.server_exclude)
    foreach ($metadata in Get-ChildItem -LiteralPath (Join-Path $root 'mods') -Filter '*.pw.toml' -File) {
        $text = [IO.File]::ReadAllText($metadata.FullName)
        if ($text -notmatch '(?m)^filename\s*=\s*"([^"]+)"') { throw "Invalid edition metadata: $($metadata.Name)" }
        if ($excluded -contains $Matches[1]) { throw "Client-only mod in Server edition: $($Matches[1])" }
        if ($text -match '(?m)^side\s*=\s*"client"') { throw "Client-side metadata in Server edition: $($metadata.Name)" }
    }
}
Write-Output 'PASS: independent edition distribution validation'

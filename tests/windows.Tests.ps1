$ErrorActionPreference='Stop'
$project=Split-Path $PSScriptRoot -Parent
. "$project\windows\Pantarei.Core.ps1"
$fixture=Join-Path $project ('.build\windows-test-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path "$fixture\runtime\bin" -Force | Out-Null
try {
    [IO.File]::WriteAllText("$fixture\runtime\bin\java.exe",'fixture')
    [IO.File]::WriteAllText("$fixture\runtime\release",'JAVA_VERSION="21.0.7"')
    if (-not (Test-Java21 "$fixture\runtime\bin\java.exe")) { throw 'Java 21 not detected.' }
    [IO.File]::WriteAllText("$fixture\runtime\release",'JAVA_VERSION="17.0.1"')
    if (Test-Java21 "$fixture\runtime\bin\java.exe") { throw 'Wrong Java accepted.' }
    if ((Quote-WindowsArgument 'C:\game folder\') -cne '"C:\game folder\\"') { throw 'Windows quoting failed.' }
    $realJava=Find-Java21 $fixture
    if ($realJava) {
        if ((Invoke-JavaProcess $realJava @('-version') $fixture "$fixture\java.log") -ne 0) { throw 'Java stderr was treated as an error.' }
        if ([IO.File]::ReadAllText("$fixture\java.log") -notmatch '21\.') { throw 'Java stderr was not captured.' }
        $rejected=$false
        try { Invoke-PackUpdate $realJava "$fixture\missing.jar" 'https://example.invalid/pack.toml' $fixture } catch { $rejected=$true }
        if (-not $rejected) { throw 'Failed update was treated as success.' }
    }
    function Invoke-WebRequest {
        param([switch]$UseBasicParsing,[string]$Uri,[string]$OutFile)
        [IO.File]::WriteAllText($OutFile,'corrupt download')
    }
    $rejected=$false
    try { Save-VerifiedDownload 'https://example.invalid/file.jar' "$fixture\bootstrap.jar" ('0'*64) } catch { $rejected=$true }
    if (-not $rejected -or (Test-Path -LiteralPath "$fixture\bootstrap.jar") -or (Test-Path -LiteralPath "$fixture\bootstrap.jar.partial")) { throw 'Corrupt download retained.' }
    Remove-Item Function:\Invoke-WebRequest
    Write-Host 'PASS: Java detection, Windows path quoting, Java stderr handling, failed update, rejected/cleaned corrupt download.'
} finally {
    $path=[IO.Path]::GetFullPath($fixture)
    if (-not $path.StartsWith([IO.Path]::GetFullPath("$project\.build").TrimEnd('\')+'\windows-test-', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe fixture path.' }
    Remove-Item -LiteralPath $path -Recurse -Force
}

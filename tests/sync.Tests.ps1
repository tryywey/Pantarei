$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('pantarei-sync-test-' + [guid]::NewGuid().ToString('N'))
$repo = Join-Path $fixture 'repo'
$source = Join-Path $fixture 'source'
foreach ($directory in @("$repo\mods", "$source\mods", "$source\config")) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
Copy-Item -LiteralPath "$project\sync.ps1", "$project\personal-configs.json" -Destination $repo
[IO.File]::WriteAllText("$repo\download-policy.json", '{"preferModrinth":[],"directJars":[]}')
[IO.File]::WriteAllText("$repo\.packwizignore", "sync.ps1`npersonal-configs.json`ndownload-policy.json`n")
[IO.File]::WriteAllText("$repo\index.toml", "hash-format = `"sha256`"`n")
$indexHash = (Get-FileHash -LiteralPath "$repo\index.toml" -Algorithm SHA256).Hash.ToLowerInvariant()
$pack = [IO.File]::ReadAllText("$project\pack.toml")
$pack = [regex]::Replace($pack, '(?m)^hash\s*=\s*"[a-fA-F0-9]+"', "hash = `"$indexHash`"")
[IO.File]::WriteAllText("$repo\pack.toml", $pack)
& git -C $repo init --quiet
if ($LASTEXITCODE) { throw 'Cannot initialize fixture.' }
[IO.File]::WriteAllText("$repo\mods\raw.jar", 'AAAA')
[IO.File]::WriteAllText("$source\mods\raw.jar", 'BBBB')
[IO.File]::WriteAllText("$repo\mods\obsolete.jar", 'old')
[IO.File]::WriteAllText("$source\mods\tracked.jar", 'DDDD')
$oldHash = [BitConverter]::ToString([Security.Cryptography.SHA1]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('CCCC'))).Replace('-', '').ToLowerInvariant()
$metadata = "name = `"Tracked`"`nfilename = `"tracked.jar`"`nside = `"both`"`n[download]`nhash-format = `"sha1`"`nhash = `"$oldHash`"`nurl = `"https://example.invalid/tracked.jar`"`n"
[IO.File]::WriteAllText("$repo\mods\tracked.pw.toml", $metadata)
[IO.File]::WriteAllText("$source\config\demo-client.toml", 'personal = true')
[IO.File]::WriteAllText("$source\config\demo-server.toml", 'power = 8192')
& "$repo\sync.ps1" -Source $source -SkipDetection *> "$fixture\sync.log"
if ([IO.File]::ReadAllText("$repo\mods\raw.jar") -cne 'BBBB') { throw 'Same-size JAR replacement missed.' }
if ([IO.File]::ReadAllText("$repo\mods\tracked.jar") -cne 'DDDD') { throw 'Same-name metadata update missed.' }
if (Test-Path -LiteralPath "$repo\mods\tracked.pw.toml") { throw 'Stale metadata retained.' }
if (Test-Path -LiteralPath "$repo\mods\obsolete.jar") { throw 'Removed JAR retained.' }
$blocks = [regex]::Split([IO.File]::ReadAllText("$repo\index.toml"), '(?m)(?=^\[\[files\]\])')
foreach ($block in $blocks) {
    if ($block -match 'demo-client.toml' -and $block -notmatch 'preserve = true') { throw 'Personal config not preserved.' }
    if ($block -match 'demo-server.toml' -and $block -match 'preserve = true') { throw 'Gameplay config preserved incorrectly.' }
}
$before = (Get-FileHash -LiteralPath "$repo\index.toml" -Algorithm SHA256).Hash
& "$repo\sync.ps1" -Source $source -SkipDetection *> "$fixture\second.log"
if ((Get-FileHash -LiteralPath "$repo\index.toml" -Algorithm SHA256).Hash -cne $before) { throw 'Repeated sync is not stable.' }
$rejected = $false
try { & "$repo\sync.ps1" -Source $fixture -SkipDetection *> "$fixture\invalid.log" } catch { $rejected = $true }
if (-not $rejected -or (Get-FileHash -LiteralPath "$repo\index.toml" -Algorithm SHA256).Hash -cne $before) { throw 'Invalid source was not safely rejected.' }
function packwiz { $global:LASTEXITCODE = 9 }
$rejected = $false
try { & "$repo\sync.ps1" -Source $source -SkipDetection -Publish -Message 'must not publish' *> "$fixture\failure.log" } catch { $rejected = $true }
if (-not $rejected) { throw 'Packwiz failure was ignored.' }
$staged = & git -C $repo diff --cached --name-only
if ($staged) { throw 'Files were staged after failed refresh.' }
Remove-Item Function:\packwiz
Write-Host 'PASS: same-size JAR change, metadata replacement, removal, personal/gameplay policy, stable repeat, invalid source, failed refresh stops publication.'
Write-Host "Fixture retained for inspection: $fixture"

Set-StrictMode -Version Latest
$script:PackFolders = @('mods','config','defaultconfigs','kubejs','resourcepacks','shaderpacks','bivrik','CustomSkinLoader')
$script:PackRootFiles = @('pack.toml','index.toml','options.txt')
$script:SensitivePath = 'kubejs/config/web_server.json'

function Invoke-Checked {
    param([string]$Command, [string[]]$Arguments)
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed (exit $LASTEXITCODE)." }
}
function Write-Utf8([string]$Path, [string]$Text) {
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Get-Hash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Read-ModMetadata([string]$Text, [string]$Label = 'mod metadata') {
    if ($Text -notmatch '(?m)^filename\s*=\s*"([^"\\/]+)"\s*$') { throw "Invalid mod metadata filename in $Label." }
    $filename = $Matches[1]
    if ($Text -notmatch '(?m)^hash-format\s*=\s*"(sha1|sha256|sha512|md5)"\s*$') { throw "Unsupported metadata hash in $Label." }
    $algorithm = $Matches[1]
    if ($Text -notmatch '(?m)^hash\s*=\s*"([a-fA-F0-9]+)"\s*$') { throw "Missing metadata hash in $Label." }
    return [pscustomobject]@{ Filename=$filename; Algorithm=$algorithm; Hash=$Matches[1] }
}
function Get-TextHash([string]$Text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Test-SensitivePath([string]$Path) {
    # Match case variants, Windows separators and backups, not just one spelling.
    return ($Path.Replace('\','/').TrimStart('/') -match '(?i)(^|/)web_server\.json($|[./])')
}
function Test-PackPath([string]$Path) {
    if ($Path -match '\\|:|[\x00-\x1f"]|(^|/)\.\.?(/|$)' -or $Path.StartsWith('/')) { return $false }
    return ($Path -in $script:PackRootFiles -or ($Path.Split('/')[0] -in $script:PackFolders -and $Path.Contains('/')))
}
function Test-ExcludedPath([string]$Path) {
    return (Test-SensitivePath $Path) -or $Path -match '(?i)(^|/)(cache|caches|last-world-panorama|panoramas)(/|$)|\.bak($|\.)|\.backup$|\.log$|(^|/)(sodium-fingerprint\.json|players\.json|last-world-panorama\.json)$'
}
function Get-PackFiles([string]$Root, [switch]$IncludeExcluded) {
    $result = @{}
    foreach ($folder in $script:PackFolders) {
        $dir = Join-Path $Root $folder
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        # Do not follow even nested junctions, symbolic links or file reparse points.
        $pending = [Collections.Generic.Stack[string]]::new(); $pending.Push($dir)
        while ($pending.Count) {
            $current = Get-Item -LiteralPath $pending.Pop() -Force
            if ($current.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Reparse points are not permitted in pack inputs.' }
            foreach ($item in Get-ChildItem -LiteralPath $current.FullName -Force) {
                if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Reparse points are not permitted in pack inputs.' }
                if ($item.PSIsContainer) { $pending.Push($item.FullName); continue }
                $rel = $item.FullName.Substring($Root.Length + 1).Replace('\','/')
                if (-not (Test-PackPath $rel)) { throw 'Unsupported pack path.' }
                if ($folder -eq 'CustomSkinLoader' -and $rel -ne 'CustomSkinLoader/CustomSkinLoader.json') { continue }
                if ($folder -eq 'mods' -and $rel -notmatch '^mods/[^/]+\.(jar|pw\.toml)$') { continue }
                if ($IncludeExcluded -or -not (Test-ExcludedPath $rel)) { $result[$rel] = $item.FullName }
            }
        }
    }
    foreach ($file in $script:PackRootFiles) {
        $p = Join-Path $Root $file
        if (Test-Path -LiteralPath $p -PathType Leaf) {
            if ((Get-Item -LiteralPath $p).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Reparse points are not permitted in pack inputs.' }
            $result[$file] = $p
        }
    }
    return $result
}
function Get-SourceState([string]$Source) {
    $files = Get-PackFiles $Source
    $jars = @{}; $hashes = @{}; $lines = @()
    foreach ($folder in $script:PackFolders) {
        $lines += "directory`t$folder`t$(Test-Path -LiteralPath (Join-Path $Source $folder) -PathType Container)"
    }
    foreach ($path in @($files.Keys | Sort-Object -CaseSensitive)) {
        if ($path -in @('pack.toml','index.toml') -or $path.EndsWith('.pw.toml')) { continue }
        $hash = Get-Hash $files[$path]
        $hashes[$path] = $hash
        $lines += "$path`t$hash"
        if ($path -match '^mods/([^/]+\.jar)$') { $jars[$Matches[1]] = $hash }
    }
    if (-not $jars.Count) { throw 'Source has no active mod JARs.' }
    [pscustomobject]@{ Files = $files; Hashes = $hashes; Jars = $jars; ContentSha256 = Get-TextHash ($lines -join "`n") }
}
function Assert-CandidateSource($Files, $State) {
    foreach ($path in $State.Hashes.Keys | Where-Object { $_ -notlike 'mods/*' }) {
        if (-not $Files.ContainsKey($path) -or (Get-Hash $Files[$path]) -cne $State.Hashes[$path]) { throw 'Candidate does not match approved source files.' }
    }
    $represented = @{}
    foreach ($path in $Files.Keys | Where-Object { $_ -like 'mods/*' }) {
        if ($path.EndsWith('.jar')) {
            $name = $path.Substring(5)
            if (-not $State.Jars.ContainsKey($name) -or (Get-Hash $Files[$path]) -cne $State.Jars[$name]) { throw 'Candidate JAR differs from approved source.' }
        } else {
            $meta = Read-ModMetadata ([IO.File]::ReadAllText($Files[$path])) $path
            $name = $meta.Filename
            if (-not $State.Jars.ContainsKey($name)) { throw 'Unexpected candidate metadata.' }
            if ((Get-FileHash -LiteralPath $State.Files["mods/$name"] -Algorithm $meta.Algorithm).Hash -ine $meta.Hash) { throw 'Candidate metadata differs from approved source.' }
        }
        if ($represented.ContainsKey($name)) { throw 'Duplicate candidate mod representation.' }
        $represented[$name] = $true
    }
    if ($represented.Count -ne $State.Jars.Count) { throw 'Candidate mod inventory is incomplete.' }
}
function Assert-Approval($Approval, [string]$Source, $State, [string]$Head) {
    if ($Approval.schema -ne 1 -or [string]::IsNullOrWhiteSpace($Approval.approvedBy) -or [string]::IsNullOrWhiteSpace($Approval.baseline)) { throw 'Approval requires schema 1, approvedBy and a reviewed baseline name.' }
    if ([IO.Path]::GetFullPath($Approval.source).TrimEnd('\') -ine $Source -or $Approval.baseCommit -cne $Head) { throw 'Approval source or base commit mismatch.' }
    if ($Approval.sourceContentSha256 -cne $State.ContentSha256) { throw 'Unexpected source content. Review the dry-run before approving.' }
    $expected = @{}
    foreach ($jar in $Approval.jars) {
        if ($jar.file -match '[\\/]' -or $jar.file -notlike '*.jar' -or $jar.sha256 -notmatch '^[a-f0-9]{64}$' -or $expected.ContainsKey($jar.file)) { throw 'Invalid approval JAR inventory.' }
        $expected[$jar.file] = $jar.sha256
    }
    if ($expected.Count -ne $State.Jars.Count) { throw 'Unexpected source JAR inventory.' }
    foreach ($name in $State.Jars.Keys) {
        if (-not $expected.ContainsKey($name) -or $expected[$name] -cne $State.Jars[$name]) { throw 'Unexpected source JAR inventory or contents.' }
    }
}
function Assert-Distribution([string]$Root) {
    $all = Get-PackFiles $Root -IncludeExcluded
    foreach ($path in $all.Keys) { if (Test-SensitivePath $path) { throw 'Sensitive path in distribution candidate. Contents were not read.' } }
    $index = [IO.File]::ReadAllText((Join-Path $Root 'index.toml'))
    $seen = @{}
    foreach ($block in [regex]::Split($index, '(?m)(?=^\[\[files\]\])') | Select-Object -Skip 1) {
        if ($block -notmatch '(?m)^file = "([^"]+)"\r?$') { throw 'Invalid index path.' }
        $path = $Matches[1]
        if ((Test-SensitivePath $path) -or -not (Test-PackPath $path) -or (Test-ExcludedPath $path) -or $seen.ContainsKey($path)) { throw 'Sensitive, excluded, duplicate or unsupported indexed path.' }
        $seen[$path] = $true
        if (-not $all.ContainsKey($path)) { throw 'Indexed file missing from candidate.' }
        if ($block -notmatch '(?m)^hash = "([a-f0-9]{64})"\r?$' -or (Get-Hash $all[$path]) -cne $Matches[1]) { throw 'Candidate index content hash mismatch.' }
    }
    # Packwiz also has built-in ignore rules (for example nested README/.gitignore).
    # Validate every distributed entry, but do not override those rules here.
    $pack = [IO.File]::ReadAllText((Join-Path $Root 'pack.toml'))
    if ($pack -notmatch '(?m)^file\s*=\s*"index\.toml"\s*$') { throw 'Unsupported pack index path.' }
    if ($pack -notmatch '(?m)^hash = "([a-f0-9]{64})"\r?$' -or (Get-Hash (Join-Path $Root 'index.toml')) -cne $Matches[1]) { throw 'Pack index hash mismatch.' }
    foreach ($jar in $all.Keys | Where-Object { $_ -like 'mods/*.jar' }) {
        if ((Get-Item -LiteralPath $all[$jar]).Length -ge 100MB) { throw 'Direct JAR exceeds GitHub limit; verified download metadata is required.' }
    }
}
function Get-ChangedFiles($Before, $After) {
    foreach ($path in @(@($Before.Keys) + @($After.Keys) | Sort-Object -Unique)) {
        if (-not $Before.ContainsKey($path) -or -not $After.ContainsKey($path) -or (Get-Hash $Before[$path]) -cne (Get-Hash $After[$path])) { $path }
    }
}
function Assert-EmptyIndex([string]$Repo) {
    $staged = @(& git -C $Repo diff --cached --name-only)
    if ($LASTEXITCODE -ne 0 -or $staged.Count) { throw 'Existing staged changes are not permitted. Review and unstage them first.' }
}

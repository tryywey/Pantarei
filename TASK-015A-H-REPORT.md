# TASK 015A-H — Security-only hotfix

Date: 2026-12-07 (Asia/Bangkok). Status: authorized five-path commit pushed normally and public manifests verified. No Minecraft launches, source synchronization, full pack downloads, history rewriting or force push. TASK015B has not started.

## Published commit and exact scope

Commit: [`871f606a91960311b28c61c9089edcbb94284a9d`](https://github.com/tryywey/Pantarei/commit/871f606a91960311b28c61c9089edcbb94284a9d)

Message: `Security: remove shared KubeJS authentication from distribution`

Parent: `08fa9ba9ac6991b7f82ea395147f3c841dd82a36`. Local branch and remote target: existing `main`.

Exactly these paths were staged, verified and committed:

```text
M .gitignore
M .packwizignore
M index.toml
D kubejs/config/web_server.json
M pack.toml
```

The reviewed ignore protections are included. The distribution payload changes only the sensitive-file deletion, its single index entry and the corresponding pack index checksum. The committed tree was compared with its parent by blob IDs without reading credential-bearing blobs. No other tree entry changed. The credential was not inspected, printed, restored, stashed or backed up.

Remote main was checked against the reviewed parent before staging, before committing and immediately before pushing. It had not moved. The normal fast-forward push succeeded; no force option or history rewrite was used. The exact staged names/status and all four nonsensitive staged blobs were verified before commit. `sync.ps1` was not run.

## Remote validation

GitHub's public branch API and `git ls-remote` both identified main as `871f606a91960311b28c61c9089edcbb94284a9d`. A complete, nontruncated public repository tree at that commit omits `kubejs/config/web_server.json`. Only the public pack/index text manifests were retrieved for content validation; no historical credential-bearing file was requested.

| Verification | Result |
|---|---|
| [Published pack.toml](https://raw.githubusercontent.com/tryywey/Pantarei/871f606a91960311b28c61c9089edcbb94284a9d/pack.toml) and [index.toml](https://raw.githubusercontent.com/tryywey/Pantarei/871f606a91960311b28c61c9089edcbb94284a9d/index.toml) | Byte-identical to the intended committed manifests |
| Index SHA256 | `c189b0d903754428e5a245a8098891a35d32cef434b280fc8e8d755c7038ff00` |
| pack.toml SHA256 | `6b508e098301dc7f64186b8c40250af78d2a61310af2770f98f35518386ab1fc` |
| Pack's index checksum | Matches the downloaded index SHA256 |
| Remaining index entries | Exactly 1,019; all entry fields identical to the reviewed parent |
| Only removed index entry | `kubejs/config/web_server.json` |
| All retained local distribution file hashes | Validate against those unchanged index entries |
| Pack version | 0.5.1, unchanged |
| Minecraft / NeoForge | 1.21.1 / 21.1.265, unchanged |
| Mod inventory, gameplay configs, resource/shader packs | Unchanged committed blob IDs |
| R4 / Creator publication | None; no inventory or configuration tree changes were committed |

Validation downloaded small text manifests and repository-tree metadata, not mods or a full pack. Historical exposure remains; this does not certify remote caches or historical URLs as purged.

## Remaining local implementation and recovery

These reviewed TASK015A tooling files remain intact and uncommitted:

```text
 M README.md
 M build-installer.ps1
 M sync.ps1
 M tests/sync.Tests.ps1
 M windows/Pantarei.Core.ps1
 M windows/Pantarei.ps1
?? sync-candidate.ps1
?? sync-safety.ps1
?? TASK-015A-REPORT.md
```

This report and `TASK-015A-H-PLAYER-NOTICE.vi.md` are additional local, untracked review documents. Task reports are excluded from Packwiz distribution by the published ignore protection. The real Git index is empty after the commit. No release approval for R4 or any other source was created.

Before publication, all nine remaining tooling/documentation files were copied to:

`C:\Game\Pantarei-Backups\task015a-h-tooling-20261207-133302`

The copy contains only 81,669 bytes of tooling/documentation plus a SHA256 inventory, and no credential file or Git object store. All nine source files matched that recovery inventory after the push. The local TASK015A report was then intentionally updated with the new HEAD and a superseding current-status addendum; the original accepted report remains in that recovery copy. The eight code/README files remain byte-identical to their pre-hotfix recovery copies.

The old public `sync.ps1` was not replaced by this narrow hotfix and must not be used. Its safe replacement remains local until separately reviewed for publication. Do not stash/reset the working tree or restore the deleted credential while preparing that follow-up. Preserve the security deletion and sanitized index/hash if recovering local tooling. Current review HEAD is the hotfix SHA; the old SHA in the original report remains explicitly identified as historical evidence, not a current release approval.

## Rotation coordination and requirements

No author or player installation was modified here. Author rotation is still required. The optimization chat “Audit Minecraft modpack setup” was active on TASK016A benchmark analysis. An internal coordination notice was delivered there: retain active benchmark/config integrity, record rotation as pending, and identify a safe post-benchmark checkpoint for owner-authorized rotation followed by explicitly refreshed integrity baselines. The notice did not authorize automatic rotation or a Minecraft launch. No player notice was sent externally.

Author sequence: finish/close the active benchmark and record its existing integrity evidence; obtain the owner's rotation action at a safe checkpoint; run only the local rotation below for the intended installation; record the intentional configuration change separately and refresh subsequent integrity baselines. Do not run the release updater against R4 or a benchmark instance merely to rotate a credential, because it would reconcile the development inventory to the public release. R4 remains a development-only baseline.

Existing players must close Minecraft, complete this hotfix update without launching the game, then rotate locally before playing. An updater can remove the old managed file as its index entry disappears, so rotation must follow the successful update. Never restore that file from an older pack afterward.

## Local rotation procedure

This is the established TASK015A procedure, prepared for owner/player execution only. It was NOT executed in this session. Installed KubeJS implementation evidence and field/loopback/authentication behavior are recorded in `TASK-015A-REPORT.md`.

### Existing-player update without starting Minecraft

The standalone Windows Pantarei updater updates only and does not launch Minecraft. Complete it successfully, then keep Minecraft closed for rotation.

Prism's Play action can run the updater and then automatically start Minecraft, so do not use Play for this step. For an existing bootstrap-based installation, run the existing bootstrap directly from its game directory with an installed Java 21 executable. This invokes the installer only, not Minecraft:

```powershell
$gameDirectory = (Resolve-Path -LiteralPath (Read-Host 'Absolute game directory containing mods and the bootstrap JAR')).Path
$java21 = (Resolve-Path -LiteralPath (Read-Host 'Absolute path to an installed Java 21 java.exe')).Path
$bootstrap = Join-Path $gameDirectory 'packwiz-installer-bootstrap.jar'
if (-not (Test-Path -LiteralPath $bootstrap -PathType Leaf)) {
    throw 'Existing bootstrap missing. Ask the pack maintainer for the update-only procedure; do not use Play yet.'
}
Push-Location -LiteralPath $gameDirectory
try {
    & $java21 -jar $bootstrap -s client 'https://raw.githubusercontent.com/tryywey/Pantarei/main/pack.toml'
    if ($LASTEXITCODE -ne 0) { throw 'Update incomplete. Do not launch Minecraft or proceed as if updated.' }
} finally { Pop-Location }
```

Select the correct installed Java 21 and the affected game directory. The directory is the folder containing `mods`, not the Prism instance parent. Stop on update errors. Author/development instances do not use this update step for rotation.

### Generate and save a fresh installation-local credential

With Minecraft/server fully stopped and, for players, the hotfix update completed, open PowerShell without transcription/logging. Run once per intended installation:

```powershell
$gameDirectory = (Resolve-Path -LiteralPath (Read-Host 'Absolute game directory containing mods and kubejs')).Path
if (-not (Test-Path -LiteralPath (Join-Path $gameDirectory 'mods') -PathType Container)) {
    throw 'This is not the intended game directory.'
}
$configDirectory = Join-Path $gameDirectory 'kubejs\config'
New-Item -ItemType Directory -Path $configDirectory -Force | Out-Null
$random = [Security.Cryptography.RandomNumberGenerator]::Create()
$tokenBytes = New-Object byte[] 33
try { $random.GetBytes($tokenBytes) } finally { $random.Dispose() }
$localConfig = [ordered]@{
    enabled = $true
    port = 61423
    public_address = ''
    auth = [Convert]::ToBase64String($tokenBytes).TrimEnd('=').Replace('+','-').Replace('/','_')
}
[IO.File]::WriteAllText(
    (Join-Path $configDirectory 'web_server.json'),
    ($localConfig | ConvertTo-Json),
    [Text.UTF8Encoding]::new($false)
)
[Array]::Clear($tokenBytes, 0, $tokenBytes.Length)
Remove-Variable localConfig,tokenBytes
Write-Host 'Local credential replaced; web server remains enabled and configured for loopback.'
```

This writes a fresh CSPRNG-generated token directly to the local file without reading or printing the compromised credential. It uses only supported fields, keeps `enabled=true`, uses the standard local port, and sets `public_address` to the empty string for loopback behavior. Do not set it to the literal text `127.0.0.1`: on the installed nonclient code path, any nonempty public address selects a wildcard bind. Do not disable the web server or use empty authentication as remediation.

Keep the file private to the installation's OS account. Replace old authenticated browser/explorer sessions privately; never share tokens, authorization headers, explorer links, the JSON file or screenshots containing them. Launch normally only after the required update and rotation, when the owner is ready. No launch was performed by this task.

## Historical exposure and player notice

The current main tree/index no longer distributes the compromised configuration. The old token can remain in Git history, old commit/raw/source-archive URLs, forks, caches, prior downloads and snapshot assets. Nothing in this task purges those copies or revokes a running instance's in-memory token. Treat the old value as permanently public. Rotation and process restart at an owner-approved time are necessary; removing the file alone does not invalidate it. No historical credential-bearing content was retrieved for verification.

The short Vietnamese draft is in [TASK-015A-H-PLAYER-NOTICE.vi.md](TASK-015A-H-PLAYER-NOTICE.vi.md). It has not been sent externally. Provide the notice together with the update-only and rotation procedure above.

TASK015B remains unstarted. Further safety-tooling publication requires separate review and authorization.

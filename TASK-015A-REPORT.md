# TASK 015A — Distribution Security & Publish Safety

Date: 2026-12-06. Original implementation record, accepted by the technical lead in TASK015A-H.

**Phase B update (2026-12-12):** `sync.ps1` no longer supports `-Publish` or `-Message`, and it never
commits or pushes. The publication sections below are historical. An approved apply leaves reviewed
changes in the working tree; the human stages, commits and pushes manually.

## Current review status — updated 2026-12-07

Current HEAD and remote main: `871f606a91960311b28c61c9089edcbb94284a9d`. The user-authorized TASK015A-H security-only hotfix published exactly `.gitignore`, `.packwizignore`, deletion of `kubejs/config/web_server.json`, `index.toml`, and `pack.toml`. All 1,019 retained index entries and the published inventory are unchanged; version 0.5.1 / Minecraft 1.21.1 / NeoForge 21.1.265 are preserved. Current public tree/index no longer contain the sensitive file; historical Git objects still do. Rotation is pending and no Minecraft instance was modified.

The implementation/tooling changes below remain local and intact; they were NOT included in that commit. Do not use the old published `sync.ps1`. No R4 release approval exists and TASK015B has not started. See [TASK-015A-H-REPORT.md](TASK-015A-H-REPORT.md) for remote verification, recovery copy, current local status and benchmark-safe rotation coordination.

The remaining sections below are the historical TASK015A implementation/test record against `08fa9ba9ac6991b7f82ea395147f3c841dd82a36`. Their statements about unpublished status and the previous HEAD describe that original checkpoint, not the current repository. Their broader proposed publication plan is superseded by the five-path TASK015A-H authorization.

## Scope and current security status

Repository: `C:\Game\Pantarei-Repo`. Historical implementation baseline: `08fa9ba9ac6991b7f82ea395147f3c841dd82a36` (current HEAD is recorded above).

The compromised `kubejs/config/web_server.json` was deleted from the working distribution candidate without displaying, copying or backing up its contents. Its single index entry was removed, and only the corresponding index hash was changed in `pack.toml`. All other 1,019 index entries are identical to HEAD. No mods, resource packs, shaders or gameplay defaults were synchronized from a real instance.

The file is still present in existing Git objects and the current Git index/HEAD until a reviewed deletion is staged and committed later. Public GitHub main is unchanged by this task. Removing the local file is not credential revocation. Author and existing-player rotation remains mandatory.

Neither the original Pantarei instance nor Pantarei-T002 was modified or synchronized. No approval for either instance, a benchmark, R4, an optimization experiment or a Creator overlay was created. No Minecraft launch, full pack download, real installer build, commit, push, external revocation or history rewrite occurred.

## Exact modified files

| File | Change |
|---|---|
| `.gitignore` | Explicit local web-server configuration exclusion; local release approvals ignored. Previously tracked sensitive content is separately deleted. |
| `.packwizignore` | Explicit authentication-config exclusion; new sync helpers, approval manifests and task reports excluded from distribution. |
| `kubejs/config/web_server.json` | Deleted from the local candidate; never copied into fixtures or a backup. |
| `index.toml` | Removed only that sensitive entry. |
| `pack.toml` | Updated only the index checksum. Pack version 0.5.1, Minecraft 1.21.1 and NeoForge 21.1.265 retained. |
| `sync.ps1` | Hash-only dry run, explicit approved source for apply/publish, isolated candidate preparation, validation before apply, scoped publication and checked exits. |
| `sync-safety.ps1` (new) | Shared path, inventory, digest, index, candidate and publication validation; exact staged-blob checks. |
| `sync-candidate.ps1` (new) | Existing synchronization implementation moved into a candidate-only function. Retains hash matching, CurseForge detection, exact Modrinth policy conversion, direct-JAR limits and personal-config preservation. Mirrors exclude `web_server.json`; forced copying in the isolated stage avoids timestamp-only config comparisons. |
| `build-installer.ps1` | Calls the existing Windows verified-download implementation through the shared pinned-bootstrap helper before checking JAR structure. |
| `windows/Pantarei.Core.ps1` | Adds one shared SHA256 pin accessor and bootstrap-download helper, reusing `Save-VerifiedDownload`. |
| `windows/Pantarei.ps1` | Uses that same pin and helper; Java discovery, mutex, updater invocation and exit handling unchanged. |
| `tests/sync.Tests.ps1` | Replaces old direct-mutation fixtures with bounded synthetic security/candidate/publication tests. |
| `README.md` | Documents dry run, explicit approval and scoped publication. |
| `TASK-015A-REPORT.md` (new) | This report, rotation instructions and release-review procedure. |

Original LF formatting and existing Windows-script BOMs are retained. Prism pre-launch integration, bootstrap v0.0.3 and heap defaults 1024–6144 MiB are unchanged. No edition generator, automatic config migration or launcher was added.

## Security and candidate workflow

Sensitive paths are filtered before hashing or copying. Validation also rejects a sensitive candidate file even when ignored/unindexed, sensitive index entries, unsafe paths, duplicate entries, bad content/index hashes, oversized direct JARs and reparse points. Sensitive deletions never receive rollback copies.

`-Source` remains the existing parameter with the original instance as its default. Only a dry run may use that implicit default. Applying or publishing requires an explicit source plus a reviewed approval manifest. Approval binds the absolute source path, baseline commit, exact filename/SHA256 JAR inventory and a SHA256 digest of source content and optional-directory presence. Thus a same-path experiment, altered config, unexpected addition/removal/hash, different instance or active overlay cannot match an older approval silently. This is a human approval record, not a signature or an automatic compatibility certification.

Dry run hashes and reports additions, removals, same-name content replacements, changed managed files, changed preserved defaults, excluded path names and expected download handling. `-Verbose` also reports unchanged metadata handling. It creates no stage and invokes neither Packwiz nor download APIs. Detection-dependent metadata is deliberately described as expected handling; dry run does not invent resolved IDs or URLs.

An approved apply creates an isolated `%TEMP%\pantarei-candidate-<guid>` containing repository distribution files and small metadata, plus new/changed direct JARs as required. It does not copy the 258 metadata-backed installed mods or download a full pack. Existing metadata resolution is reused. The candidate's indexed hashes, protected versions, complete mod representation and approved source-file contents are checked; source and repository snapshots are rechecked before application. A validation failure leaves checkout bytes and its Git index unchanged. Ordinary apply exceptions restore changed nonsensitive files from bounded temporary backups. Temporary folders are removed with checked absolute containment.

Temporary allocation is conservatively estimated against 512 MiB before preparation. The completed candidate must be at most 256 MiB before backup, leaving space for rollback within the 512 MiB total budget. These are application size checks, not an OS disk quota. Keep sources closed and stable; power loss/process termination during application is not an atomic filesystem transaction. Crash recovery and game-running coordination remain separate follow-up work.

Publishing remains an explicit `-Publish` action. It requires `-Source`, `-Approval`, `-Message` and an initially empty index. Exact publication paths/hashes must match the candidate, including existing distribution edits relative to HEAD. Only approved pack paths are staged in bounded argument batches. The staged names and Git blob identities are verified before commit. Arbitrary source code, root artifacts and pre-existing staged files cannot be swept in. A sensitive path is permitted only as a specifically approved deletion with `sha256: null`. Failed Git commands still stop publication. No publication path was exercised against the real repository.

## Approval manifest and usage

Illustrative format only; placeholders and empty approval fields are intentionally unusable:

```json
{
  "schema": 1,
  "approvedBy": "",
  "baseline": "",
  "source": "C:\\path\\to\\approved-instance\\minecraft",
  "baseCommit": "<full reviewed HEAD SHA>",
  "sourceContentSha256": "<digest reported by dry run>",
  "jars": [
    { "file": "example.jar", "sha256": "<exact lowercase SHA256>" }
  ],
  "publication": [
    { "path": "mods/example.pw.toml", "sha256": "<reviewed candidate SHA256>" },
    { "path": "mods/removed.jar", "sha256": null }
  ]
}
```

The JAR list must include every active source JAR, without duplicates. `sourceContentSha256` covers approved nonexcluded source files, including configs/resource packs/shaders and JAR hashes, plus folder-presence semantics. Credential contents are excluded from this digest. `publication` must contain exactly the reviewed changed pack paths; null means deletion. Keep real manifests outside the pack, for example under ignored `release-approvals/`.

Future usage, not actions performed by this task:

```powershell
# Read-only plan; default source remains original Pantarei.
.\sync.ps1 -DryRun
.\sync.ps1 -Source 'C:\path\to\approved-instance\minecraft' -DryRun -Verbose

# After a human has reviewed the source plan and completed the approval:
.\sync.ps1 -Source 'C:\path\to\approved-instance\minecraft' -Approval 'C:\reviews\release.json'

# Review the applied candidate and its emitted path/SHA256 records.
# Add those exact reviewed publication records to the approval.
# Only after separate publication authorization:
.\sync.ps1 -Source 'C:\path\to\approved-instance\minecraft' -Approval 'C:\reviews\release.json' -Publish -Message 'Reviewed release description'
```

To obtain the inventory for a draft without approving it, dot-source `sync-safety.ps1`, call `Get-SourceState` with the intended absolute game directory, and enumerate `Jars` into filename/hash records. Leave `approvedBy` and `baseline` empty until technical review. Do not fill them automatically from an instance name. Any approval supplied to `-DryRun` is validated, but no changes are applied.

The sync publisher deliberately cannot combine pack publication with staged tooling edits. Intentional code/security-hotfix publication needs a separately reviewed explicit Git path list.

## Installed KubeJS implementation evidence

Inspected locally using `javap -p -c` and class constants, without loading Minecraft or reading credential values:

`kubejs-neoforge-2101.7.2-build.381.jar`, SHA256 `07d8cb7ac1f7ef81f17ae00bfd84c92c18ac0398e83e64a27d91717969316bc0`.

- `WebServerProperties.load`: supported fields are `enabled` (default true), `port` (default 61423), `public_address` (default empty string), and `auth`. Missing auth generates 33 bytes using `java.util.Random`, then URL-safe Base64. `BaseProperties` writes missing/defaulted fields to the local JSON file. Merely supplying an empty auth string does not trigger replacement.
- `LocalWebServer.start`: an empty effective `public_address` selects `127.0.0.1`; nonempty selects `0.0.0.0`. The local/client flag forces the effective public address empty. `public_address` is not a bind-IP setting; setting it to the text `127.0.0.1` does not mean loopback binding on the nonclient path. Ports are tried from configured port through port + 9.
- `LocalWebServerRegistry`: protected endpoints use an `Authorization: Bearer <local token>` comparison. The handler rejects missing authorization and mismatches. Public and authenticated endpoint registries both exist; authentication is not universal across every endpoint. Empty auth removes the distinction and must not be used as remediation.
- `LocalWebServer` also constructs an explorer code containing encoded authentication. Treat explorer links/browser storage as credential-bearing; do not paste them into reports or issue logs.

No unsupported `bind`, `host`, `listen_address` or similar key was introduced. The web server has not been disabled. Earlier registry-failure observations are not explained or overridden by this security fix.

Per-installation generation is supported: omitting the distributed file allows KubeJS to create local configuration. Its native generator is not cryptographically secure. The following explicit rotation method instead generates a CSPRNG token locally using only supported schema fields; nothing shared needs to be distributed.

## Exact credential rotation instructions — author and existing players

These instructions require the installation owner's action. They were NOT run on either real instance.

1. Close Minecraft/the affected dedicated server completely. Do not rotate a running process's file and assume its in-memory token changed.
2. For existing players, first complete the separately approved security hotfix update without starting Minecraft. Packwiz may delete the previously managed file when its old index entry disappears. Rotate after that update, before the next launch. Do not use an older pack snapshot afterward: it can restore the compromised file.
3. Open PowerShell without transcription/logging and run the following for exactly one installation. The directory prompt expects the game folder containing `mods` and `kubejs`, not the Prism instance parent. Repeat independently for each installation. This generates a fresh token and writes it directly to disk; it never reads, displays or copies the old credential. It intentionally selects the standard local-only setup and default port.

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

4. Restart normally only when ready; no launch is required by this task. Replace old authenticated web-client/explorer sessions with newly obtained local ones. Do not publish the file, token, authorization header, explorer code, screenshots of them, or token-bearing browser data. Remove obsolete token-bearing bookmarks/session data privately. Keep the file private to the installation's OS account; avoid shared backups or broad ACLs.
5. An administrator intentionally exposing a remote web server needs separate review of network access, reverse proxy and authentication. Do not set a nonempty `public_address` merely to label localhost. The sequence above intentionally keeps loopback and does not disable the server.

Fresh installations can use the same local-generation procedure before their first launch; otherwise KubeJS creates an installation-local token using its native generator. Excluding this path from updates prevents a future shared default from overwriting a locally rotated token. No automatic migration or rotation is included here.

## Historical exposure and minimal security-only hotfix plan

Rotation is required even after the current raw-file endpoint is removed. Old commit/raw URLs, Git history, tags/source archives, forks, caches and already-downloaded copies can retain the old credential. Any historical pack/release assets containing a pack snapshot may also retain it. The small installer builders do not embed this configuration, but their branch-following updates previously fetched it from the pack index. This task neither rewrites history nor alters remote releases/endpoints. Treat the historical value as permanently public.

Proposed plan for separate authorization:

1. Review this diff against `08fa9ba9`; retain the published 0.5.1 inventory and loader versions. Do NOT run sync against original Pantarei, T002, R4 or any development/Creator state to create this hotfix.
2. Verify that the distribution delta is precisely deletion of `kubejs/config/web_server.json`, removal of its one index entry and the corresponding `pack.toml` index checksum. Review the tooling/ignore/test/documentation files above as security hardening, not an inventory update. All other existing index entries must remain identical.
3. Rotate the author's local credential separately using the instructions above, and prepare a player notice describing required local rotation without including the old or new credential. No such notice was sent by this task.
4. After technical review and explicit publication authorization, stage only the exact reviewed files listed above, including the sensitive deletion, with an explicit path list. Review staged names plus safe diffs excluding the sensitive file; do not print its deleted contents. Do not use `git add --all`, a blanket diff, or source synchronization for this hotfix. Commit/push only under that later authorization.
5. Verify the newly published index/hash and absence of the sensitive current file endpoint, then have existing players complete the update and rotate locally before launch. Address old release snapshots/endpoints under separate authorization; history cleanup cannot replace rotation. Old server-snapshot/offline users still need manual rotation.

No release approval manifest for this hotfix or any development baseline has been signed off automatically. The currently prepared distribution payload is security-only.

## Tests, disk usage and limitations

Executed against synthetic folders outside distributable pack paths (sync fixtures in OS temporary storage; existing Windows fixtures under ignored `.build`):

- `tests/sync.Tests.ps1`: 26 assertions passed. Covers exclusions and rejection of a tracked/unindexed sensitive candidate; byte-and-index-preserving dry run with network calls blocked; added/removed mods and same-filename replacement; retained metadata bytes; personal/gameplay preservation; repeat stability; tool failure and invalid candidate integrity despite a successful tool exit, with pending config changes leaving checkout/index unchanged; unexpected additions/removals/changed JAR hashes; wrong-source approval; unrelated staged-file rejection; exact publication hashes; scoped staging and staged-blob verification; and Prism bootstrap checksum mismatch with partial cleanup.
- `tests/windows.Tests.ps1`: existing Java21 detection, Windows quoting, stderr capture, update failure and corrupt-download rejection/cleanup tests passed.
- PowerShell parser checks and sanitized distribution hash validation passed. Diff whitespace checks exclude the deleted sensitive file so no credential-bearing deleted line is displayed.

The synthetic repository borrowed the existing object store read-only via a local alternate and used the existing baseline object. It created no commits and copied no real pack or credential into its worktree. Scoped staging was tested only in that disposable repository. Mismatch downloads were synthetic bytes, not network downloads. Fixtures were cleaned up.

Measured successful candidate: 3,318 bytes before rollback backup. Fixture files immediately before cleanup: 227,080 bytes (about 222 KiB); fixture test ceiling 5 MiB. Candidate and backup application budget: 512 MiB. These measurements are logical file bytes, not allocation-unit measurements or an exact continuously sampled peak. No temporary fixture/candidate remains after successful completion.

No real-source apply, actual publication/commit/push, live CurseForge/Modrinth detection, valid network bootstrap build, Minecraft launch or full installation test was performed. The existing remote metadata conversion path was retained. Runtime item-registry behavior, game/update locking, interrupted player-update recovery, edition filtering, migration and loader rollback remain outside TASK015A.

## Git status and rollback

HEAD remains `08fa9ba9ac6991b7f82ea395147f3c841dd82a36`. The real Git index is unchanged and nothing is staged. Expected status:

```text
 M .gitignore
 M .packwizignore
 M README.md
 M build-installer.ps1
 M index.toml
 D kubejs/config/web_server.json
 M pack.toml
 M sync.ps1
 M tests/sync.Tests.ps1
 M windows/Pantarei.Core.ps1
 M windows/Pantarei.ps1
?? TASK-015A-REPORT.md
?? sync-candidate.ps1
?? sync-safety.ps1
```

A failed candidate validation needs no rollback: application has not started. An ordinary apply exception restores changed nonsensitive files automatically. If a future application is killed midway, do not launch or publish; inspect the bounded temporary backup and restore only reviewed nonsensitive paths, then validate the index and pack hashes again. Such recovery is not automated in this task.

To abandon the local implementation, preserve this report and the sanitized security deletion/index/hash as a coherent unit. Selectively revert only separately reviewed tooling changes while keeping publication disabled; do not execute restored legacy sync. Do not run blanket `git restore .`, `git checkout .`, `git reset --hard`, `git clean`, or restore the credential from HEAD/history. Restoring the old index/pack without its sensitive file would also create an invalid distribution. Never back up or resurrect the compromised credential as part of rollback. A rollback of a future published release needs separate authorization and must retain the credential exclusion.

Await technical review before TASK015B.

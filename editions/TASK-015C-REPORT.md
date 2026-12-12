# TASK015C — Distribution infrastructure

Completed locally, 2026-12-07. No commits, pushes, publication, credential rotation, real-instance changes or Minecraft/server launches. Published HEAD remains `871f606a91960311b28c61c9089edcbb94284a9d`; root pack/index bytes are unchanged. R4 is development-only and Server remains provisional.

## Changes

- **Player/Server only:** `editions/generate.py`, `import-evidence.py`, `policy.json` and the shared lock now select 279/194 JARs. Creator selection is rejected. `manual-flashback-evidence.json` preserves exact prior identities/compatibility evidence; original archived JARs and historical candidates were not deleted. Flashback remains an optional manual installation, with prior replay/EMI/Copycats limitations.
- **Release preparation/staging:** new `editions/release.py` produces versioned bundles, artifact/config changelogs and draft approvals. Applying requires human fields, unchanged HEAD/remote main, an empty Git index, and exact bundle/path/hash agreement. Only Player/Server paths, the stable root alias, changelog and release records may be staged. It verifies staged bytes and never commits or pushes itself. Unrelated dirty targets are rejected. No apply was run on the real repository.
- **Stable endpoint:** a future approved release keeps `/pack.toml` as a Player alias referencing `/editions/player/index.toml`; Server uses `/editions/server/pack.toml`. Existing root content remains intact today. `sync-safety.ps1` validates this alias; root Packwiz ignores edition/release tooling and changelogs.
- **Installers:** existing Prism ZIP import → Play and Windows CMD/shortcut → update → launcher workflows remain. Builders accept a matching `-PackFile`/official `-PackUrl`; Windows additionally supports `-Edition server` with a separate ZIP, data folder and shortcut. Settings and loader expectations are embedded in each ZIP. Prism adds small prelaunch/run scripts (`windows/Pantarei.Update.ps1`, `Pantarei.Run.ps1`) instead of invoking the bootstrap directly.
- **Update guards:** `Pantarei.Core.ps1` resolves main to a full commit, checks the tree/index before updating, verifies index SHA256, checks Java21 and target Minecraft/NeoForge versions, detects running Minecraft processes and uses an exclusive per-installation file lease. Prism's wrapper holds the same lease during the child process and propagates its exit code. An incomplete-update hint blocks wrapper launch and retries the same pinned release. Windows retains its existing mutex and exit handling.
- **Recovery:** Packwiz v0.5.14 performs managed-file deletion, preservation and failed-update retry. Bootstrap v0.0.3 and the tested backend are separately checksum-verified; backend SHA256 is `c9f646908d340d84773948a9a7d98bc1dae250d35e1016dc6e2b8459760b5598`. No custom pack transaction engine or blanket mods-directory cleanup was added. Keep `packwiz.json` after interruption.
- **Rollback:** release tooling generates full-commit URLs. Both local rollback planning and online updater checks reject any commit tree containing `web_server.json` before retrieving that historical file. Sensitive index/metadata destinations are rejected; the compromised configuration is never restored. Rollback stays pinned until explicitly following stable again.
- **Documentation/tests:** README and Windows instructions updated; new release/runtime/installer/Packwiz-recovery fixtures. Existing sync test packaging fixture adapted to include the new helper scripts.

## Tests

| Check | Result |
|---|---|
| Edition fixtures | 23 tests passed; Player/Server selection, dependency/hash safety, deterministic output and unapproved drafts |
| Release fixtures | 5 tests passed; version/changelog/root alias, scoped staging, tampering, remote drift and unsafe rollback |
| Runtime fixtures | 12 checks passed; game/lease refusal, commit resolution, loader mismatch, unsafe tree blocked before content retrieval, pinned retry and wrapper arguments/exit code |
| Installer fixtures | Synthetic Prism ZIP and Windows Player/Server ZIP layout/settings passed, without network or game launches |
| Existing TASK015A sync and Windows suites | 26 sync checks and existing Windows tests passed |
| Actual Packwiz v0.5.14, tiny localhost pack | Managed mod removal propagated; manually installed unmanaged mod, personal config and world marker survived; missing required download failed and retry recovered |
| Final integrity | Root pack/index unchanged; Git index empty; sensitive file absent; code parses and whitespace checks pass; Flashback archive SHA256 identities intact |

The actual Packwiz check downloaded only its 4.38 MB backend, checksum-verified against the pinned official release. Synthetic mods were tiny marker files, not loaded JARs. Peak logical fixture content was about 4.4 MB; temporary fixtures were cleaned up. No full pack or Minecraft runtime was downloaded. Existing 256 MiB candidate / 512 MiB total limits remain. Current metadata-only preflight estimates about 13.2 MB for Player+Server; no new real-pack candidate was necessary.

## Release instructions — future authorization required

1. Review membership/config policy and obtain explicit release approval; R4 acceptance alone is insufficient. Provisionally excluded Server mods still need runtime validation before claiming compatibility.
2. Prepare external candidates and an external release bundle:

```powershell
python .\editions\generate.py --edition all --version 0.5.2 --output C:\reviews\candidate-0.5.2
python .\editions\release.py prepare --candidates C:\reviews\candidate-0.5.2 --output C:\reviews\release-0.5.2
```

3. Review generated `CHANGELOG.md`, release records, exact publication list/hash values and settings. Copy the draft approval, then explicitly complete `approvedBy`, `approvedAt` and `baseline`. Nothing is approved automatically. Apply/stage only after separate authorization:

```powershell
python .\editions\release.py apply --bundle C:\reviews\release-0.5.2 --approval C:\reviews\approved-0.5.2.json
git diff --cached --name-status
```

4. Review the exact staged list against the approval and recheck remote main against `baseCommit` immediately before a separately authorized normal commit/push. Never use `git add --all` or force push. Publish safety-tooling changes separately with their own reviewed explicit path list; they are not swept into an edition release. Keep the old published sync script unused.
5. Build initial installers with the generated matching `-PackFile` and intended official endpoint; default Player filenames/workflows remain. Server build: `build-windows-installer.ps1 -Edition server -PackFile '<server pack.toml>'`. After publication, verify remote manifests/commit before distributing ZIPs.

Commit-pinned rollback planning: `python .\editions\release.py rollback --commit <full-SHA> --edition player`. For updated Windows installs use `Pantarei.cmd -RollbackCommit <full-SHA>`; return with `-FollowStable`. For Prism run `.minecraft/Pantarei.Update.ps1 -RollbackCommit <full-SHA>` with `INST_JAVA` set to its Java21 executable; `-FollowStable` returns to stable. Never launch while updating. Change launcher loader versions to match the target before retrying a mismatch. No Git history reset/rewrite is part of rollback.

## Limits

Prism checks its actual `mmc-pack.json` before touching pack files. External Windows launchers cannot be inspected reliably: their configured versions are owner-declared with `Pantarei.cmd -MinecraftVersion <version> -NeoForgeVersion <version>`; they must be set accurately. Prism's prelaunch wrapper behavior is fixture-tested, not live-launch certified. Non-Windows Prism usage is outside these PowerShell guards.

An external launcher can bypass the shared lease or start after the running-process check; keep it closed until the updater succeeds. Unknown/uninspectable Java processes fail closed. A managed filename is owned by Packwiz: manually replacing it is not an unmanaged addition and can be overwritten/deleted. Distinct unmanaged filenames survive the tested update, but binary compatibility and duplicate mod IDs remain the owner's responsibility.

Packwiz recovery is retry-based, not a whole-pack atomic rollback after power loss. Keep Minecraft closed after failures and retain its manifest. Rolling back mods does not reverse world format/gameplay migrations; retain private world backups and separately review such downgrades. Personal files retain per-file preservation; no automatic config migration was added. Safe commits still contain public historical references elsewhere; credential rotation remains pending and historical exposure is not purged.

All work stops here. No TASK015D or other follow-up started.

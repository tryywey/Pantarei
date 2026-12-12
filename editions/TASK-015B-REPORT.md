# TASK 015B — Pantarei Edition Generator

Date: 2026-12-07, Asia/Bangkok. Status: local generator, frozen policy/lock, fixture tests and external candidates completed. **No release approval or runtime compatibility certification.** TASK015C has not started.

## Preserved boundaries

Published HEAD remains `871f606a91960311b28c61c9089edcbb94284a9d`. Root `pack.toml` and `index.toml` are byte-identical to entry: published pack 0.5.1, Minecraft 1.21.1, NeoForge 21.1.265 and all 1,019 security-hotfix index entries remain unchanged. The compromised configuration remains absent. No real Minecraft instance was modified, synchronized or launched. No dedicated server, full pack download, credential rotation, commit, push or publication occurred.

R4 is the accepted development baseline only. All generated approvals have unset human fields. Existing TASK015A code, tests, installer changes and README changes remain byte-identical to entry. The old public sync implementation must still not be used. Credential rotation remains a separate pending owner action; the optimization chat was informed that this session has not rotated or modified either instance and must not interfere with its comparison.

## Architecture and exact changed files

One shared 281-artifact lock contains 279 accepted R4 artifacts and the two exact Creator additions. One policy selects editions and explicit overrides; there are no three independently maintained packs. Generated packs are disposable derivations of that shared input.

| File | Change |
|---|---|
| `editions/generate.py` | New offline planner/generator, membership and required-provider closure, frozen-source checks, bounded output, deterministic Packwiz manifests, independent Python validation and automatic draft approvals. No install or Git publication operation. |
| `editions/import-evidence.py` | New maintainer-only importer of accepted archived evidence; exact archived hashes and four official Modrinth identities checked. Refuses to overwrite a policy without explicit `--refresh`; never falls back to a live instance. |
| `editions/inventory.lock.json` | New single frozen inventory, nested-provider dependency records, original metadata, download identities, file/config sources and evidence hashes. Approximately 1.2 MB, not a binary pack copy. |
| `editions/policy.json` | New shared membership/config preservation policy, explicit Server exclusions, Creator bridge pin and optional include/exclude overrides. |
| `editions/validate.ps1` | New thin reuse of TASK015A `Assert-Distribution` for an independent validation pass. |
| `tests/editions.Tests.py` | New bounded offline synthetic fixtures. |
| `.packwizignore` | Adds `editions/**` and `generated-editions/**`; preserves all accepted sensitive-path protections. |
| `.gitignore` | Adds Python caches and `generated-editions/` exclusion. |
| `TASK-015B-REPORT.md` | This local report. |

Generator dependencies are Python 3.11+ standard library and existing `pwsh`/TASK015A validation. No pip package, new launcher or edition-specific installer implementation is introduced. No TASK015A safety helper was changed.

## Accepted inputs and identity verification

Read `PROJECT-HANDOFF.md`, Task010 Creator report/selected artifacts and metadata, Task012 side classification, the dependency graph, accepted Task013 R4 inventory/config changes and Task016A R4 confirmation. The 279-entry Task013 inventory equals Task016A's frozen R4 inventory. Their evidence hashes, classification, graph and config records are pinned in the lock.

All 281 exact archived JARs were found and verified by SHA256, SHA1 and SHA512 without copying them. Sources are the superseded archival launcher payload and named immutable Task009/010/011/013 archives. No changing live instance supplied files. Creator identity uses the original archived JARs, not Connector's remapped cache.

The dependency catalog is normalized from the existing graph, including recursively embedded providers. It maps required mod IDs back to their owning top-level artifacts, respects physical dependency sides, and explicitly maps the reviewed Connector runtime to Fabric Loader requirements. Known range-rejected provider versions do not satisfy closure merely because their mod ID exists. Missing providers reject a candidate; no provider is downloaded or upgraded to fix a failure. Optional/incompatible integration records retain raw presence, matching-provider presence and constraints and do not cause automatic installation.

The five accepted Minecraft range exceptions remain visible, not silently rewritten: Alternate Current, Better Modlist (`mod_menu`), BiomeSpy, JEI and More Culling contain ranges excluding 1.21.1 under raw evaluation. The accepted NeoForge baseline is retained; the generator does not newly certify those exceptions. Across normalized dependency records, 1,126 have prior evaluations, 263 are unevaluated and five carry an explicit accepted-baseline range exception. These counts are records across packaged providers, not counts of distinct problematic mods. Full loader/JarJar selection, reflection and world registry behavior are not solved by static closure.

## Policy format and edition selection

`policy.json` references the single lock and its SHA256. Its main fields are:

```json
{
  "schema": 1,
  "inventory_lock": "inventory.lock.json",
  "inventory_lock_sha256": "<reviewed lock digest>",
  "expected_counts": { "player": 279, "creator": 281 },
  "server_exclude": ["<explicit Task012 client-function filenames>"],
  "creator_bridge_providers": ["<exact Connector filename>", "<exact Forgified Fabric API filename>"],
  "reviewed_fabric_bridge": { "<exact Flashback filename>": { "sha256": "<pin>", "project_id": "4das1Fjq", "version_id": "nPzvTtsX" } },
  "include": {},
  "exclude": {},
  "preserve": ["<existing personal-config patterns>"]
}
```

Include/exclude overrides are keyed by edition and exact filename. Unknown names, duplicate content/case aliases, unexpected counts and missing required providers reject the result. A catalog artifact may be marked dependency-only so it is retained through closure instead of being a default edition member. There is deliberately no expected Server count or target-count trimming.

| Edition | Top-level JARs | Membership |
|---|---:|---|
| Player | 279 | Exact accepted R4, no Flashback overlay |
| Creator | 281 | Player plus the two exact Creator additions; existing Connector and Forgified Fabric API remain pinned |
| Server, provisional | 194 | 164 shared/Core + 14 potential server optimization/utility entries + all 16 uncertain entries; 85 Task012 client-function entries explicitly excluded |

The 85 client-function exclusions use the installed description/mixin/entrypoint evidence recorded in Task012 as a provisional packaging decision. This does **not** turn Task012 into a certified server whitelist. Dependency closure passes without adding any excluded client entry back. Common/utility physical sides remain `both`, because utilities may also serve the integrated server in Player/Creator. Creator and excluded-client metadata uses `client` as an additional guard.

Uncertain Server entries retained for review: AsyncParticles, ParticleEffects, Almanac, Armor Hider, Better Contraption Diagram, BiomeSpy, Enhanced Player List, Eunomia, Gaboulibs, InsaneLib, KotlinForForge, libjf, Mezz Config, Pings, SimpleCorpse and Sort It Out. AsyncParticles' Fabric client-environment annotation conflicts with its uncertain mixed-role classification; it was not silently removed or claimed server-safe. Utility and dependency-provider runtime safety still requires separately authorized server work.

## Packwiz representation and configuration policy

[Packwiz metadata](https://packwiz.infra.link/reference/pack-format/mod-toml/) supports `client`, `server` and `both`, and URL-backed metafiles for arbitrary files. This simplifies downloads but does not replace membership, direct-file filtering, dependency closure or configuration rules.

Existing matching CurseForge/Modrinth metadata and update pins are retained; only physical side is normalized. The 26 accepted Player/Creator direct-origin JARs and 19 Server direct-origin JARs are explicitly filtered by edition and represented with standard URL/hash metadata pointing to their already-published files at the immutable hotfix commit. No new or oversized JAR is uploaded to GitHub. Resource/shader files already hosted in that commit likewise use URL/hash metadata, avoiding repeated ZIP copies. The generated metadata names derive from artifact hashes and preserve exact installer filenames.

Configuration comes from one frozen file policy: published safe distributable paths matched against accepted R4 config hashes, the two Task013 approved HandyCam/Connectivity overrides, five exact archived Loconautics configs, accepted R4 options and the archived Creator Flashback personal default. Ten published config paths absent from accepted R4 configuration evidence are omitted from new candidates, not removed from the published root: Create Propulsion, CreateSky client/server, Ecliptic Seasons, Friends & Foes, Living Wind client/common, Serene Seasons fertility/seasons and Serene Seasons Plus. The complete list is in the lock.

Player/Creator retain presentation files and resources. Server omits options, resource/shader packs, Bivrik, CustomSkinLoader, explicit client config patterns and selected presentation config families. Other uncertain config families are retained conservatively; config ownership is not exhaustively certified. Creator's archived Flashback config remains Creator-only. No unsupported KubeJS setting or new shared web-server configuration is generated.

R4 options select `JustExpressions_v1.2.1.zip`, which was not hosted by the old public pack. Its archived 262,755-byte copy matches the immutable primary-copy manifest, SHA256 `33483ae3e6149aaa353c0d472afc7c8fdc3232c0e714666e246b9efb7a43aac5`. That small file is included in Player/Creator so the frozen option selection is not silently broken. All externally selected resource-pack names now have corresponding frozen output content or metadata; built-in/mod-provided pack identifiers are not treated as external files.

The existing personal preservation patterns remain in use, with Creator Flashback defaults additionally preserved. Generated preserved entry counts are Player 195, Creator 196, Server 72. Default/server/common policy exceptions remain managed. This is per-file preservation, not key-level migration: existing players may retain older HandyCam/performance settings. No automatic migration was implemented.

## Exact download metadata findings

The existing exact SHA1 `version_file` lookup mechanism was reused against official Modrinth API metadata. Project/version IDs, filenames, sizes, loader/game versions and all returned SHA1/SHA512 values were matched against accepted archived artifacts. Only small metadata responses were fetched, not JAR binaries. Existing pinned versions were not upgraded.

| Artifact | Project / version ID | Bytes | Accepted SHA256 |
|---|---|---:|---|
| Punchy 3.2b | `8aoMKplv` / `aVZEe0j8` | 4,523,878 | `05c8258943d9cbd9aec4c929b78d00a4d42eb6126fbed761dc2f4bef3affdbbd` |
| Loconautics 0.1.4BETA | `VeDZqxHa` / `UFlwCsft` | 5,282,590 | `f0e9733e1fa5c95c2386ae9feadab75fc1765caf96d126f8db32f0a2c44f8e9e` |
| Flashback 0.39.10 | `4das1Fjq` / `nPzvTtsX` | 210,786,498 | `34e5b1105a7d5496efaec24c7d64d2343b79fd8fa43f5d29cd948aea0dbd2e62` |
| Flashback NeoForge Fixed 1.0.24 | `QaOcZcLU` / `e2zzM5fK` | 390,259 | `137198bad65a5584f9af1ee690aee7be1164673bd309e1452bc9db194a1bb3d6` |

Official endpoint: `https://api.modrinth.com/v2/version_file/<accepted-sha1>?algorithm=sha1`. Exact returned URLs and SHA1/SHA512 values are recorded in `inventory.lock.json` under `download_findings`. Flashback SHA1 is `3705800d44eddbb417d8ca741116883525fbb3b2`; the fixed bridge SHA1 is `a76b053ef329ac2cf85bc4f9dd66fa0fb1d3d97d`.

Flashback is Fabric metadata, not a native NeoForge release. It is allowed only by the explicit identity-bound Connector arrangement, with exact existing Connector `2.0.0-beta.17+1.21.1` and Forgified Fabric API `0.116.15+2.3.6+1.21.1` providers. Unreviewed Fabric metadata, a missing bridge provider, or direct-hosted Flashback rejects generation. Loconautics' installed required Create/Sable/Simulated providers are retained; optional integrations are recorded without adding new mods. Modrinth's API dependency links are preserved for review rather than used to silently replace installed providers.

Task010's demonstrated replay/export workflow still has EMI/Copycats client-task failures, replay cleanup/file-lock errors and Subtle Effects payload omissions. Manifest generation does not resolve or certify those issues.

## Usage and draft approval workflow

From `C:\Game\Pantarei-Repo`:

```powershell
# Offline membership/storage preflight, no output files:
python .\editions\generate.py
python .\editions\generate.py --edition server

# Generate into a NEW external directory, with read-only archived JAR verification:
python .\editions\generate.py --edition all --verify-artifacts --output C:\Game\Pantarei-Edition-Candidates\my-review

# Small offline fixture tests:
python .\tests\editions.Tests.py
```

Omitting `--output` only loads pinned evidence and computes membership/size. Generation is offline; `--verify-artifacts` additionally rehashes archived physical JARs. Normal generation never invokes the evidence importer, resolves a latest version, installs a dependency, runs `sync.ps1`, stages files or publishes. The output must be a new directory outside the repository, live instances and protected evidence. Existing output is not overwritten.

Maintainers may explicitly rebuild evidence with `python .\editions\import-evidence.py --refresh --evidence-root '<accepted immutable archive root>'`; this makes only exact metadata lookups and must be reviewed before using the rewritten policy/overrides. It is not an approval or a live-instance import path.

Delivery output:

`C:\Game\Pantarei-Edition-Candidates\TASK015B-delivery`

Each edition has its own generated `pack.toml`, `index.toml`, metadata and selected configs. `_review/<edition>.inventory.json` and `_review/<edition>.approval-draft.json` are siblings outside those pack roots and cannot be indexed by them.

Drafts automatically contain source identity, inventory/lock/content digests, baseline revision, complete selected JAR filename/SHA256 list, edition membership, added/removed/changed artifacts relative to published 0.5.1, and exact proposed publication paths/hashes. `approvedBy` and human `baseline` are null; `publicationReady` is false. No person must type hundreds of hashes. Player adds Loconautics and Punchy 3.2b and removes the ten old filenames, including old Punchy; no retained same-filename artifact content differs. Creator additionally adds its two overlay filenames. Server's extra removals follow the client membership rule.

These are review records, not executable publication approval. Filling a draft does not make the older sync publisher an edition publisher: TASK015A also rejects the new `editions/<name>/...` namespace and an evidence-file source as a live source. A separately authorized publication adapter/review is still required; no safeguards were loosened here and no R4 publication was approved.

Proposed future stable endpoints, not created or migrated:

- `/editions/player/pack.toml`
- `/editions/creator/pack.toml`
- `/editions/server/pack.toml`

Use reviewed immutable commit/tag URLs for a particular release. Keep existing `/pack.toml` in place until users explicitly opt into a separately approved migration. The root ignore rules exclude the entire editions subtree even if it is published later, so root Packwiz refresh cannot accidentally include generator code or edition output. Existing installer defaults were not changed.

## Validation results and storage

**24 offline fixture tests passed.** They cover common membership, client/Creator exclusion, automatic required-provider retention, missing and range-rejected provider failure, direct-origin filtering with no copied JAR, optional integration reporting, sensitive source/destination/traversal rejection, unchanged personal policy, exact existing metadata/update pins, duplicate identities, deterministic manifests, independent TASK015A validation, tampering, unapproved Fabric/direct-hosted Flashback rejection, frozen-source size/hash changes, over-budget rejection before output, protected output paths, Unicode resource names and drafts that cannot satisfy TASK015A approval.

Each synthetic fixture stays below 2 MiB and is cleaned up. Real candidates passed the generator's independent TOML/hash/destination validation and the unchanged TASK015A PowerShell validator. Rebuilding from the final lock in memory reproduced every delivered pack file, draft and review record byte-for-byte. No full installation, dedicated-server launch or Minecraft runtime test was performed.

| Edition | JARs | Index entries | Candidate bytes | Index SHA256 |
|---|---:|---:|---:|---|
| Player | 279 | 1,007 | 4,075,347 | `eb320c595fc6ff86b2d353f8db1b2c5dcfabd6947cf93e36971a9b836d298dd2` |
| Creator | 281 | 1,010 | 4,079,139 | `4a4ba5347ab5ad6ac7272ba3a1e3883cee398520dc4849eee74e9288f9138964` |
| Server, provisional | 194 | 734 | 3,422,935 | `e267ee279548a5aa47320b4786e8a26a1cf9fea6ca8b50443c9b8b4a3c01f7f3` |

Per-edition pack hashes: Player `ad3c74c2cb0e86bab2040a27d1db3f50434b59f1b2672ed586b4e3964c70f010`, Creator `31c5adb99f1143cd1b4c792892876881353363ec7cd9fcc5909f1f0ce25996ee`, Server `2065b237595e89d6e95a8658f463de3a61d49d38e5c8fdeccd2b71270c50c675`.

The final all-edition preflight estimate is 20,316,696 bytes, including reserves. Delivered candidates plus review records use 12,492,019 bytes (about 11.9 MiB). All four retained generation checkpoints together use 48,297,373 bytes (about 46.1 MiB); earlier three are development checkpoints, **not delivery candidates**. They were retained rather than deleting evidence. New edition code/lock plus Python cache uses about 1.3 MB. Logical bytes are reported, not exact allocation-unit or continuously sampled peak measurements.

No storage limits were increased. Each candidate is far below TASK015A's 256 MiB cap; requested output/review total and all retained checkpoints remain below 512 MiB. Output writes occur in a bounded sibling stage and become visible only after validation. Failed stages are removed only after resolved containment/reparse checks; no prior evidence is deleted. Larger future candidates fail preflight instead of raising limits.

The actual mod JAR payload sizes are 534,410,834 / 745,587,591 / 347,912,399 bytes for Player/Creator/Server. Total declared installer payload, including selected configs/resources, is approximately 612,213,523 / 823,392,928 / 351,178,913 bytes, excluding small metadata/runtime-generated data. Those payloads were **not downloaded or copied**. Only the small existing JustExpressions archive is included directly in each applicable candidate; other large hosted resources and every mod remain URL-backed.

## Remaining review gates

- Server membership is provisional. Its 85 functional exclusions, 16 uncertain roots, nested alternatives and conservative config ownership need dedicated review; no server compatibility claim is made.
- Required provider presence and prior version evaluations are checked, but 263 unevaluated records, five explicit range exceptions and actual loader/registry/world behavior remain unresolved by manifest tests.
- Creator's known replay/runtime errors remain; the bridge policy is exact identity permission, not a clean compatibility certificate.
- Existing preserved configs are not migrated. Config ownership is curated from immutable distributable evidence, not an unrestricted copy of all runtime state.
- Frozen evidence references are machine-local absolute paths. Relocation requires an explicitly reviewed re-import; generated pack contents contain no archive paths.
- Candidate URLs for existing raw artifacts/resources rely on the retained immutable hotfix commit. Availability of every legacy CurseForge download was not re-tested with a full installation.
- Edition-aware publication, human release approval, existing-user endpoint migration, game-running safety, interrupted-update recovery, loader coordination and credential rotation remain separately scoped work. No automatic TASK015C.

Final Git state: HEAD unchanged at the security hotfix, index empty, prior TASK015A changes intact, new edition files/report local and uncommitted. Do not run the old public sync implementation or publish these R4 candidates without new authorization.

# Edition generation

The edition generator is active and reads the published repository directly. There is no frozen
inventory lock, evidence bundle or manual approval manifest in this workflow.

- Source of truth: repository-root `pack.toml`, `index.toml`, `mods/`, configs and resource packs.
- Side policy: `editions/policy.json` (`server_exclude`, `server_skip`, `preserve`, `include`/`exclude`).
- Client-only mods such as `smoothloadingscreen` are removed from the Server edition.
- Direct JARs are converted to Packwiz download metadata; full JARs are never copied into an edition.
- `editions/**` is excluded from the player distribution by `.packwizignore`.

Preflight without writing:

```powershell
python .\editions\generate.py
```

Generate both editions into a new external directory:

```powershell
python .\editions\generate.py --output C:\reviews\editions-0.5.2
```

The output contains `player/`, `server/` and `_review/`. `generate.py` validates the result with
`validate.ps1`, which uses the same distribution guards as `sync.ps1` and additionally rejects
client-only metadata in the Server edition. `release.py` can still prepare a versioned release
bundle, but it never commits or pushes.

# Pantarei

Minecraft 1.21.1, NeoForge. Pack source: the author's PrismLauncher Pantarei instance.

## For players

Import `Pantarei-Installer.zip` using PrismLauncher → Add Instance → Import from ZIP, then press Play.
The ZIP only contains the Prism instance definition, its Pantarei icon and the official packwiz bootstrap JAR.
The first launch downloads Minecraft/NeoForge, the updater and the full pack. Subsequent launches check for updates.
Java must be compatible with Minecraft 1.21.1 (Java 21). The instance allocates up to 6 GiB RAM.

Gameplay configs are managed by the pack. Controls, video/audio settings and the personal config paths listed in
`personal-configs.json` are installed as defaults and preserved after installation. New personal-config files
also receive pack defaults when first added. World saves and server lists are not distributed.
Preservation works per file: do not mix mandatory gameplay values and personal preferences in the same preserved file.
If a mod changes its config filename or format, review the preservation policy during that update.

Players may add their own mods, but compatibility of those extra mods is not guaranteed.
Prefer a separate Prism instance for experiments.

## Prepare an update

Close the author instance before syncing so Minecraft does not write config files during the copy.
In PowerShell, from this repository:

```powershell
.\sync.ps1
```

This copies pack files, compares mod contents by hash, detects new CurseForge mods, refreshes the pack index,
and reapplies the personal-config preservation policy. It does not automatically update mods to newer releases.
It does not commit or push by default. Review the printed Git changes before publication.
Backups, caches and local build tools are excluded from the distributed index.

`download-policy.json` routes mods that disallow CurseForge API downloads to an exact SHA-1 match on Modrinth.
ATMOSPHERICS has no exact Modrinth match in this pack and is kept as a direct JAR in the repository,
alongside the pack's other direct JARs. It is downloaded from the pack host, not embedded in the installer ZIP.

To intentionally remove an optional source folder, empty that folder rather than deleting it;
an absent source folder is kept in the repository to avoid accidental deletion from a mistyped source.

To publish a reviewed update:

```powershell
.\sync.ps1 -Publish -Message "Describe the pack changes"
```

Any failed copy, detection, refresh, commit or push stops the script. `-SkipDetection` keeps new mods as direct JARs
instead of trying to convert them to CurseForge metadata. Source files in the author instance are never modified.
The script stages all repository changes when publishing; review unrelated edits first.

## Build the small initial installer

```powershell
.\build-installer.ps1
```

Output: `dist/Pantarei-Installer.zip` and its SHA-256 checksum. No mods, resource packs, shaders,
accounts, absolute Java paths or world saves are embedded. No Python is needed to use these scripts.
The default source is the public GitHub main branch, so publish the prepared pack before distributing the ZIP.
Rebuild/reimport the installer when changing Minecraft or NeoForge versions: packwiz updates pack files,
while Prism's loader versions come from the instance definition.

Official references:
- [packwiz installer](https://packwiz.infra.link/tutorials/installing/packwiz-installer/)
- [Config preservation](https://packwiz.infra.link/reference/pack-format/index-toml/)

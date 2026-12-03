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

## Legacy and TLauncher on Windows

Distribute `dist/Pantarei-Windows.zip` to Windows 64-bit players who use Legacy Launcher or TLauncher.
They extract it and run `Pantarei.cmd`. It creates `%LOCALAPPDATA%/Pantarei/minecraft`, downloads the
small official packwiz bootstrap on first use, and installs/updates the pack. A Desktop shortcut named
**Pantarei** runs subsequent updates. The extracted ZIP/folder can be removed after the first successful run.

This is an updater only. It does not install Java, install NeoForge or open a launcher.
Players configure Minecraft 1.21.1, NeoForge 21.1.265 and Java 21 once in their own launcher, using
Pantarei's separate game folder. The updater finds existing Java 21 or asks for its `java.exe` once.
Before playing: click **Pantarei**, wait for success, then open the launcher and press Play.
Native Play inside Legacy/TLauncher does not itself run the updater.

Gameplay/personal config preservation is the same as the Prism pack. The Java path, updater backend
and pack manifest are retained for future updates. The update log is overwritten each time and partial
bootstrap downloads are removed on failure. No duplicate full pack or Java runtime is downloaded.

Build the Windows ZIP:

```powershell
.\build-windows-installer.ps1
```

The ZIP contains scripts, instructions and the icon. The updater backend downloads on first run.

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

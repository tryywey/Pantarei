# Pantarei

Minecraft 1.21.1, NeoForge. Pack source: the author's PrismLauncher Pantarei instance.

## For players

Import `Pantarei-Installer.zip` using PrismLauncher → Add Instance → Import from ZIP, then press Play.
The ZIP contains the Prism definition/icon, verified bootstrap and small update/run guard scripts.
The first launch downloads Minecraft/NeoForge, the updater and the full pack. Subsequent launches check for updates.
Java must be compatible with Minecraft 1.21.1 (Java 21). The instance allocates up to 6 GiB RAM.

Gameplay configs are managed by the pack. Controls, video/audio settings and the personal config paths listed in
`personal-configs.json` are installed as defaults and preserved after installation. New personal-config files
also receive pack defaults when first added. World saves and server lists are not distributed.
Preservation works per file: do not mix mandatory gameplay values and personal preferences in the same preserved file.
If a mod changes its config filename or format, review the preservation policy during that update.

Players may add their own mods, but compatibility of those extra mods is not guaranteed.
Prefer a separate Prism instance for experiments.
Only Player and provisional Server are maintained. Flashback and its compatibility patch are optional,
manual, unmanaged additions; their prior compatibility evidence remains archived. A manual JAR survives
updates only while its filename is not managed by Packwiz. Do not replace a managed JAR under the same name.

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

The ZIP contains scripts, settings, instructions and the icon. Bootstrap v0.0.3 and the tested Packwiz
v0.5.14 backend are checksum-verified. Failed updates retain Packwiz state and retry the same pinned
release. Keep Minecraft closed until success; do not delete `packwiz.json` to repair an interrupted update.

Both installers block updates while the target game is detected running. Prism also holds an installation
lock during the game process. External launchers must not start the game while the standalone updater runs.
If a release changes Minecraft/NeoForge, update the launcher components first. Prism checks its actual
`mmc-pack.json`; standalone Windows checks the owner-declared loader versions, updated with
`Pantarei.cmd -MinecraftVersion <version> -NeoForgeVersion <version>`.

The Edition Generator and release tooling are parked under `editions/` and are not part of the active
Player workflow. They are retained for historical reference only; see [`editions/PARKED.md`](editions/PARKED.md).
The active distribution is the repository-root `pack.toml`/`index.toml`.

## Prepare an update

Close the author instance before syncing so Minecraft does not write config files during the copy.
In PowerShell, from this repository:

```powershell
.\sync.ps1 -DryRun
```

The dry run only hashes and reports changes; it makes no network requests or file/index changes.
The default source is still the original Pantarei instance. Applying changes requires an explicit
`-Source` and a reviewed `-Approval` JSON manifest binding the source path, inventory, content digest
and baseline commit. See [TASK-015A-REPORT.md](TASK-015A-REPORT.md) for its format and review workflow.
An approved apply prepares and validates an isolated candidate before changing this checkout:

```powershell
.\sync.ps1 -Source 'C:\path\to\approved-instance\minecraft' -Approval 'C:\path\to\reviewed-release.json'
```

Hash-based mod comparison, CurseForge detection, exact policy-listed Modrinth metadata and
personal-file preservation are retained. Backups, caches, local build tools and KubeJS web-server
authentication configuration are excluded. No shared web-server credential is distributed.

`download-policy.json` routes mods that disallow CurseForge API downloads to an exact SHA-1 match on Modrinth.
ATMOSPHERICS has no exact Modrinth match in this pack and is kept as a direct JAR in the repository,
alongside the pack's other direct JARs. It is downloaded from the pack host, not embedded in the installer ZIP.

To intentionally remove an optional source folder, empty that folder rather than deleting it;
an absent source folder is kept in the repository to avoid accidental deletion from a mistyped source.

After an approved apply, review and publish manually:

```powershell
git diff
git status --short
# stage only the pack paths you reviewed
git add -- mods config kubejs defaultconfigs resourcepacks shaderpacks pack.toml index.toml
git commit -m "Describe the pack changes"
git push
```

`sync.ps1` never commits or pushes. It stops before applying when the Git index already contains
unrelated staged changes. The approval manifest binds the source path, inventory, content digest and
baseline commit; any changed source content invalidates it. A failed validation leaves the repository
files and Git index unchanged. `-SkipDetection` keeps new mods as size-limited direct JARs instead of
detecting CurseForge metadata. Source files in the author instance are never modified. A dry run is
not permission to apply.

## Build the small initial installer

```powershell
.\build-installer.ps1
```

Output: `dist/Pantarei-Installer.zip` and its SHA-256 checksum. No mods, resource packs, shaders,
accounts, absolute Java paths or world saves are embedded. No Python is needed to use these scripts.
The default source is the public GitHub main branch, so commit and push the prepared pack before distributing the ZIP.
Rebuild/reimport the installer when changing Minecraft or NeoForge versions: packwiz updates pack files,
while Prism's loader versions come from the instance definition.

Official references:
- [packwiz installer](https://packwiz.infra.link/tutorials/installing/packwiz-installer/)
- [Config preservation](https://packwiz.infra.link/reference/pack-format/index-toml/)

# Remote Command source tree — companion v1.0.0 RC / WOTC mod

This folder contains **source**, not a ready-to-install copy of the mod or companion. Use the [published Windows release ZIP](https://github.com/MrShadow79/XCOMWOTC-REMOTE-COMMAND/releases/latest) to install the companion and [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3847526488) for the compiled WOTC mod.

## Layout

- [`WindowsCompanion/`](WindowsCompanion/) — exact PowerShell scripts, launch `.cmd` files, official release URL, and third-party MIT licensing notice shipped in the v1.0.0 RC companion ZIP. The companion release includes additional UI images under `Themes/` that are **not** duplicated here.
- [`RemoteCommandWOTC/Src/RemoteCommandWOTC/Classes/`](RemoteCommandWOTC/Src/RemoteCommandWOTC/Classes/) — UnrealScript source for the WOTC UI buttons and their INI-based bridge commands; the supplied ModBuddy project/configuration files are included for reference.

## How the two components communicate

The WOTC main-menu UI writes local command requests (`OPEN_INVITES`, `OPEN_DOWNLOAD_PAGE`) via UnrealScript config to an INI file. The Windows companion or optional startup agent reads requests and performs the corresponding action. The UnrealScript module **does not** launch arbitrary Windows programs or download the companion by itself.

## Developing

Windows companion: inspect/edit the `.ps1` scripts in `WindowsCompanion/` with an editor; the `.cmd` scripts are entry points. PowerShell 5.1 and Windows-specific UI/Steam components are expected. The complete release package additionally provides launcher background PNGs under `Themes/`.

WOTC mod: requires the **XCOM 2: War of the Chosen SDK / ModBuddy**. The `.x2proj` and `.XCOM_sln` are supplied for a starting point; use the compiled Steam Workshop version for normal play. These source snapshots do **not** imply every development environment has been tested.

See [SOURCE_LICENSE_NOTICES.md](../SOURCE_LICENSE_NOTICES.md) for third-party notices and project licensing status.

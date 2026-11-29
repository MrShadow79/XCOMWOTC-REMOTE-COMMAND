# XCOM 2: Remote Command

**Invite Friends. Share Control. Command the Resistance Together.**

Remote Command makes it possible to share a single **XCOM 2: War of the Chosen** campaign with friends using Steam Remote Play–style invitations and shared game input. Friends can watch, help make tactical decisions, move soldiers, and manage the Avenger—all in the **host's running game**.

This is **not** traditional multiplayer: players do not have separate synchronized game clients, cameras, or enforced turns. Coordinate who is controlling the game, and use the host's guest-permission controls as needed.

## Download and Steam Workshop

| What you need | Where to get it | Who needs it |
| --- | --- | --- |
| **WOTC in-game mod** | [Subscribe on Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3847526488) | Host |
| **Remote Command Windows companion** | **[Download the latest GitHub release](https://github.com/MrShadow79/XCOMWOTC-REMOTE-COMMAND/releases/latest)** | Host |
| Steam Remote Play invitation | Sent by the host | Invited guests |

**Download the ZIP listed under GitHub Release → Assets**, currently named `XCOM2_Remote_Command_Companion_v1.0.0_RC.zip`. Do **not** use GitHub's automatically generated “Source code” archives. Only the host needs the companion or Workshop mod; guests join through the invitation link.

The Workshop page is the central home for the mod. Its **Installation & Setup Guide** discussion contains more detailed setup and troubleshooting.

## Source code and licensing

The companion PowerShell source, WOTC UnrealScript source, ModBuddy project files, and third-party licensing notices are published in the **[source directory](src/)** for inspection and maintenance:

- [Windows companion PowerShell and launch scripts](src/WindowsCompanion/)
- [War of the Chosen UnrealScript classes](src/RemoteCommandWOTC/Src/RemoteCommandWOTC/Classes/)
- [WOTC ModBuddy project and configuration](src/RemoteCommandWOTC/)
- [Source layout and development notes](src/README.md)
- **[Copyright, licenses, and third-party attribution](SOURCE_LICENSE_NOTICES.md)**

The upstream **RemotePlayForge helper** has an MIT license; its complete notice is preserved in the source tree. **The original Remote Command project code is source-available but does not yet have an explicitly granted reuse license.** Do not assume the upstream MIT notice licenses the whole project.

The source directory is for review and development. For the *complete runnable companion*, use the [GitHub Release ZIP](https://github.com/MrShadow79/XCOMWOTC-REMOTE-COMMAND/releases/latest); for the compiled WOTC mod, use [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3847526488).

## Features

- Create and share Steam Remote Play invitations; manage guest mouse, keyboard, and supported controller permissions.
- Let permitted guests control **any soldier** or use the Avenger; no mandatory ownership or player-turn cycling.
- Launch War of the Chosen through Steam or your existing **XCOM 2 Alternative Mod Launcher (AML)** setup and mod profiles.
- Use an **in-game invitation button** on the WOTC main menu, with the Windows companion (or its optional startup agent) handling the Steam session.
- Toggle the optional **host cursor illustration** with **Ctrl + Alt + F10**, useful when a guest cannot see the host's normal pointer.
- Choose from six illustrated launcher backgrounds plus Minimal mode.

## Host installation — quick start

1. Subscribe to the [Remote Command WOTC Workshop mod](https://steamcommunity.com/sharedfiles/filedetails/?id=3847526488) and enable `RemoteCommandWOTC` in your WOTC mod launcher.
2. Download the [companion ZIP](https://github.com/MrShadow79/XCOMWOTC-REMOTE-COMMAND/releases/latest) from **Assets** and **extract the entire ZIP** to a permanent folder on Windows 10/11.
3. In the extracted `WindowsCompanion` folder, double-click `START_REMOTE_COMMAND.cmd`. Do not run it inside the ZIP.
4. Set **War of the Chosen executable (for detecting your installation)** to the expansion's `XCom2-WarOfTheChosen\Binaries\Win64\XCom2.exe` file. In Steam, right-click XCOM 2 → Properties → Installed Files → Browse to find your game folder.
5. **AML users:** Choose the AML launch method, browse to your existing `XCOM2_AlternativeModLauncher.exe` (or working shortcut), and use **Verify / Find AML**. If automatic discovery fails, manually browsing to the executable is sufficient.
6. Launch **War of the Chosen** through AML or Steam. On the game's main menu, choose **REMOTE COMMAND – INVITES**, create an invitation, share the link, and grant the guest the desired input permissions.

**Optional automatic opening:** Run `WindowsCompanion\INSTALL_AUTO_LAUNCH.cmd` to install a user-level startup agent. The agent can respond to the game's invitation button when the main companion window is not already open. To disable it, run `DISABLE_AUTO_LAUNCH.cmd`.

**First-time download note:** The in-game **DOWNLOAD REMOTE COMMAND** button can only be handled after the Windows companion or startup agent is installed and running. New hosts should download it from this page or the Workshop description.

## Troubleshooting and important limits

- **Invites do not appear:** Confirm Steam is signed in, WOTC is running, and Remote Command's Steam session helper started successfully.
- **Guest can watch but cannot act:** Check guest keyboard/mouse/controller permissions in the companion.
- **Host cursor is invisible to guests:** Toggle **Ctrl + Alt + F10**. Borderless-windowed game mode may help with capture issues.
- **AML cannot be found automatically:** Browse to the AML executable or its shortcut manually.
- **Changes to Steam:** Remote Command uses **undocumented Steam client interfaces**. Steam updates may require compatibility updates to the Windows companion.
- **Desktop streaming:** Depending on the launch method and Steam session, guests may see the shared desktop rather than only the game. Close private windows and notifications before inviting guests.

On first use, the session helper may request consent to download and compile an upstream MIT-licensed component. The release ZIP includes third-party licensing information. The project is an **unofficial fan tool**, not affiliated with or endorsed by Firaxis Games, 2K, or Valve.

## Releases and integrity

**[Latest published companion release](https://github.com/MrShadow79/XCOMWOTC-REMOTE-COMMAND/releases/latest)** · **[Full v1.0.0 release notes](docs/RELEASE_NOTES_v1.0.0.md)**

For the v1.0.0 companion asset `XCOM2_Remote_Command_Companion_v1.0.0_RC.zip`, GitHub reports this SHA-256:

```text
62d69cacbc2567a5bc1505f44e8be70f062084131fe2eb7291ea88cb686f3dae
```

Windows users can check their downloaded ZIP with PowerShell:

```powershell
Get-FileHash .\XCOM2_Remote_Command_Companion_v1.0.0_RC.zip -Algorithm SHA256
```

For installation questions, check the [Steam Workshop page and its discussions](https://steamcommunity.com/sharedfiles/filedetails/?id=3847526488).

# XCOM 2: Remote Command — War of the Chosen

Remote Command allows the host to invite friends to watch and control the **same XCOM 2: War of the Chosen campaign**, using Steam Remote Play-style shared input. No forced soldier assignments or player-turn restrictions.

## Download the Windows companion

**[Latest Windows companion release](https://github.com/MrShadow79/XCOMWOTC-REMOTE-COMMAND/releases/latest)**

Under **Assets**, download the `XCOM2_Remote_Command_Companion_*.zip` file; do **not** use GitHub's automatically generated “Source code” ZIP. Only the host needs the Windows companion. Invited friends join through Steam Remote Play.

## Host setup

1. Subscribe to and enable the `RemoteCommandWOTC` mod in your War of the Chosen mod launcher.
2. Download the Windows companion ZIP from the release link above and extract all files to a permanent folder.
3. Run `WindowsCompanion/START_REMOTE_COMMAND.cmd`.
4. In Remote Command, select the game executable `XCom2-WarOfTheChosen\Binaries\Win64\XCom2.exe`. Alternative Mod Launcher (AML) users can select their existing AML EXE or shortcut.
5. Launch War of the Chosen. Use **REMOTE COMMAND – INVITES** on the main menu and grant your friends guest input permissions in the companion.
6. Optional: run `WindowsCompanion/INSTALL_AUTO_LAUNCH.cmd` to install a user-level agent which responds to in-game button requests when Remote Command isn't already open.

The main-menu **DOWNLOAD REMOTE COMMAND** button requires the companion or agent already running. For first-time installation, download from this README or the Steam Workshop description.

## Features and limits

- Direct invite links, shared game controls, AML support, six illustrated backgrounds and a Minimal mode.
- **Ctrl + Alt + F10** toggles the optional host cursor illustration.
- This is not independent multiplayer; all guests control the host's running game.
- The Steam integration uses undocumented client interfaces and may need updates if Steam changes them.
- Unofficial fan project, not affiliated with Firaxis, 2K, or Valve. Applicable third-party MIT license notices are bundled with the companion.

See the [latest release page](https://github.com/MrShadow79/XCOMWOTC-REMOTE-COMMAND/releases/latest) for downloads and version history.

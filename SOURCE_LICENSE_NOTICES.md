# Source code and licensing notices

This repository publishes the source files corresponding to the **Remote Command v1.0.0 release candidate companion** and the War of the Chosen main-menu mod for reference and review.

## Remote Command project code

The original Remote Command PowerShell scripts, launcher scripts, mod-specific UnrealScript classes, and associated project files are **source-available** here. **No open-source license for those original project files has been specified by the project owner.** Public availability does not by itself grant rights to copy, modify, redistribute, or sublicense those files. Contact the repository owner if you require additional permissions. This notice does not change any rights you may already have under applicable law.

Do not interpret the third-party MIT notice below as automatically covering the entire Remote Command project.

## Upstream Steam helper — RemotePlayForge

Remote Command can download an upstream **RemotePlayForge** session helper from a pinned revision **on the host's first use**, after the host confirms the setup prompt. The helper is not included as a standalone source file in this repository's source tree.

- Upstream: https://github.com/okabeeer/RemotePlayForge
- Upstream author: **okabeeer** (copyright 2026)
- License: **MIT**; full notice and source provenance are preserved in [src/WindowsCompanion/THIRD_PARTY_LICENSES.txt](src/WindowsCompanion/THIRD_PARTY_LICENSES.txt)
- Pinned upstream commit: `ced1e4c53df8bbe6e3dcc393f3fc4b73ae981163`
- Requested source: `helper/RPForgeSession.cs`

The MIT license grants the permissions specified in that license **for the upstream helper**, not for original Remote Command code or game assets.

## Firaxis SDK sample and game trademarks

The file `X2DownloadableContentInfo_RemoteCommandWOTC.uc` derives from the WOTC SDK template and preserves its **Copyright (c) 2016 Firaxis Games, Inc. All rights reserved** header. The file is included as part of the mod source for interoperability with the game SDK; no game or SDK rights are being claimed by this project.

XCOM, War of the Chosen, ADVENT, and related game names and symbols are the property of their respective owners. The Remote Command project is **unofficial** and is not affiliated with or endorsed by Firaxis, 2K, or Valve.

## Bundled images and binaries

The GitHub companion [release asset](https://github.com/MrShadow79/XCOMWOTC-REMOTE-COMMAND/releases/latest) includes original launcher illustrations and supporting files. The source tree here includes the legacy WOTC ModBuddy preview JPG only to support inspection of the supplied project; it is not the final Workshop listing artwork. It does not include compiled game scripts, downloaded helper binaries, or the themed background images. No rights to copyrighted game assets are granted.

## Security and distribution

These PowerShell files use Steam-related interfaces, and the first-run helper setup may download and compile a helper from the pinned upstream revision. Inspect files before running them, use the official release ZIP for the complete runnable Windows companion, and do not run scripts from unknown mirrors. Steam updates may break compatibility. Depending on the launch method, desktop capture may expose other windows; close private documents and notifications before inviting guests.

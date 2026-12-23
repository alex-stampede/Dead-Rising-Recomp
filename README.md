# Dead Rising Recompiled

Dead Rising for Xbox 360, recompiled for Apple Silicon. Bring your own compatible game files, play in fullscreen, and check for new builds from the macOS launcher.

[Download for Mac](https://github.com/alex-stampede/Dead-Rising-Recomp/releases/latest/download/Dead-Rising-Recompiled-macOS-arm64.zip) · [Release notes](https://github.com/alex-stampede/Dead-Rising-Recomp/releases/latest) · [Report an issue](https://github.com/alex-stampede/Dead-Rising-Recomp/issues)

## Getting started

1. Download the ZIP, extract it, and move **Dead Rising Recompiled.app** to **Applications**.
2. Open the app. In **Game Files**, choose **Import ISO…** or **Choose Folder…** and select the extracted folder containing `default.xex`. Wait for the launcher to confirm installation.
3. Click **Play**. The verified files are stored in `~/Library/Application Support/Dead Rising Recompiled/Game`. You can remove or move the source ISO or extracted folder after installation. A fresh installation opens in fullscreen. The launcher closes and the game keeps a single icon in the Dock.
4. From the game's main menu, open **Options** and click **PC Settings** in the top right. **F5** also opens the panel.

| Requirement | Details |
| --- | --- |
| Mac | Apple Silicon (ARM64) |
| macOS | 27.2 or later |
| Game | Your own compatible Xbox 360 copy of Dead Rising |
| Storage | Space for the extracted game, shader caches, and updates |

The supported game executable has SHA-256 `a1a8fb2d5adefb320497b369c0eb11745c5e3613f11eb3f4e7127cd3dd770141`. The package contains the compiled host and launcher. Supply your own ISO or extracted disc files. Import and verification run locally. This experimental build is ad-hoc signed and has no Apple notarization.

## PC settings

Set output resolution, internal render scale, FXAA, fullscreen, VSync, and game language. The default uses 1× internal scaling and the polygon-line fix. **Save and restart** applies the settings and preserves them for future sessions.

The language selector offers English, Japanese, German, French, Spanish, and Italian. The game and PC settings use the selected language after restarting. English and Spanish were verified from the title screen through Options.

## Updates and saved data

The launcher checks GitHub Releases on startup. You can also use **Updates → Check for Updates**. When a new build is available, the launcher shows its release notes and lets you install it. It verifies the signed manifest and archive before replacing the app and keeps a backup of the previous installation.

Game files live in `Game` and saves live in `UserData` under `~/Library/Application Support/Dead Rising Recompiled`. Updates preserve both. On the first launch after updating from an older build, **Play** copies your previously selected game files into the managed installation.

## Source and credits

This repository contains the launcher, PC settings integration, updater, and packaging scripts. The game host uses ReXGlue, Xenia-derived runtime components, and Vulkan through MoltenVK. The launcher and updater were adapted from [GRFS Recomp](https://github.com/alex-stampede/GRFS-Recomp).

Dead Rising and Servbot are Capcom properties. This is an unofficial project. See [LICENSE](LICENSE) and [third-party licenses](ThirdPartyLicenses/).

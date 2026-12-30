# KeyTick

<p align="center"><img src="docs/banner.png" alt="KeyTick: your 2FA codes, one click away. A free, open-source menu bar app for Mac."></p>

A lightweight 2FA / TOTP authenticator that lives in the macOS menu bar. Native SwiftUI, no third-party libraries, no account, no cloud.

[Türkçe](README.tr.md) · [Security](SECURITY.md) · [License: GPL-3.0](LICENSE)

## Features

- **Fast access:** open it with a global shortcut (⌃⌥K by default), type to search, press Return to copy.
- **Easy import:** scan QR codes with your Mac's camera, straight from the screen, from images and PDFs, or from the clipboard. Multi-part Google Authenticator exports are followed automatically. KeyTick backups and Ente Auth files work too.
- **Easy export:** Google Authenticator compatible QR codes, single QR codes for any app, encrypted backup or plain text.
- **Organized:** custom titles, colored groups, pinning, drag and drop, and sorting.
- **Private:** secret keys are stored in the macOS Keychain. Optional Touch ID lock. Copied codes are cleared from the clipboard.
- **English and Turkish**, following your system language.

## Screenshots

<p align="center"><img src="docs/panel.jpg" height="430" alt="KeyTick menu"> <img src="docs/accounts.jpg" height="430" alt="KeyTick accounts window with sample data"></p>

## Requirements

- Apple silicon Mac (Intel is not supported)
- macOS 14 Sonoma or later. The Liquid Glass look needs macOS 26.

## Install

Download the DMG from [Releases](https://github.com/mahmutaunal/KeyTick/releases), or use Homebrew:

```bash
brew tap mahmutaunal/keytick https://github.com/mahmutaunal/KeyTick
brew install --cask keytick
```

## Moving from Google Authenticator

1. On the phone: **Menu → Transfer accounts → Export accounts**.
2. In KeyTick: **Settings → Import → Open Camera**.
3. Show the QR code to the camera. Tap **Next** on the phone if there are more.

## Where is my data?

| Data | Location |
| --- | --- |
| Secret keys | macOS Keychain, entry `com.alpwarestudio.KeyTick.vault` |
| Names, groups, order | `~/Library/Application Support/com.alpwarestudio.KeyTick/` |

Uninstalling the app does not delete them. Keep an encrypted backup: without one, losing this Mac means losing the keys.

KeyTick goes online only to ask GitHub for the latest version number, and only when you press *Check Now* or turn on daily checks.

## Building

Needs Xcode 26 or later.

```bash
swift test                          # unit tests
./scripts/build-app.sh              # build/KeyTick.app, signed locally
swift run KeyTick --demo            # sample data, never touches your real accounts
./scripts/check-localization.sh     # every text must have a translation
```

`KeyTickCore` holds the logic (TOTP, parsing, storage) and `KeyTick` the interface. Texts are written in English in the code; translations live in `Resources/<language>.lproj`.

For a release, `scripts/build-dmg.sh` builds a DMG signed with your own Developer ID, and `scripts/update-cask.sh` updates the Homebrew file.

## License

Copyright © 2026 AlpWare Studio. KeyTick is free software under the [GNU General Public License v3.0](LICENSE).

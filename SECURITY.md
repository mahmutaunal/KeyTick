# Security

## Reporting a problem

Please email **contact@alpwarestudio.com** instead of opening a public issue. Include the KeyTick version, your macOS version and the steps to reproduce. Never send real secret keys, QR codes or backup files.

Only the latest release receives fixes.

## What KeyTick protects

- **Secret keys** are stored in one macOS Keychain entry (`com.alpwarestudio.KeyTick.vault`). They are not synced to iCloud.
- **Account names, groups and settings** are stored unencrypted in `~/Library/Application Support/com.alpwarestudio.KeyTick/` with owner-only permissions. They contain no secret keys.
- **Encrypted backups** (`.keytick`) use AES-256-GCM with a key derived from your password by PBKDF2. A forgotten password cannot be recovered.
- **Exports and copying a secret key** require Touch ID or your Mac password. One success is valid for two minutes, or until the Mac locks.
- **Copied codes and keys** stay on this Mac (they are kept out of Universal Clipboard), are marked confidential for clipboard managers, and are cleared after 30 seconds or when KeyTick quits. For codes you can turn the clearing off.
- **Camera and screen images** are processed in memory and never saved.
- **Network:** the only request asks GitHub for the latest version number. It runs when you press *Check Now*, or once a day if you turn that on. It is off by default.

## What it does not protect against

- **The app lock is a screen, not extra encryption.** It stops someone using your unlocked Mac from reading codes in KeyTick, and its setting is stored in the Keychain next to the secret keys. It does not stop malware running as your user, or someone who knows your Mac password.
- **Copied codes** are visible to other apps on this Mac while they are on the clipboard.
- **Plain-text exports** can be used by anyone who opens the file. Delete them after use.
- Keeping passwords and 2FA codes on the same Mac means both are exposed if that Mac is compromised.

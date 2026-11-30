# ClipStack

Windows-style clipboard history for the Mac. Press **⇧⌘V** and a small list opens
above your text cursor.

| Key           | Action                          |
| ------------- | ------------------------------- |
| ⇧⌘V           | Open or close the history       |
| ↑ / ↓         | Move through entries            |
| ⌘↑ / ⌘↓       | Jump to the top or bottom       |
| Return        | Paste the selected entry        |
| ⇧Return       | Paste it without formatting     |
| ⌘1 … ⌘9       | Paste that entry directly       |
| Delete        | Remove the selected entry       |
| Esc           | Close                           |

It keeps the last 25 copies (text, formatted text, images, and files).

## Install

1. Open `ClipStack.dmg` and drag ClipStack into Applications.
2. Open it. A clipboard icon appears in the menu bar.
3. Allow it in **System Settings → Privacy & Security → Accessibility**. This lets it
   find your text cursor and paste for you.
4. If macOS asks about pasting from other apps, choose to always allow it
   (**Privacy & Security → Paste from Other Apps**).

To have it start automatically, choose **Start at Login** from the menu bar icon.

## Privacy

- History is held in memory only. Quitting or restarting clears it.
- Nothing is sent over the network.
- Copies that password managers mark as private are not recorded.

## Build

Requires macOS 14 or later and Xcode 26 or later.

```bash
swift test
```

```bash
./scripts/build-app.sh
```

The app and disk image are written to `dist/`.

## Releasing to other people

macOS blocks downloaded apps that Apple hasn't notarized. To ship a release you need
an [Apple Developer Program](https://developer.apple.com/programs/) membership.

1. Create a **Developer ID Application** certificate (Xcode → Settings → Accounts →
   Manage Certificates).
2. Change the bundle identifier in `Resources/Info.plist` to one based on a domain
   you control. Do this before the first release.
3. Save your notarization credentials once. The command prompts for them:

   ```bash
   xcrun notarytool store-credentials clipstack
   ```

4. Build, substituting your certificate's name:

   ```bash
   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=clipstack ./scripts/build-app.sh
   ```

5. Upload `dist/ClipStack.dmg` somewhere people can download it, such as a GitHub
   release or your own website.

The Mac App Store is not an option for this app: sandboxed apps can't send the paste
keystroke to other apps.

## Known limitations

- ⇧⌘V is "Paste and Match Style" in some apps. While ClipStack is running it takes
  over that shortcut; use ⇧⌘V then ⇧Return for the same result.
- Some apps don't report where the text cursor is. The list then opens by the text
  field or the mouse pointer.
- Shortcut keys follow the QWERTY positions, so layouts such as Dvorak need changes
  in `HotKey` and `Paster`.
- Unsigned (local) builds get a new signature each time. After rebuilding, remove
  ClipStack from the Accessibility list and add it again.

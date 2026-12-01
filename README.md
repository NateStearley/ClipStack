# ClipStack

Windows-style clipboard history for the Mac. Press **⇧⌘V** and a small list opens
below your text cursor,
or above it when there isn't room.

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

On macOS 26 and later the list uses Liquid Glass. macOS 14 and 15 show their standard
frosted popover material instead.

## Install

1. Open `ClipStack.dmg` and drag ClipStack into Applications.
2. Open it. A clipboard icon appears in the menu bar.
3. Allow it in **System Settings → Privacy & Security → Accessibility**. This lets it
   find your text cursor and paste for you.
4. If macOS asks about pasting from other apps, choose to always allow it
   (**Privacy & Security → Paste from Other Apps**).

To have it start automatically, choose **Start at Login** from the menu bar icon.

## Apps that need a setting

These come from the notes of [Cotypist](https://cotypist.app/compatibility), another
app that looks for the text cursor. They have not been tested with ClipStack.

- **Google Docs:** in **Tools → Accessibility**, turn on screen reader support and
  braille support.
- **Arc and Dia:** turn on **Text Metrics** at `chrome://accessibility`.
- **Google Slides** does not share the cursor position.

## Privacy

- History is held in memory only. Quitting or restarting clears it.
- The position of your latest click is also held in memory, to help place the list.
- Clipboard content is never uploaded. The one use of the network is website icons:
  when you copy a link, ClipStack asks that site for its front page and icon, so the
  site sees a visit from your internet address. The link's path and query are not
  sent, and addresses on your local network are skipped. To stop all requests, turn off
  **Show Website Icons** in the menu bar.
- Copies that password managers mark as private are not recorded.

## Build

Requires macOS 14 or later and Xcode 26 or later.

```bash
swift test
```

```bash
./scripts/build-app.sh
```

The app and disk image are written to `dist/`. Use the script to try the app: it records
the current SDK version in the binary, which macOS requires before it will draw Liquid
Glass. A plain `swift build` or `swift run` does not.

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
- Not every app reports where the text cursor is. ClipStack uses the first of these
  that works, and never the current mouse position:

  1. The cursor, as reported by the app (several methods).
  2. An estimate from the position of the surrounding text.
  3. A short text field.
  4. Where you last clicked inside the text area or window.
  5. The middle of the text area or window.

  When only 4 or 5 is available, it asks again for up to half a second before opening,
  because some apps are slow to answer. Estimating may read the length of text on
  screen; the text itself is not kept or logged.

  To see which one was used in each app:

  ```bash
  /usr/bin/log show --last 10m --predicate 'subsystem == "ClipStack"'
  ```
- Shortcut keys follow the QWERTY positions, so layouts such as Dvorak need changes
  in `HotKey` and `Paster`.
- Unsigned (local) builds get a new signature each time, and macOS then ignores the
  Accessibility permission you gave the earlier build, even though the switch still
  looks on. After rebuilding, clear the old entry and allow the app again:

  ```bash
  tccutil reset Accessibility app.clipstack.ClipStack
  ```

  To avoid this, create a free **Apple Development** certificate (Xcode → Settings →
  Accounts → add your Apple ID → Manage Certificates → **+**). The build script finds
  and uses it, and the permission then survives rebuilds.

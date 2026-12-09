# Sill – Clipboard Manager

Windows did something right for a change. Miss the windows style clipboard history when using your Mac? No longer!

<img width="364" height="280" alt="Screenshot 2026-12-02 at 8 09 28 PM" src="https://github.com/user-attachments/assets/26a87ac5-cbe5-4db6-9bee-80bb278a135f" />


Windows-style clipboard history for the Mac. Press **⇧⌘V** to open clipboard history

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

**Program is currently being approved for download on Mac**

1. Open `Sill.dmg` and drag Sill into Applications.
2. Open it. A clipboard icon appears in the menu bar.
3. Allow it in **System Settings → Privacy & Security → Accessibility**. This lets it
   find your text cursor and paste for you.
4. If macOS asks about pasting from other apps, choose to always allow it
   (**Privacy & Security → Paste from Other Apps**).

To have it start automatically, choose **Start at Login** from the menu bar icon.

## Using with Google Docs

- **Google Docs:** in **Tools → Accessibility**, turn on screen reader support and
  braille support

## Privacy

- History is held in memory only. Quitting or restarting clears it.
- The position of your latest click is also held in memory, to help place the list.
- Clipboard content is never uploaded. The one use of the network is website icons:
  when you copy a link, Sill asks that site for its icon, so the
  site sees a visit from your internet address. The link's path and query are not
  sent, and addresses on your local network are skipped. To stop all requests, turn off
  **Show Website Icons** in the menu bar.
- Copies that password managers mark as private are not recorded.

The full [privacy policy](PRIVACY.md) has the details.

import AppKit
import ClipStackKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// Menu bar app: no Dock icon, and opening the picker never steals focus.
app.setActivationPolicy(.accessory)
app.run()

<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="SaveCopy App Icon" />
</p>

<h1 align="center">SaveCopy</h1>

<p align="center">
  A lightweight, native macOS clipboard manager with a Liquid Glass floating popup.
</p>

## Features

- **Persistent Clipboard History** — Saves everything you copy to `~/Library/Application Support/SaveCopy/history.json`, so your history survives restarts and shutdowns.
- **Instant Global Shortcut (`⌥V`)** — Opens a floating glass panel right next to your text cursor (or mouse pointer). Customizable from the menu bar (`⌥V`, `⌥⌘V`, `⇧⌘V`, `⌃⇧V`, `⌥Space`).
- **One-Click Auto-Paste** — Click any item (or use arrow keys + `Enter`) to paste it directly where you were typing.
- **Pin Important Items** — Pin snippets to keep them at the top and protect them from `Clear Unpinned`.
- **Liquid Glass Design** — Native macOS glass background with smooth spring animations and live search.
- **Privacy-Friendly** — Automatically ignores concealed/transient clipboard items (such as password managers) and stores everything 100% locally.
- **Menu Bar App** — Runs quietly in the menu bar with optional **Launch at Login**.

## Installation

1. Download **`SaveCopy-v1.0.0-macOS.dmg`** from the [Releases](https://github.com/arshiasir/SaveCopy/releases/latest) page.
2. Open the `.dmg` and drag **SaveCopy** into **Applications**.
3. Launch **SaveCopy** from Applications (you'll see a clipboard icon in your menu bar).
   > **Note:** Because this open-source build is not notarized by Apple, on first launch you may need to right-click `SaveCopy.app` → **Open**, or allow it in **System Settings → Privacy & Security**.
4. For **auto-paste** and **cursor-position detection**, click the menu bar icon → **Enable Auto-Paste (Accessibility)...** and turn on **SaveCopy** in **System Settings → Privacy & Security → Accessibility**.

## Build from Source

Requires macOS 26+ and Xcode.

```bash
git clone https://github.com/arshiasir/SaveCopy.git
cd SaveCopy
xcodebuild -project SaveCopy.xcodeproj -scheme SaveCopy -configuration Release -destination 'platform=macOS' CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO build
```

Or simply open `SaveCopy.xcodeproj` in Xcode and press `⌘R`.

## License

[MIT](LICENSE)

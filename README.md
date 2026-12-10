<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="SaveCopy App Icon" />
</p>

<h1 align="center">SaveCopy</h1>

<p align="center">
  A lightweight, native macOS clipboard manager with a Liquid Glass floating popup.
</p>

## Features

- **Persistent Text & Image History** — Saves copied text, copied images, and macOS screenshots (`⇧⌘3` / `⇧⌘4`) locally in `~/Library/Application Support/SaveCopy/`, surviving restarts and shutdowns.
- **Instant Global Shortcut (`⌥V`) & Quick Paste (`⌘1–⌘9`)** — Opens a floating Liquid Glass panel right next to your text cursor. Click any item, press `Enter`, or hit `⌘1`–`⌘9` to paste immediately.
- **Pin & Filter (`All` / `Pinned` / `Images`)** — Pin snippets or screenshots to the top and switch filters with morphing Liquid Glass pills.
- **Native Apple Liquid Glass** — Built with macOS 26 `GlassEffectContainer`, `.glassEffect`, and smooth spring animations.
- **Privacy-Friendly** — Automatically ignores concealed/transient clipboard items (such as password managers) and stores everything 100% locally.
- **Menu Bar App** — Runs quietly in the menu bar with optional **Launch at Login**.

## Installation

1. Download **`SaveCopy-v1.1.0-macOS.dmg`** from the [Releases](https://github.com/arshiasir/SaveCopy/releases/latest) page.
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

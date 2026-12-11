<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="SaveCopy App Icon" />
</p>

<h1 align="center">SaveCopy</h1>

<p align="center">
  <strong>A lightweight, native macOS clipboard manager with an Apple Liquid Glass floating popup.</strong>
</p>

<p align="center">
  <a href="https://github.com/arshiasir/SaveCopy/releases/latest">
    <img src="https://img.shields.io/github/v/release/arshiasir/SaveCopy?style=flat-square&color=007AFF&label=Download" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-26%2B-black?style=flat-square&logo=apple" alt="macOS 26+" />
  <img src="https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138?style=flat-square&logo=swift&logoColor=white" alt="SwiftUI + AppKit" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-green?style=flat-square" alt="MIT License" />
  </a>
</p>

<p align="center">
  <img src="docs/preview.jpg" width="820" alt="SaveCopy Liquid Glass Popup Preview" />
</p>

---

## Why SaveCopy?

SaveCopy stays quietly in your menu bar and remembers everything you copy — **text, copied images, and macOS screenshots** — even after you shut down or restart your Mac. Press **`⌥V`** anywhere you're typing to open a native **Liquid Glass** popup right beside your cursor, and click (or hit `⌘1`–`⌘9`) to paste instantly.

## Features

| Feature | Description |
| :--- | :--- |
| **Persistent History** | Saves up to 200 recent items (plus unlimited pinned items) locally on disk — survives restarts and shutdowns. |
| **Text, Images & Screenshots** | Captures copied text, copied images, and macOS screenshots (`⇧⌘3` / `⇧⌘4`) with crisp thumbnails and pixel dimensions. |
| **Apple Liquid Glass UI** | Built natively with macOS 26 `GlassEffectContainer`, interactive `.glassEffect`, morphing filter pills, and spring animations. |
| **Cursor-Aware Popup** | Opens right next to your active text caret (falling back to your mouse pointer) without cluttering the Dock. |
| **One-Click & `⌘1–⌘9` Paste** | Click any item, navigate with arrow keys + `Enter`, or press `⌘1`–`⌘9` to paste directly into your active app. |
| **Pin & Instant Filters** | Pin important snippets or screenshots to the top and switch between **All**, **Pinned**, and **Images** in one click. |
| **100% Local & Private** | No cloud, no telemetry, no network requests. Automatically ignores concealed/transient items from password managers. |

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| **`⌥V`** | Toggle SaveCopy popup *(customizable from menu bar: `⌥V`, `⌥⌘V`, `⇧⌘V`, `⌃⇧V`, `⌥Space`)* |
| **`↑` / `↓`** | Move selection up or down |
| **`Enter`** | Paste selected item into the active app |
| **`⌘1` – `⌘9`** | Instantly paste items 1 through 9 |
| **`Esc`** | Close popup |

## Installation

1. Download **`SaveCopy-v1.1.0-macOS.dmg`** from the [Latest Release](https://github.com/arshiasir/SaveCopy/releases/latest).
2. Open the `.dmg` and drag **SaveCopy** into **Applications**.
3. Launch **SaveCopy** from Applications — a clipboard icon will appear in your menu bar.
   > **First Launch Note:** Because this open-source build is not notarized by Apple, right-click `SaveCopy.app` → **Open** on first run (or allow it in **System Settings → Privacy & Security**).
4. **Enable Auto-Paste:** Click the menu bar icon → **Enable Auto-Paste (Accessibility)...** and toggle **SaveCopy** ON in **System Settings → Privacy & Security → Accessibility**.
5. *(Optional)* Enable **Launch at Login** from the menu bar icon (or add SaveCopy under **System Settings → General → Login Items & Extensions**).

## Privacy & Storage

- All clipboard history is stored **100% locally** on your Mac:
  - Text & metadata: `~/Library/Application Support/SaveCopy/history.json`
  - Saved images: `~/Library/Application Support/SaveCopy/images/`
- Deleting an image item or clicking **Clear Unpinned** automatically removes the corresponding image file from disk.
- Concealed and transient pasteboard types (such as passwords copied from 1Password or similar managers) are ignored automatically.

## Build from Source

Requires **macOS 26+** and **Xcode**.

```bash
git clone https://github.com/arshiasir/SaveCopy.git
cd SaveCopy
xcodebuild -project SaveCopy.xcodeproj -scheme SaveCopy -configuration Release -destination 'platform=macOS' CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO build
```

Or open `SaveCopy.xcodeproj` in Xcode, select **My Mac**, and press **`⌘R`**.

## Contributing

Issues and pull requests are welcome! Feel free to open an issue for bugs, ideas, or improvements.

## License

Released under the [MIT License](LICENSE).

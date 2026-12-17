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
| **Offline Voice Dictation (75 Languages)** | Press **`⌥D`** to dictate completely offline using native [`tinyasr`](https://github.com/dkaraush/tinyasr) models (~30–37 MB per language, including Persian, English, Arabic, German, French, and 70+ more). Auto-copies & pastes into the active text field. |
| **Built-in Auto-Updater** | Automatically checks GitHub Releases for new versions and lets you download and open updates with one click. |
| **100% Local & Private** | Clipboard history and speech recognition run locally on your Mac. Automatically ignores concealed/transient items from password managers. |

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| **`⌥V`** | Toggle SaveCopy clipboard popup *(customizable from menu bar: `⌥V`, `⌥⌘V`, `⇧⌘V`, `⌃⇧V`, `⌥Space`)* |
| **`⌥D`** | Start / stop offline Voice Dictation *(customizable from menu bar: `⌥D`, `⌥S`, `⌥R`, `⌥Space`, `⇧⌘D`, `⌃⇧D`)* |
| **`↑` / `↓`** | Move selection up or down |
| **`Enter`** | Paste selected item (or finish & paste voice dictation) |
| **`⌘1` – `⌘9`** | Instantly paste items 1 through 9 |
| **`Esc`** | Close popup / cancel dictation |

## Installation

1. Download the latest **`.dmg`** (e.g. `SaveCopy-v1.2.1-macOS.dmg`) from the [Latest Release](https://github.com/arshiasir/SaveCopy/releases/latest).
2. Open the `.dmg` and drag **SaveCopy** into **Applications**.
3. Launch **SaveCopy** from Applications — a clipboard icon will appear in your menu bar.
   > **First Launch ("Apple could not verify SaveCopy"):** Because this open-source build is not notarized with a paid Apple Developer account, macOS Gatekeeper blocks it on first launch. To open it (only needed once):
   > - **Option A (System Settings):** Click **Done** on the alert → open **System Settings → Privacy & Security** → scroll down and click **Open Anyway** next to `"SaveCopy" was blocked`.
   > - **Option B (Terminal):** Run:
   >   ```bash
   >   xattr -cr /Applications/SaveCopy.app
   >   ```
4. **Enable Auto-Paste:** Click the menu bar icon → **Enable Auto-Paste (Accessibility)...** and toggle **SaveCopy** ON in **System Settings → Privacy & Security → Accessibility**.
5. **Offline Voice Dictation:** Press **`⌥D`** (or click **Voice Language...** in the menu bar) to download your preferred language model once, then dictate 100% offline anytime.
6. *(Optional)* Enable **Launch at Login** from the menu bar icon (or add SaveCopy under **System Settings → General → Login Items & Extensions**).

## Privacy & Storage

- All clipboard history and downloaded voice models are stored **100% locally** on your Mac:
  - Text & metadata: `~/Library/Application Support/SaveCopy/history.json`
  - Saved images: `~/Library/Application Support/SaveCopy/images/`
  - Offline speech models: `~/Library/Application Support/SaveCopy/models/`
- Deleting an image item or clicking **Clear Unpinned** automatically removes the corresponding image file from disk.
- Concealed and transient pasteboard types (such as passwords copied from 1Password or similar managers) are ignored automatically.

## Build from Source

Requires **macOS 26+**, **Xcode**, and **Rust** (to build `libtinyasr.a` once).

```bash
git clone https://github.com/arshiasir/SaveCopy.git
cd SaveCopy
./Vendor/TinyASR/build_tinyasr.sh
xcodebuild -project SaveCopy.xcodeproj -scheme SaveCopy -configuration Release -destination 'platform=macOS' CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO build
```

To build the styled drag-to-Applications `.dmg`:

```bash
./scripts/build_dmg.sh
```

Or open `SaveCopy.xcodeproj` in Xcode, select **My Mac**, and press **`⌘R`**.

## Contributing

Issues and pull requests are welcome! Feel free to open an issue for bugs, ideas, or improvements.

## License

Released under the [MIT License](LICENSE).

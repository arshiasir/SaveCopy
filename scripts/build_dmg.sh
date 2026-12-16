#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT="$REPO_DIR/SaveCopy.xcodeproj"
SCHEME="SaveCopy"
DERIVED_DATA="/tmp/SaveCopyReleaseBuild"
DIST_DIR="$REPO_DIR/dist"

# Read MARKETING_VERSION from project.xcproj
VERSION="$(grep -m1 '"MARKETING_VERSION"' "$PROJECT/project.xcproj" | sed -E 's/.*"MARKETING_VERSION":[[:space:]]*"([^"]+)".*/\1/')"
VOL_NAME="SaveCopy"
DMG_FINAL="$DIST_DIR/SaveCopy-v${VERSION}-macOS.dmg"
DMG_RW="/tmp/SaveCopy-rw-$$.dmg"
STAGING="/tmp/SaveCopyDMGStaging-$$"
BG_DIR="$STAGING/.background"
BG_PNG="$BG_DIR/background.png"

cleanup() {
    rm -rf "$STAGING" "$DMG_RW"
}
trap cleanup EXIT

echo "==> Building SaveCopy v${VERSION} (Release)..."
xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Release -derivedDataPath "$DERIVED_DATA" build >/dev/null

APP_PATH="$DERIVED_DATA/Build/Products/Release/SaveCopy.app"
mkdir -p "$DIST_DIR" "$BG_DIR"
cp -R "$APP_PATH" "$STAGING/SaveCopy.app"
ln -s /Applications "$STAGING/Applications"

echo "==> Rendering Retina DMG installer background..."
swift - "$BG_PNG" "$VERSION" <<'SWIFT'
import AppKit
import CoreGraphics
import Foundation

let outPath = CommandLine.arguments[1]
let version = CommandLine.arguments[2]

let width = 600
let height = 380
let scale = 2
let pixelW = width * scale
let pixelH = height * scale

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pixelW,
    pixelsHigh: pixelH,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fatalError("Failed to create bitmap")
}
rep.size = NSSize(width: width, height: height)

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
guard let ctx = NSGraphicsContext.current?.cgContext else {
    fatalError("No CGContext")
}

// Soft light macOS installer gradient background
let colorSpace = CGColorSpaceCreateDeviceRGB()
let colors = [
    NSColor(calibratedRed: 0.96, green: 0.97, blue: 0.99, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.89, green: 0.92, blue: 0.97, alpha: 1.0).cgColor
] as CFArray
if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: CGFloat(height)),
        end: CGPoint(x: 0, y: 0),
        options: []
    )
}

// Subtle glass-like drop zone cards behind left (SaveCopy.app) and right (Applications)
func drawCard(centerX: CGFloat, centerY: CGFloat, w: CGFloat, h: CGFloat) {
    let rect = CGRect(x: centerX - w / 2, y: centerY - h / 2, width: w, height: h)
    let path = CGPath(roundedRect: rect, cornerWidth: 22, cornerHeight: 22, transform: nil)
    ctx.saveGState()
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.55).cgColor)
    ctx.addPath(path)
    ctx.fillPath()
    ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.08).cgColor)
    ctx.setLineWidth(1.0)
    ctx.addPath(path)
    ctx.strokePath()
    ctx.restoreGState()
}

// Note: CoreGraphics y=0 is bottom; Finder icon y=185 from top => CG y = 380 - 185 = 195
drawCard(centerX: 165, centerY: 195, w: 152, h: 162)
drawCard(centerX: 435, centerY: 195, w: 152, h: 162)

// Draw sleek arrow from left card to right card
ctx.saveGState()
ctx.setStrokeColor(NSColor(calibratedRed: 0.25, green: 0.45, blue: 0.85, alpha: 0.85).cgColor)
ctx.setLineWidth(4.0)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)

let arrowY: CGFloat = 195
ctx.move(to: CGPoint(x: 266, y: arrowY))
ctx.addLine(to: CGPoint(x: 334, y: arrowY))
ctx.move(to: CGPoint(x: 318, y: arrowY + 13))
ctx.addLine(to: CGPoint(x: 334, y: arrowY))
ctx.addLine(to: CGPoint(x: 318, y: arrowY - 13))
ctx.strokePath()
ctx.restoreGState()

// Title at top
let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 20, weight: .semibold),
    .foregroundColor: NSColor(calibratedWhite: 0.14, alpha: 1.0)
]
let title = NSAttributedString(string: "Install SaveCopy", attributes: titleAttrs)
let titleSize = title.size()
title.draw(at: NSPoint(x: (CGFloat(width) - titleSize.width) / 2, y: CGFloat(height) - 52))

// Subtitle at bottom
let subAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
    .foregroundColor: NSColor(calibratedWhite: 0.38, alpha: 1.0)
]
let sub = NSAttributedString(string: "Drag SaveCopy to the Applications folder  •  v\(version)", attributes: subAttrs)
let subSize = sub.size()
sub.draw(at: NSPoint(x: (CGFloat(width) - subSize.width) / 2, y: 34))

NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fatalError("Failed to encode PNG")
}
try pngData.write(to: URL(fileURLWithPath: outPath))
SWIFT

echo "==> Creating read-write DMG..."
rm -f "$DMG_RW" "$DMG_FINAL"
hdiutil create -volname "$VOL_NAME" -srcfolder "$STAGING" -ov -format UDRW -fs HFS+ "$DMG_RW" >/dev/null

# Detach any existing mounted SaveCopy volume first
hdiutil detach "/Volumes/$VOL_NAME" -force >/dev/null 2>&1 || true

MOUNT_OUTPUT="$(hdiutil attach -readwrite -noverify -noautoopen "$DMG_RW")"
DEVICE="$(echo "$MOUNT_OUTPUT" | awk '/^\/dev\// {print $1; exit}')"
MOUNT_POINT="/Volumes/$VOL_NAME"

echo "==> Styling Finder installer window..."
osascript <<EOF
tell application "Finder"
    tell disk "$VOL_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {240, 180, 840, 560}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 104
        set text size of viewOptions to 13
        set background picture of viewOptions to file ".background:background.png"
        set position of item "SaveCopy.app" of container window to {165, 185}
        set position of item "Applications" of container window to {435, 185}
        update without registering applications
        delay 1
        close
    end tell
end tell
EOF

# Hide .background folder and ensure Finder flushes .DS_Store
chflags hidden "$MOUNT_POINT/.background" || true
sync
sleep 1

hdiutil detach "$DEVICE" >/dev/null

echo "==> Compressing final DMG..."
hdiutil convert "$DMG_RW" -format UDZO -imagekey zlib-level=9 -o "$DMG_FINAL" >/dev/null

echo "==> Created: $DMG_FINAL ($(du -h "$DMG_FINAL" | awk '{print $1}'))"

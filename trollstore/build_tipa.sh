#!/bin/bash
set -euo pipefail

APP_NAME="CarDeck"
VERSION="1.1.0"
BUILD_DIR="build_trollstore"
APP_BUNDLE="${BUILD_DIR}/Payload/${APP_NAME}.app"
OUT_TIPA="packages/${APP_NAME}-${VERSION}-TrollStore.tipa"

rm -rf "${BUILD_DIR}"
mkdir -p "${APP_BUNDLE}" packages

echo "==> Generating CarDeck Suzuki XL7 App Icons (120x120 & 180x180)..."
swift - <<'SWIFT'
import AppKit

func makeIcon(size: Int, path: String) {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let bg = NSGradient(colors: [
        NSColor(calibratedRed: 0.04, green: 0.09, blue: 0.20, alpha: 1.0),
        NSColor(calibratedRed: 0.09, green: 0.18, blue: 0.36, alpha: 1.0),
        NSColor(calibratedRed: 0.72, green: 0.09, blue: 0.14, alpha: 1.0)
    ])!
    bg.draw(in: rect, angle: -45)

    // Subtle border glow
    let inset = CGFloat(size) * 0.06
    let border = NSBezierPath(roundedRect: rect.insetBy(dx: inset, dy: inset), xRadius: CGFloat(size) * 0.20, yRadius: CGFloat(size) * 0.20)
    NSColor(calibratedRed: 0.35, green: 0.80, blue: 1.0, alpha: 0.55).setStroke()
    border.lineWidth = CGFloat(size) * 0.025
    border.stroke()

    // Play triangle icon in center-top
    let cx = CGFloat(size) * 0.50
    let cy = CGFloat(size) * 0.60
    let r  = CGFloat(size) * 0.17
    let tri = NSBezierPath()
    tri.move(to: NSPoint(x: cx - r * 0.65, y: cy + r * 0.85))
    tri.line(to: NSPoint(x: cx + r * 1.05, y: cy))
    tri.line(to: NSPoint(x: cx - r * 0.65, y: cy - r * 0.85))
    tri.close()
    NSColor.white.setFill()
    tri.fill()

    // "XL7" label at bottom
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: CGFloat(size) * 0.21, weight: .heavy),
        .foregroundColor: NSColor(calibratedRed: 0.58, green: 0.88, blue: 1.0, alpha: 1.0)
    ]
    let str = NSAttributedString(string: "XL7", attributes: attrs)
    let sz = str.size()
    str.draw(at: NSPoint(x: (CGFloat(size) - sz.width) / 2.0, y: CGFloat(size) * 0.15))

    NSGraphicsContext.restoreGraphicsState()
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: path))
}

makeIcon(size: 120, path: "build_trollstore/Payload/CarDeck.app/AppIcon60x60@2x.png")
makeIcon(size: 180, path: "build_trollstore/Payload/CarDeck.app/AppIcon60x60@3x.png")
SWIFT

echo "==> Compiling CarDeck TrollStore arm64 binary (iOS 15.0+)..."
IOS_SDK=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos clang \
    -arch arm64 \
    -isysroot "${IOS_SDK}" \
    -miphoneos-version-min=15.0 \
    -fobjc-arc \
    -O2 \
    -Isrc \
    -Itrollstore \
    -framework UIKit \
    -framework Foundation \
    -framework CarPlay \
    -framework WebKit \
    -framework AVFoundation \
    -framework QuartzCore \
    -framework CoreGraphics \
    src/CDTelexEngine.m \
    trollstore/CDTrollStoreConfig.m \
    trollstore/CDCarDeckWorkspaceVC.m \
    trollstore/CDTrollCarPlaySceneDelegate.m \
    trollstore/CDTrollPhoneSceneDelegate.m \
    trollstore/CDTrollSettingsVC.m \
    trollstore/AppDelegate.m \
    trollstore/main.m \
    -o "${APP_BUNDLE}/${APP_NAME}"

cp trollstore/Info.plist "${APP_BUNDLE}/Info.plist"
chmod +x "${APP_BUNDLE}/${APP_NAME}"

echo "==> Fake-signing with TrollStore CarPlay entitlements (ldid)..."
ldid -Strollstore/entitlements.plist "${APP_BUNDLE}/${APP_NAME}"

echo "==> Verifying binary & embedded entitlements..."
file "${APP_BUNDLE}/${APP_NAME}"
ldid -e "${APP_BUNDLE}/${APP_NAME}" | tee /tmp/tipa-ents.plist
grep -q "com.apple.developer.carplay-maps" /tmp/tipa-ents.plist
grep -q "com.apple.developer.carplay-audio" /tmp/tipa-ents.plist

echo "==> Packaging ${OUT_TIPA}..."
(cd "${BUILD_DIR}" && zip -qr "../${OUT_TIPA}" Payload)
ls -lh "${OUT_TIPA}"

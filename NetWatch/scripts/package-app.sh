#!/bin/bash
#
# package-app.sh — Build NetWatch and package it as a macOS .app bundle
#
# Usage:
#   ./scripts/package-app.sh              # Build and create .app in current dir
#   ./scripts/package-app.sh --install    # Also copy to /Applications
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_NAME="NetWatch"
BUNDLE_ID="com.local.netwatch"
VERSION="1.0"
BUILD_VERSION="1"
MIN_MACOS="13.0"

INSTALL=false
if [[ "${1:-}" == "--install" ]]; then
    INSTALL=true
fi

cd "$PROJECT_DIR"

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  NetWatch — App Bundler"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# ── Step 1: Build release binary ──────────────────────────────────
echo ""
echo "▸ Building release binary..."
swift build -c release 2>&1 | tail -5
BINARY=".build/release/$APP_NAME"
if [[ ! -f "$BINARY" ]]; then
    echo "✗ Build failed — binary not found at $BINARY"
    exit 1
fi
echo "  ✓ Binary built: $BINARY"

# ── Step 2: Generate .icns from SVG ──────────────────────────────
echo ""
echo "▸ Generating app icon..."
SVG_SOURCE="Resources/AppIcon.svg"
ICONSET_DIR="/tmp/${APP_NAME}.iconset"
ICNS_FILE="/tmp/${APP_NAME}.icns"

if [[ ! -f "$SVG_SOURCE" ]]; then
    echo "  ⚠ No SVG icon found at $SVG_SOURCE — skipping icon generation"
    ICNS_FILE=""
else
    rm -rf "$ICONSET_DIR"
    mkdir -p "$ICONSET_DIR"

    # macOS .icns requires these specific sizes
    SIZES=(16 32 64 128 256 512 1024)

    # Use sips to convert SVG → PNG at each required size
    # First, convert SVG to a high-res PNG using the built-in macOS tool
    MASTER_PNG="/tmp/${APP_NAME}_master.png"

    # Try qlmanage (Quick Look) to render SVG → PNG
    qlmanage -t -s 1024 -o /tmp "$SVG_SOURCE" 2>/dev/null || true
    QLMANAGE_OUTPUT="/tmp/AppIcon.svg.png"

    if [[ -f "$QLMANAGE_OUTPUT" ]]; then
        mv "$QLMANAGE_OUTPUT" "$MASTER_PNG"
    else
        # Fallback: try rsvg-convert if available
        if command -v rsvg-convert &>/dev/null; then
            rsvg-convert -w 1024 -h 1024 "$SVG_SOURCE" -o "$MASTER_PNG"
        else
            # Last resort: use Python with cairosvg or just skip
            echo "  ⚠ Cannot convert SVG (install librsvg: brew install librsvg)"
            echo "  ⚠ Skipping icon generation"
            ICNS_FILE=""
        fi
    fi

    if [[ -n "$ICNS_FILE" && -f "$MASTER_PNG" ]]; then
        # Generate all required icon sizes
        sips -z 16 16     "$MASTER_PNG" --out "$ICONSET_DIR/icon_16x16.png"      >/dev/null 2>&1
        sips -z 32 32     "$MASTER_PNG" --out "$ICONSET_DIR/icon_16x16@2x.png"   >/dev/null 2>&1
        sips -z 32 32     "$MASTER_PNG" --out "$ICONSET_DIR/icon_32x32.png"      >/dev/null 2>&1
        sips -z 64 64     "$MASTER_PNG" --out "$ICONSET_DIR/icon_32x32@2x.png"   >/dev/null 2>&1
        sips -z 128 128   "$MASTER_PNG" --out "$ICONSET_DIR/icon_128x128.png"    >/dev/null 2>&1
        sips -z 256 256   "$MASTER_PNG" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null 2>&1
        sips -z 256 256   "$MASTER_PNG" --out "$ICONSET_DIR/icon_256x256.png"    >/dev/null 2>&1
        sips -z 512 512   "$MASTER_PNG" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null 2>&1
        sips -z 512 512   "$MASTER_PNG" --out "$ICONSET_DIR/icon_512x512.png"    >/dev/null 2>&1
        sips -z 1024 1024 "$MASTER_PNG" --out "$ICONSET_DIR/icon_512x512@2x.png" >/dev/null 2>&1

        # Convert iconset to icns
        iconutil -c icns "$ICONSET_DIR" -o "$ICNS_FILE"
        rm -rf "$ICONSET_DIR" "$MASTER_PNG"
        echo "  ✓ Icon generated: $ICNS_FILE"
    fi
fi

# ── Step 3: Create .app bundle ────────────────────────────────────
echo ""
echo "▸ Creating app bundle..."
APP_DIR="$PROJECT_DIR/${APP_NAME}.app"
rm -rf "$APP_DIR"

mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

# Copy binary
cp "$BINARY" "$APP_DIR/Contents/MacOS/$APP_NAME"

# Copy icon if available
ICON_ENTRY=""
if [[ -n "${ICNS_FILE:-}" && -f "${ICNS_FILE:-}" ]]; then
    cp "$ICNS_FILE" "$APP_DIR/Contents/Resources/AppIcon.icns"
    ICON_ENTRY="	<key>CFBundleIconFile</key>
	<string>AppIcon</string>"
    rm -f "$ICNS_FILE"
fi

# Create Info.plist
cat > "$APP_DIR/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key>
	<string>${APP_NAME}</string>
	<key>CFBundleIdentifier</key>
	<string>${BUNDLE_ID}</string>
	<key>CFBundleName</key>
	<string>${APP_NAME}</string>
	<key>CFBundleDisplayName</key>
	<string>${APP_NAME}</string>
	<key>CFBundleVersion</key>
	<string>${BUILD_VERSION}</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>LSMinimumSystemVersion</key>
	<string>${MIN_MACOS}</string>
	<key>LSUIElement</key>
	<false/>
	<key>NSHighResolutionCapable</key>
	<true/>
${ICON_ENTRY}
</dict>
</plist>
PLIST

# Create PkgInfo
echo -n "APPL????" > "$APP_DIR/Contents/PkgInfo"

echo "  ✓ App bundle created: $APP_DIR"

# ── Step 4: Install (optional) ────────────────────────────────────
if $INSTALL; then
    echo ""
    echo "▸ Installing to /Applications..."
    DEST="/Applications/${APP_NAME}.app"
    if [[ -d "$DEST" ]]; then
        echo "  Removing existing installation..."
        rm -rf "$DEST"
    fi
    cp -R "$APP_DIR" "$DEST"
    echo "  ✓ Installed to $DEST"

    # Touch the app so LaunchServices picks it up
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" 2>/dev/null || true
    echo "  ✓ Registered with LaunchServices"
fi

# ── Done ──────────────────────────────────────────────────────────
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  ✓ Done!"
echo ""
echo "  To launch:  open ${APP_DIR}"
if ! $INSTALL; then
    echo "  To install: ./scripts/package-app.sh --install"
fi
echo ""
echo "  Once installed, find it via:"
echo "    • Spotlight (⌘ Space → \"NetWatch\")"
echo "    • Launchpad"
echo "    • Drag from /Applications to Dock"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

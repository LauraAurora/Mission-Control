#!/bin/zsh

set -euo pipefail

SCRIPT_DIR="${0:A:h}"
PROJECT_DIR="${SCRIPT_DIR:h}"
OUTPUT_ROOT="${PROJECT_DIR:h}"
BUILD_DIR="$PROJECT_DIR/.build"
DIST_APP_DIR="$PROJECT_DIR/dist/Zorp.app"
ARCHIVE_PATH="$OUTPUT_ROOT/Zorp-0.8.5-Martinsburg-macOS.zip"
STAGING_ROOT="$(mktemp -d /private/tmp/zorp-release.XXXXXX)"
APP_DIR="$STAGING_ROOT/Zorp.app"

cleanup() {
    if [[ "$STAGING_ROOT" == /private/tmp/zorp-release.* ]]; then
        rm -rf "$STAGING_ROOT"
    fi
}
trap cleanup EXIT

export CLANG_MODULE_CACHE_PATH="$BUILD_DIR/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$BUILD_DIR/swiftpm-module-cache"

mkdir -p \
    "$BUILD_DIR/clang-cache" \
    "$BUILD_DIR/swiftpm-module-cache" \
    "$PROJECT_DIR/dist" \
    "$APP_DIR/Contents/MacOS"

swift build \
    --disable-sandbox \
    --configuration release \
    --cache-path "$BUILD_DIR/package-cache" \
    --scratch-path "$BUILD_DIR"

cp "$BUILD_DIR/arm64-apple-macosx/release/Zorp" "$APP_DIR/Contents/MacOS/Zorp"
cp "$PROJECT_DIR/support/Info.plist" "$APP_DIR/Contents/Info.plist"
rm -rf "$APP_DIR/Zorp_Zorp.bundle"
mkdir -p "$APP_DIR/Contents/Resources"
rm -rf "$APP_DIR/Contents/Resources/CompanyLogos"
cp -R "$PROJECT_DIR/assets/CompanyLogos" "$APP_DIR/Contents/Resources/CompanyLogos"
rm -rf "$APP_DIR/Contents/Resources/Zorp"
mkdir -p "$APP_DIR/Contents/Resources/Zorp"
cp "$PROJECT_DIR/assets/Zorp/zorp-jelly-v1-cropped.png" "$APP_DIR/Contents/Resources/Zorp/zorp-jelly-v1-cropped.png"
cp "$PROJECT_DIR/assets/Zorp/zorp-jelly-base-v2.png" "$APP_DIR/Contents/Resources/Zorp/zorp-jelly-base-v2.png"
cp "$PROJECT_DIR/Vendor/AstronomyEngineC/LICENSE.txt" "$APP_DIR/Contents/Resources/AstronomyEngine-LICENSE.txt"

chmod +x "$APP_DIR/Contents/MacOS/Zorp"
plutil -lint "$APP_DIR/Contents/Info.plist"
xattr -cr "$APP_DIR"
codesign --force --deep --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

rm -rf "$DIST_APP_DIR"
cp -R "$APP_DIR" "$DIST_APP_DIR"

rm -f "$ARCHIVE_PATH"
(
    cd "$STAGING_ROOT"
    /usr/bin/zip -q -r -X "$ARCHIVE_PATH" "Zorp.app"
)

print "Built $DIST_APP_DIR"
print "Archived $ARCHIVE_PATH"

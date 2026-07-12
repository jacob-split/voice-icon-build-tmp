#!/bin/bash

set -euo pipefail
umask 077

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
ICON_SOURCE="$ROOT_DIR/Resources/AppIcon.icon"
OUTPUT_DIR="${1:-$ROOT_DIR/build/adaptive-icon}"
PARTIAL_PLIST="$OUTPUT_DIR/assetcatalog-generated-info.plist"

fail() {
    printf 'compile_icon_assets: ERROR: %s\n' "$*" >&2
    exit 1
}

[[ "$OUTPUT_DIR" == /* ]] || fail "output directory must be absolute"
[[ -f "$ICON_SOURCE/icon.json" && ! -L "$ICON_SOURCE" ]] \
    || fail "Icon Composer source is missing or unsafe"
ACTOOL="$(/usr/bin/xcrun --find actool 2>/dev/null)" \
    || fail "Xcode actool is required to compile the adaptive icon"
[[ -x "$ACTOOL" ]] || fail "Xcode actool is unavailable"

rm -rf "$OUTPUT_DIR"
mkdir -p "$OUTPUT_DIR"

"$ACTOOL" "$ICON_SOURCE" \
    --compile "$OUTPUT_DIR" \
    --app-icon AppIcon \
    --platform macosx \
    --target-device mac \
    --minimum-deployment-target 14.0 \
    --standalone-icon-behavior all \
    --include-all-app-icons \
    --output-partial-info-plist "$PARTIAL_PLIST" \
    --output-format human-readable-text \
    --notices \
    --warnings

[[ -f "$OUTPUT_DIR/Assets.car" && ! -L "$OUTPUT_DIR/Assets.car" ]] \
    || fail "actool did not produce Assets.car"
[[ -f "$OUTPUT_DIR/AppIcon.icns" && ! -L "$OUTPUT_DIR/AppIcon.icns" ]] \
    || fail "actool did not produce the fallback AppIcon.icns"
[[ "$(/usr/bin/plutil -extract CFBundleIconName raw -o - "$PARTIAL_PLIST")" == "AppIcon" ]] \
    || fail "actool did not emit CFBundleIconName=AppIcon"

ASSET_INFO="$OUTPUT_DIR/assetcatalog-info.json"
/usr/bin/assetutil --info "$OUTPUT_DIR/Assets.car" >"$ASSET_INFO"
for required_rendition in \
    '"AssetType" : "IconImageStack"' \
    '"Appearance" : "NSAppearanceNameAqua"' \
    '"Appearance" : "NSAppearanceNameDarkAqua"' \
    '"Appearance" : "ISAppearanceTintable"'
do
    /usr/bin/grep -Fq "$required_rendition" "$ASSET_INFO" \
        || fail "compiled catalog is missing: $required_rendition"
done

(
    cd "$OUTPUT_DIR"
    /usr/bin/shasum -a 256 Assets.car AppIcon.icns assetcatalog-generated-info.plist \
        >manifest.sha256
)
printf 'Compiled adaptive Voice icon: %s\n' "$OUTPUT_DIR"

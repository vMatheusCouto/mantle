#!/bin/bash
# Builds, signs, notarizes and packages Mantle into build/release.
#
# usage: Scripts/release.sh <version> [--unnotarized]      for example 2026.12.0-beta.1
#
# Needs the update signing key in the login keychain, made once with Sparkle's
# generate_keys --account mantle. Without the same key, installed copies refuse
# every later update.
#
# Also needs a Developer ID Application certificate, Config/Local.xcconfig with
# DEVELOPMENT_TEAM, and notarization credentials saved with:
# xcrun notarytool store-credentials mantle
#
# With --unnotarized it needs only the key. macOS then blocks the first launch
# until the user allows it.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "release: $1" >&2; exit 1; }
setting() { sed -nE "s/^$1 *= *([^ ]+).*/\1/p" Config/Local.xcconfig 2>/dev/null | tail -1 || true; }

version="${1:-}"
[[ "$version" =~ ^[0-9]{4}\.[0-9]{1,2}\.[0-9]+(-beta\.[0-9]+)?$ ]] || fail "expected a version such as 2026.12.0-beta.1"
[[ -z "$(git status --porcelain)" ]] || fail "commit or remove local changes first"

grep -qF "version = \"$version\"" App/WhatsNew.swift || fail "write what is new in $version in App/WhatsNew.swift"

out="build/release"
rm -rf "$out"
mkdir -p "$out"
build="$(git rev-list --count HEAD)"

xcodebuild -quiet -resolvePackageDependencies -project Mantle.xcodeproj -scheme Mantle -derivedDataPath "$out/derived"
sparkle="$out/derived/SourcePackages/artifacts/sparkle/Sparkle/bin"
key="$("$sparkle/generate_keys" --account mantle -p)" || fail "no update signing key named mantle in the keychain"

# Signs the update and writes the feed. Commit it as appcast.xml after the
# release is public, or people are offered a missing download.
feed() {
    mkdir "$out/updates"
    ln "$image" "$out/updates/"
    "$sparkle/generate_appcast" --account mantle \
        --download-url-prefix "https://github.com/vMatheusCouto/mantle/releases/download/v$version/" \
        -o "$out/appcast.xml" "$out/updates"
    grep -q "sparkle:edSignature" "$out/appcast.xml" || fail "the update feed is not signed"
    echo "$image"
    echo "$out/appcast.xml"
}

package() {
    mkdir "$out/image"
    ditto "$1" "$out/image/Mantle.app"
    ln -s /Applications "$out/image/Applications"
    image="$out/Mantle-$version.dmg"
    hdiutil create -quiet -volname Mantle -srcfolder "$out/image" -format UDZO "$image"
}

if [[ "${2:-}" == "--unnotarized" ]]; then
    xcodebuild -quiet -project Mantle.xcodeproj -scheme Mantle -configuration Release \
        -derivedDataPath "$out/derived" -destination "generic/platform=macOS" build \
        MARKETING_VERSION="${version%%-*}" CURRENT_PROJECT_VERSION="$build" \
        CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= SPARKLE_PUBLIC_KEY="$key" \
        ENABLE_HARDENED_RUNTIME=NO CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
        DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES \
        INSTALL_OWNER="$(id -un)" INSTALL_GROUP="$(id -gn)"
    app="$out/derived/Build/Products/Release/Mantle.app"
    # Debug symbols name folders of this Mac.
    codesign -d --entitlements - --xml "$app" > "$out/app.entitlements" 2>/dev/null
    library="$app/Contents/Frameworks/libNowPlayingBridge.dylib"
    strip -S -x "$library" 2>/dev/null
    codesign --force --sign - "$library"
    codesign --force --sign - --entitlements "$out/app.entitlements" "$app"
    codesign --verify --deep --strict "$app"
    if grep -rqa "$HOME" "$app"; then fail "the app contains paths of this Mac"; fi
    package "$app"
    feed
    exit
fi

team="$(setting DEVELOPMENT_TEAM)"
[[ -n "$team" ]] || fail "set DEVELOPMENT_TEAM in Config/Local.xcconfig"
security find-identity -v -p codesigning | grep -q "Developer ID Application.*($team)" || fail "no Developer ID Application certificate for the team"
xcrun notarytool history --keychain-profile mantle >/dev/null 2>&1 || fail "no notarization credentials named mantle"

xcodebuild -project Mantle.xcodeproj -scheme Mantle -configuration Release \
    -derivedDataPath "$out/derived" -archivePath "$out/Mantle.xcarchive" archive \
    MARKETING_VERSION="${version%%-*}" CURRENT_PROJECT_VERSION="$build" SPARKLE_PUBLIC_KEY="$key" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" \
    ENABLE_HARDENED_RUNTIME=YES OTHER_CODE_SIGN_FLAGS=--timestamp

cat > "$out/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>developer-id</string>
<key>teamID</key><string>$team</string>
<key>signingStyle</key><string>manual</string>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$out/Mantle.xcarchive" -exportPath "$out" -exportOptionsPlist "$out/export.plist"
codesign --verify --deep --strict "$out/Mantle.app"

package "$out/Mantle.app"
codesign --sign "Developer ID Application" --timestamp "$image"
xcrun notarytool submit "$image" --keychain-profile mantle --wait
xcrun stapler staple "$image"
spctl --assess --type open --context context:primary-signature "$image"

feed

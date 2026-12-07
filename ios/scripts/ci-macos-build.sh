#!/usr/bin/env bash
#
# Build, sign, and upload the Mac app (the Safari extension's carrier) in CI.
#
# It reuses the Apple Distribution certificate the workflow already imported
# into $SIGNING_KEYCHAIN (the same certificate signs the iOS and Mac apps),
# imports the Mac Installer Distribution certificate for the .pkg, then
# archives, exports a .pkg and uploads it. The Mac App Store profiles are
# installed by the workflow; project.yml's Release config names them.
#
# Required env (set by the workflow):
#   SIGNING_KEYCHAIN             keychain the "Import signing certificate" step created
#   KEYCHAIN_PASSWORD            its password (so we can authorize the installer key)
#   MAC_INSTALLER_CERT_BASE64    base64 of the 3rd Party Mac Developer Installer .p12
#   MAC_INSTALLER_CERT_PASSWORD  password for the .p12
#   APP_STORE_CONNECT_API_KEY_ID / APP_STORE_CONNECT_API_KEY_ISSUER_ID
#                                App Store Connect API key (p8 at ~/.appstoreconnect/private_keys/)
#   MARKETING_VERSION / BUILD_NUMBER
set -euo pipefail

: "${SIGNING_KEYCHAIN:?}"; : "${KEYCHAIN_PASSWORD:?}"
: "${APP_STORE_CONNECT_API_KEY_ID:?}"; : "${APP_STORE_CONNECT_API_KEY_ISSUER_ID:?}"
: "${MARKETING_VERSION:?}"; : "${BUILD_NUMBER:?}"
: "${MAC_INSTALLER_CERT_BASE64:?}"; : "${MAC_INSTALLER_CERT_PASSWORD:?}"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "==> Importing Mac Installer Distribution certificate"
P12="$TMP/mac_installer.p12"
printf '%s' "$MAC_INSTALLER_CERT_BASE64" | tr -d '[:space:]' | base64 --decode > "$P12"
if ! security import "$P12" -P "$MAC_INSTALLER_CERT_PASSWORD" -A -t cert -f pkcs12 -k "$SIGNING_KEYCHAIN"; then
    echo "::error::MAC_INSTALLER_CERT_BASE64 is not a readable .p12 (corrupt base64 or wrong MAC_INSTALLER_CERT_PASSWORD). Set it again with the testflight-secrets script."
    exit 1
fi
security set-key-partition-list -S apple-tool:,apple: -k "$KEYCHAIN_PASSWORD" "$SIGNING_KEYCHAIN" >/dev/null

echo "==> Archiving macOS"
set -o pipefail
LOG="$TMP/archive.log"
if ! xcodebuild \
    -project Texthyper.xcodeproj \
    -scheme TexthyperMac \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -archivePath build/TexthyperMac.xcarchive \
    MARKETING_VERSION="$MARKETING_VERSION" \
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
    OTHER_CODE_SIGN_FLAGS="--keychain $SIGNING_KEYCHAIN" \
    archive \
    2>&1 | tee "$LOG" | xcbeautify --renderer github-actions; then
    mkdir -p build/logs && cp "$LOG" build/logs/macos-archive.log
    exit 1
fi

echo "==> Exporting macOS App Store package"
xcodebuild \
    -exportArchive \
    -archivePath build/TexthyperMac.xcarchive \
    -exportPath build/export-mac \
    -exportOptionsPlist ExportOptionsMac.plist \
    OTHER_CODE_SIGN_FLAGS="--keychain $SIGNING_KEYCHAIN" \
    | xcbeautify --renderer github-actions

echo "==> Uploading macOS build to App Store Connect"
# shellcheck source=scripts/ci-asc-env.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/ci-asc-env.sh"
PKG=$(ls build/export-mac/*.pkg | head -n1)
echo "Uploading $PKG"
asc builds upload \
    --app "$ASC_APP_ID" \
    --pkg "$PKG" \
    --version "$MARKETING_VERSION" \
    --build-number "$BUILD_NUMBER"
echo "==> macOS upload complete"

#!/bin/sh
# Copies the shared WebExtension (extensions/web/ in the repo) into the Safari
# extension bundle, so Safari runs the same files as Chrome and Firefox.
# Safari alone gets the nativeMessaging permission, which lets the extension
# ask the Texthyper app for its token.
#
# Source: WEB_EXTENSION_DIR when set (e.g. a copy pointed at a dev server),
# otherwise ../extensions/web.
set -e

DST="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
SRC="${WEB_EXTENSION_DIR:-$SRCROOT/../extensions/web}"
mkdir -p "$DST"
rm -rf "$DST/manifest.json" "$DST"/*.js "$DST"/*.html "$DST"/*.css "$DST/icons" "$DST/fonts"

if [ ! -f "$SRC/manifest.json" ]; then
  echo "error: no manifest.json in $SRC"
  exit 1
fi

(cd "$SRC" && tar -cf - --exclude README.md --exclude .DS_Store .) | tar -xf - -C "$DST"
echo "Copied $SRC into the Safari extension"

plutil -insert permissions -string nativeMessaging -append "$DST/manifest.json"

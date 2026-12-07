#!/usr/bin/env bash
# Export asc CLI environment for CI. Source after writing the AuthKey_*.p8 file.
#
# Expects (from GitHub Actions secrets / workflow env):
#   APP_STORE_CONNECT_API_KEY_ID
#   APP_STORE_CONNECT_API_KEY_ISSUER_ID
#
# Optional:
#   ASC_APP_ID  (defaults to Texthyper's App Store Connect app id)

: "${APP_STORE_CONNECT_API_KEY_ID:?APP_STORE_CONNECT_API_KEY_ID is required}"
: "${APP_STORE_CONNECT_API_KEY_ISSUER_ID:?APP_STORE_CONNECT_API_KEY_ISSUER_ID is required}"

export ASC_TELEMETRY_DISABLED=1
export ASC_BYPASS_KEYCHAIN=1
export ASC_APP_ID="${ASC_APP_ID:-6827296855}"
export ASC_KEY_ID="$APP_STORE_CONNECT_API_KEY_ID"
export ASC_ISSUER_ID="$APP_STORE_CONNECT_API_KEY_ISSUER_ID"

KEY_PATH="${ASC_PRIVATE_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8}"
if [[ ! -f "$KEY_PATH" ]]; then
    echo "error: App Store Connect API key not found at $KEY_PATH" >&2
    exit 1
fi
export ASC_PRIVATE_KEY_PATH="$KEY_PATH"

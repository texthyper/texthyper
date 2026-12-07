#!/usr/bin/env bash
# Fail fast if App Store Connect has already approved/released the marketing
# version we're about to build. Apple closes a version's "train" for new
# builds the moment it's approved, and an upload to a closed train is
# accepted by the uploader but rejected minutes later by email (ITMS-90062 /
# ITMS-90186), burning one of the day's capped uploads for nothing.
#
# After a release, project.yml's MARKETING_VERSION still equals the version
# that just shipped, so every push to main would hit this.
#
# Usage:
#   scripts/ci-check-version-open.sh <marketing-version>
#
# Exits 3 when the version is closed, so callers can tell that apart from an
# auth or network failure.
#
# Expects asc auth in the environment (CI: source scripts/ci-asc-env.sh first;
# locally the keychain login asc already has is enough). Requires jq.

set -euo pipefail

version="${1:?usage: $0 <marketing-version>}"
app_id="${ASC_APP_ID:-6827296855}"

command -v asc >/dev/null || { echo "error: asc CLI not found" >&2; exit 1; }
command -v jq  >/dev/null || { echo "error: jq not found" >&2; exit 1; }

# App Store Connect states in which a version no longer accepts new builds.
# Everything else (PREPARE_FOR_SUBMISSION, WAITING_FOR_REVIEW, IN_REVIEW,
# DEVELOPER_REJECTED, REJECTED, METADATA_REJECTED, INVALID_BINARY, ...) is open.
closed_states='["ACCEPTED","PENDING_APPLE_RELEASE","PENDING_DEVELOPER_RELEASE","PENDING_RELEASE","PROCESSING_FOR_APP_STORE","PROCESSING_FOR_DISTRIBUTION","READY_FOR_DISTRIBUTION","READY_FOR_SALE","PREORDER_READY_FOR_SALE","REPLACED_WITH_NEW_VERSION","REMOVED_FROM_SALE"]'

json=$(asc versions list --app "$app_id" --version "$version" --platform IOS,MAC_OS --paginate)

# Only trust exact versionString matches; --version is a server-side filter but
# be defensive. Check both the legacy appStoreState and newer appVersionState.
closed=$(jq -r --arg v "$version" --argjson closed "$closed_states" '
  [ .data[]
    | select(.attributes.versionString == $v)
    | select((.attributes.appStoreState as $s | $closed | index($s))
          or (.attributes.appVersionState as $s | $closed | index($s)))
    | "\(.attributes.platform) \(.attributes.appStoreState // .attributes.appVersionState)"
  ] | join(", ")' <<< "$json")

if [[ -n "$closed" ]]; then
    echo "Version $version is closed for new builds in App Store Connect ($closed)."
    exit 3
fi

count=$(jq '[.data[] | select(.attributes.versionString == $v)] | length' --arg v "$version" <<< "$json")
if [[ "$count" -eq 0 ]]; then
    echo "Version $version doesn't exist in App Store Connect yet, so it is open for builds."
else
    states=$(jq -r --arg v "$version" '[.data[] | select(.attributes.versionString == $v) | "\(.attributes.platform) \(.attributes.appStoreState)"] | join(", ")' <<< "$json")
    echo "Version $version is open for builds ($states)."
fi

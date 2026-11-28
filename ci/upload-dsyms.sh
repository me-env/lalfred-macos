#!/bin/bash
set -euo pipefail

# Uploads the archive's dSYMs to PostHog so crash stack traces are symbolicated.
# Runs in CI only, so local builds never need posthog-cli.
# Skips (exit 0) when the PostHog credentials are not configured, e.g. on forks.
#
# Env:
#   POSTHOG_CLI_API_KEY     personal API key (scopes: error tracking write, organization read)
#   POSTHOG_CLI_PROJECT_ID  numeric project id, the "12345" in eu.posthog.com/project/12345
#   POSTHOG_CLI_HOST        defaults to the EU cloud

POSTHOG_CLI_VERSION="0.20.1"
ARCHIVE="build/LAlfred.xcarchive"
APP_INFO_PLIST="${ARCHIVE}/Products/Applications/L'Alfred.app/Contents/Info.plist"

if [[ -z "${POSTHOG_CLI_API_KEY:-}" || -z "${POSTHOG_CLI_PROJECT_ID:-}" ]]; then
  echo "==> PostHog credentials not set; skipping dSYM upload."
  exit 0
fi

export POSTHOG_CLI_HOST="${POSTHOG_CLI_HOST:-https://eu.posthog.com}"

echo "==> Installing posthog-cli ${POSTHOG_CLI_VERSION}"
npm install -g "@posthog/cli@${POSTHOG_CLI_VERSION}"

plist_value() {
  /usr/libexec/PlistBuddy -c "Print :$1" "${APP_INFO_PLIST}"
}

echo "==> Uploading dSYMs from ${ARCHIVE}/dSYMs to ${POSTHOG_CLI_HOST}"
posthog-cli dsym upload \
  --directory "${ARCHIVE}/dSYMs" \
  --main-dsym "L'Alfred.app.dSYM" \
  --release-name "$(plist_value CFBundleIdentifier)" \
  --release-version "$(plist_value CFBundleShortVersionString)" \
  --build "$(plist_value CFBundleVersion)" \
  --skip-on-conflict

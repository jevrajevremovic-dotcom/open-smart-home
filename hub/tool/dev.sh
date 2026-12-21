#!/usr/bin/env bash
# Tries the hub on a desk: two stand-in homes and the hub on :8180.
# Data goes to $OSH_HUB_DATA (default: ./data, ignored by git).
set -euo pipefail
cd "$(dirname "$0")/.."
DART=${DART:-dart}
"$DART" run tool/fake_home_assistant.dart &
FAKE=$!
trap 'kill $FAKE 2>/dev/null' EXIT
OSH_HUB_POLL_SECONDS=${OSH_HUB_POLL_SECONDS:-30} "$DART" run bin/hub.dart

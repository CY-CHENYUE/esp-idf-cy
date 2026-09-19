#!/usr/bin/env bash
set -euo pipefail

if [ "${ESP_IDF_CY_LIVE_EIM_RELEASE:-0}" != 1 ]; then
  echo 'SKIP=eim-release-live:set ESP_IDF_CY_LIVE_EIM_RELEASE=1'
  exit 0
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
curl -fsSL \
  --connect-timeout 10 \
  --max-time 30 \
  -H 'Accept: application/vnd.github+json' \
  -H 'X-GitHub-Api-Version: 2022-11-28' \
  -H 'User-Agent: esp-idf-cy-contract-test' \
  'https://api.github.com/repos/espressif/idf-im-ui/releases/latest' \
  | python3 "$ROOT/tests/eim_release_contract.py" \
      --source "$ROOT/scripts/eim-windows.ps1" --metadata -

echo 'PASS=eim-release-live'

#!/usr/bin/env bash
set -eu

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHECKER="$ROOT/tests/eim_release_contract.py"
SOURCE="$ROOT/scripts/eim-windows.ps1"
FIXTURE="$ROOT/tests/fixtures/eim-release-v0.17.4.json"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() {
  echo "FAIL=eim-release-contract:$1" >&2
  exit 1
}

python3 "$CHECKER" --source "$SOURCE" --metadata "$FIXTURE" \
  | grep -Fqx 'PASS=eim-release-contract' \
  || fail current-versioned-asset

python3 - "$FIXTURE" "$TMP/legacy.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    release = json.load(handle)
release["tag_name"] = "v0.17.1"
asset = release["assets"][0]
asset["name"] = "eim-cli-windows-x64.exe"
asset["browser_download_url"] = (
    "https://github.com/espressif/idf-im-ui/releases/download/"
    "v0.17.1/eim-cli-windows-x64.exe"
)
with open(sys.argv[2], "w", encoding="utf-8") as handle:
    json.dump(release, handle)
PY
python3 "$CHECKER" --source "$SOURCE" --metadata "$TMP/legacy.json" \
  | grep -Fqx 'PASS=eim-release-contract' \
  || fail legacy-exact-asset

python3 - "$FIXTURE" \
  "$TMP/untrusted.json" "$TMP/duplicate.json" "$TMP/bad-digest.json" \
  "$TMP/cross-tag.json" "$TMP/wrong-repository.json" <<'PY'
import copy
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    release = json.load(handle)

untrusted = copy.deepcopy(release)
asset = untrusted["assets"][0]
asset["name"] = "eim-cli-windows-x64-preview.exe"
asset["browser_download_url"] = (
    "https://github.com/espressif/idf-im-ui/releases/download/"
    "v0.17.4/eim-cli-windows-x64-preview.exe"
)
with open(sys.argv[2], "w", encoding="utf-8") as handle:
    json.dump(untrusted, handle)

duplicate = copy.deepcopy(release)
duplicate["assets"].append(
    {
        "name": "eim-cli-windows-x64.exe",
        "digest": release["assets"][0]["digest"],
        "browser_download_url": (
            "https://github.com/espressif/idf-im-ui/releases/download/"
            "v0.17.4/eim-cli-windows-x64.exe"
        ),
    }
)
with open(sys.argv[3], "w", encoding="utf-8") as handle:
    json.dump(duplicate, handle)

bad_digest = copy.deepcopy(release)
bad_digest["assets"][0]["digest"] = "sha256:not-a-real-digest"
with open(sys.argv[4], "w", encoding="utf-8") as handle:
    json.dump(bad_digest, handle)

cross_tag = copy.deepcopy(release)
cross_tag["assets"][0]["browser_download_url"] = (
    "https://github.com/espressif/idf-im-ui/releases/download/"
    "v0.17.3/eim-cli-windows-x64_v0.17.4.exe"
)
with open(sys.argv[5], "w", encoding="utf-8") as handle:
    json.dump(cross_tag, handle)

wrong_repository = copy.deepcopy(release)
wrong_repository["assets"][0]["browser_download_url"] = (
    "https://github.com/example/idf-im-ui/releases/download/"
    "v0.17.4/eim-cli-windows-x64_v0.17.4.exe"
)
with open(sys.argv[6], "w", encoding="utf-8") as handle:
    json.dump(wrong_repository, handle)
PY

if python3 "$CHECKER" --source "$SOURCE" --metadata "$TMP/untrusted.json" >/dev/null 2>&1; then
  fail accepted-arbitrary-exe
fi
if python3 "$CHECKER" --source "$SOURCE" --metadata "$TMP/duplicate.json" >/dev/null 2>&1; then
  fail accepted-ambiguous-assets
fi
if python3 "$CHECKER" --source "$SOURCE" --metadata "$TMP/bad-digest.json" >/dev/null 2>&1; then
  fail accepted-bad-digest
fi
if python3 "$CHECKER" --source "$SOURCE" --metadata "$TMP/cross-tag.json" >/dev/null 2>&1; then
  fail accepted-cross-tag-url
fi
if python3 "$CHECKER" --source "$SOURCE" --metadata "$TMP/wrong-repository.json" >/dev/null 2>&1; then
  fail accepted-wrong-repository-url
fi

echo 'PASS=eim-release-contract-cases'

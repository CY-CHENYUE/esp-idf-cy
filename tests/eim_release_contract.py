#!/usr/bin/env python3
"""Validate the Windows EIM selector against official-style release metadata."""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any


TAG_PATTERN = re.compile(r"^v[0-9]+\.[0-9]+\.[0-9]+$")
DIGEST_PATTERN = re.compile(r"^sha256:[0-9a-fA-F]{64}$")
DOWNLOAD_BASE = "https://github.com/espressif/idf-im-ui/releases/download/"


class ContractError(ValueError):
    pass


def validate_source(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    required = {
        "tag-bound current filename": (
            '$versionedAssetName = "eim-cli-windows-x64_$Tag.exe"'
        ),
        "legacy exact filename": "$legacyAssetName = 'eim-cli-windows-x64.exe'",
        "closed allowlist": (
            "$allowedAssetNames = @($versionedAssetName, $legacyAssetName)"
        ),
        "case-sensitive selection": (
            "$allowedAssetNames -ccontains ([string] $_.name)"
        ),
        "unique asset gate": "$assets.Count -ne 1",
        "selected asset name": "$assetName = [string] $asset.name",
        "exact selected-name URL binding": (
            '$expectedDownloadUrl = "$ExpectedDownloadBase$tag/$assetName"'
        ),
        "case-sensitive exact URL gate": "$downloadUrl -cne $expectedDownloadUrl",
    }
    missing = [label for label, fragment in required.items() if fragment not in text]
    if missing:
        raise ContractError("PowerShell selector is missing: " + ", ".join(missing))

    if "$AssetName = 'eim-cli-windows-x64.exe'" in text:
        raise ContractError("obsolete global fixed asset name is still present")


def load_metadata(value: str) -> dict[str, Any]:
    if value == "-":
        payload = json.load(sys.stdin)
    else:
        with Path(value).open(encoding="utf-8") as handle:
            payload = json.load(handle)
    if not isinstance(payload, dict):
        raise ContractError("release metadata must be a JSON object")
    return payload


def select_asset(release: dict[str, Any]) -> tuple[str, dict[str, Any]]:
    if release.get("draft") is True or release.get("prerelease") is True:
        raise ContractError("draft or prerelease metadata is not allowed")

    tag = release.get("tag_name")
    if not isinstance(tag, str) or TAG_PATTERN.fullmatch(tag) is None:
        raise ContractError(f"invalid release tag: {tag!r}")

    allowed_names = {
        f"eim-cli-windows-x64_{tag}.exe",
        "eim-cli-windows-x64.exe",
    }
    assets = release.get("assets")
    if not isinstance(assets, list):
        raise ContractError("release assets must be a JSON array")
    matches = [
        asset
        for asset in assets
        if isinstance(asset, dict) and asset.get("name") in allowed_names
    ]
    if len(matches) != 1:
        raise ContractError(
            f"expected exactly one trusted Windows x64 asset for {tag}; "
            f"found {len(matches)}"
        )

    asset = matches[0]
    name = asset.get("name")
    digest = asset.get("digest")
    url = asset.get("browser_download_url")
    if not isinstance(digest, str) or DIGEST_PATTERN.fullmatch(digest) is None:
        raise ContractError(f"asset has no usable SHA256 digest: {digest!r}")
    expected_url = f"{DOWNLOAD_BASE}{tag}/{name}"
    if url != expected_url:
        raise ContractError(f"unexpected asset URL: {url!r}")

    return tag, asset


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--metadata", required=True, help="JSON path, or - for stdin")
    args = parser.parse_args()

    try:
        validate_source(args.source)
        release = load_metadata(args.metadata)
        tag, asset = select_asset(release)
    except (ContractError, json.JSONDecodeError, OSError) as error:
        print(f"FAIL=eim-release-contract:{error}", file=sys.stderr)
        return 1

    print(f"EIM_RELEASE={tag}")
    print(f"EIM_WINDOWS_ASSET={asset['name']}")
    print("PASS=eim-release-contract")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

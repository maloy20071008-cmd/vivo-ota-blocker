#!/usr/bin/env python3
"""Generate update.json for KernelSU/Magisk update checks from module.prop."""

import argparse
import json
import re
import sys
from pathlib import Path

REPO = "maloy20071008-cmd/vivo-ota-blocker"
BRANCH = "main"
ROOT = Path(__file__).resolve().parents[1]
MODULE_PROP = ROOT / "module" / "module.prop"
OUTPUT = ROOT / "update.json"
VERSION_RE = re.compile(r"^v\d+\.\d+(?:\.\d+)?$")


def read_properties(path):
    values = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if "=" not in line or line.lstrip().startswith("#"):
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip()
    return values


def render_manifest():
    prop = read_properties(MODULE_PROP)
    version = prop.get("version", "")
    if not VERSION_RE.fullmatch(version):
        raise SystemExit(f"invalid module version: {version!r}")
    try:
        version_code = int(prop.get("versionCode", ""))
    except ValueError as exc:
        raise SystemExit("versionCode must be an integer") from exc
    if version_code <= 0:
        raise SystemExit("versionCode must be positive")
    manifest = {
        "version": version,
        "versionCode": version_code,
        "zipUrl": f"https://github.com/{REPO}/releases/download/{version}/block_vivo_ota_{version}.zip",
        "changelog": f"https://raw.githubusercontent.com/{REPO}/{BRANCH}/CHANGELOG.md",
    }
    return json.dumps(manifest, ensure_ascii=False, indent=2) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail if update.json is stale instead of writing it")
    args = parser.parse_args()
    rendered = render_manifest()
    if args.check:
        try:
            current = OUTPUT.read_text(encoding="utf-8")
        except FileNotFoundError:
            current = None
        if current != rendered:
            print("update.json is missing or outdated; run scripts/update_manifest.py", file=sys.stderr)
            return 1
        print("update.json matches module.prop")
        return 0
    OUTPUT.write_text(rendered, encoding="utf-8")
    print(f"wrote {OUTPUT.name}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

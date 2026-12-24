#!/usr/bin/env python3
"""Generate the vivo/iQOO model lookup table from a catalog JSON file.

Usage: python3 scripts/generate_vivo_models.py site/catalog.json module/lib/vivo-models.tsv

Output format is TSV: brand<TAB>publicModel-or-codename<TAB>display name.
Rows with brand "*" are the fallback for devices whose brand prop is missing
or differs from the catalog entry.
"""

import json
import re
import sys
from collections import defaultdict
from pathlib import Path


def choose(labels, brand=None):
    def rank(label):
        lowered = label.lower()
        starts_with_brand = 0 if brand and lowered.startswith(brand.lower() + " ") else 1
        return (starts_with_brand, len(label), label)

    return sorted(labels, key=rank)[0]


def display(label, key):
    label = label.strip()
    if re.search(rf"[（(]\s*{re.escape(key)}\s*[)）]", label, re.I):
        return label
    return f"{label} ({key})"


def main():
    if len(sys.argv) != 3:
        print(
            "usage: generate_vivo_models.py CATALOG_JSON OUTPUT_TSV",
            file=sys.stderr,
        )
        return 2

    catalog = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    public_brand = defaultdict(set)
    public_all = defaultdict(set)
    public_keys = set()
    code_brand = defaultdict(set)
    code_all = defaultdict(set)

    for device in catalog.get("devices", []):
        key = (device.get("publicModel") or "").strip().upper()
        label = (device.get("label") or "").strip()
        brand = (device.get("brand") or "").strip().lower()
        if key and label:
            public_keys.add(key)
            public_all[key].add(label)
            if brand:
                public_brand[(brand, key)].add(label)
        for codename in device.get("codenames") or []:
            codename = (codename or "").strip().upper()
            if not codename:
                continue
            code_all[codename].add(label)
            if brand:
                code_brand[(brand, codename)].add(label)

    rows = []

    def add_key(key, brands, all_labels):
        fallback = display(choose(all_labels), key)
        for brand in sorted(brands):
            label = display(choose(brands[brand], brand), key)
            if label != fallback:
                rows.append((brand, key, label))
        rows.append(("*", key, fallback))

    for key in sorted(public_all):
        brands = {brand: labels for (brand, k), labels in public_brand.items() if k == key}
        add_key(key, brands, public_all[key])
    for key in sorted(code_all):
        if key in public_keys:
            continue
        brands = {brand: labels for (brand, k), labels in code_brand.items() if k == key}
        add_key(key, brands, code_all[key])

    rows.sort(key=lambda row: (row[1], row[0] != "*", row[0]))
    output = "".join(f"{brand}\t{key}\t{label}\n" for brand, key, label in rows)
    Path(sys.argv[2]).write_text(output, encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

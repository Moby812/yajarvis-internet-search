"""Validate the bundled suffix list or import an IANA text snapshot."""
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RULES = ROOT / "tlds.txt"
MANIFEST = ROOT / "plugin.json"


def validate(rules):
    if not rules or len(rules) != len(set(rules)):
        raise ValueError("Empty or duplicate suffix list")
    for rule in rules:
        if not re.fullmatch(r"\*\.[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?", rule):
            raise ValueError(f"Invalid suffix: {rule!r}")


def check_manifest(manifest):
    rules = RULES.read_text(encoding="utf-8").splitlines()
    validate(rules)
    if manifest.get("network_allow") != rules:
        raise ValueError("Update network_allow from tlds.txt")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--check", action="store_true")
    action.add_argument("snapshot", nargs="?", type=Path)
    args = parser.parse_args()
    source = MANIFEST.read_text(encoding="utf-8")
    manifest = json.loads(source)
    if args.check:
        check_manifest(manifest)
        return
    if args.snapshot:
        lines = args.snapshot.read_text(encoding="utf-8-sig").splitlines()
        rules = ["*." + line.strip().lower() for line in lines if line.strip() and not line.startswith("#")]
    else:
        rules = RULES.read_text(encoding="utf-8").splitlines()
    validate(rules)
    start = source.index("[", source.index('"network_allow"'))
    _, length = json.JSONDecoder().raw_decode(source[start:])
    array = json.dumps(rules, indent=2).replace("\n", "\n  ")
    updated = source[:start] + array + source[start + length:]
    manifest["network_allow"] = rules
    if json.loads(updated) != manifest:
        raise ValueError("Unexpected manifest change")
    if args.snapshot:
        RULES.write_text("\n".join(rules) + "\n", encoding="utf-8")
    MANIFEST.write_text(updated, encoding="utf-8")


if __name__ == "__main__":
    main()

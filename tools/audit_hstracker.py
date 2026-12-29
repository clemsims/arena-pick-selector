#!/usr/bin/env python3
"""Audit static Arena-related markers in an installed HSTracker app bundle.

This inspects local bytes only. String markers are evidence of compiled
references, not proof that code paths execute or that a remote API is public.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import plistlib
import re
from pathlib import Path
from typing import Iterable


ARENA_TYPES = (
    "ArenaPickHelperViewModel",
    "ArenaCardPickApiResponse",
    "ArenaCardPickParams",
    "ArenaCardStats",
)

ARENA_ROUTES = (
    "/arena/arenasmith_status/",
    "/arena/card_packages_by_unique_card/",
    "/arena/card_pick/",
    "/arena/hero_pick/",
    "/arena/score_deck/",
)

_PRINTABLE = re.compile(rb"[\x20-\x7e]{4,}")


def printable_strings(data: bytes, min_length: int = 4) -> list[str]:
    """Return printable ASCII runs from a binary without external tools."""
    pattern = _PRINTABLE if min_length == 4 else re.compile(
        rb"[\x20-\x7e]{" + str(min_length).encode("ascii") + rb",}"
    )
    return [match.decode("ascii") for match in pattern.findall(data)]


def classify_strings(strings: Iterable[str]) -> dict[str, object]:
    """Classify known Arena signals found in executable string inventories."""
    haystack = "\n".join(strings)
    found_types = [name for name in ARENA_TYPES if name in haystack]
    found_routes = [route for route in ARENA_ROUTES if route in haystack]
    legacy_markers = [
        marker
        for marker in ("cardtier.json", "/data/arena/version.json")
        if marker in haystack
    ]
    return {
        "arenasmith_types": found_types,
        "arenasmith_routes": found_routes,
        "legacy_tierlist_markers": legacy_markers,
        "has_arenasmith_markers": bool(found_types or found_routes),
    }


def _bundle_details(target: Path) -> tuple[Path, dict[str, object]]:
    """Resolve an .app bundle to its main executable and safe metadata."""
    info_path = target / "Contents" / "Info.plist"
    with info_path.open("rb") as stream:
        info = plistlib.load(stream)
    executable_name = info.get("CFBundleExecutable")
    if not isinstance(executable_name, str) or not executable_name:
        raise ValueError(f"CFBundleExecutable is missing in {info_path}")
    executable = target / "Contents" / "MacOS" / executable_name
    if not executable.is_file():
        raise FileNotFoundError(f"Bundle executable not found: {executable}")

    cardtier = target / "Contents" / "Resources" / "Resources" / "cardtier.json"
    resource: dict[str, object] | None = None
    if cardtier.is_file():
        data = cardtier.read_bytes()
        try:
            parsed = json.loads(data)
            entry_count = len(parsed) if isinstance(parsed, list) else None
        except (UnicodeDecodeError, json.JSONDecodeError):
            entry_count = None
        resource = {
            "relative_path": "Contents/Resources/Resources/cardtier.json",
            "sha256": hashlib.sha256(data).hexdigest(),
            "bytes": len(data),
            "entry_count": entry_count,
        }

    metadata: dict[str, object] = {
        "bundle_id": info.get("CFBundleIdentifier"),
        "version": info.get("CFBundleShortVersionString"),
        "build": info.get("CFBundleVersion"),
        "cardtier_resource": resource,
    }
    return executable, metadata


def audit(target: Path) -> dict[str, object]:
    """Audit either a .app bundle or a single Mach-O executable."""
    target = target.expanduser().resolve()
    metadata: dict[str, object] = {"target": str(target)}
    executable = target
    if target.is_dir() and target.suffix == ".app":
        executable, bundle_metadata = _bundle_details(target)
        metadata["bundle"] = bundle_metadata
    elif not target.is_file():
        raise FileNotFoundError(target)

    binary = executable.read_bytes()
    strings = printable_strings(binary)
    metadata["executable"] = str(executable)
    metadata["executable_sha256"] = hashlib.sha256(binary).hexdigest()
    metadata["executable_bytes"] = len(binary)
    metadata["static_markers"] = classify_strings(strings)
    metadata["limitations"] = [
        "Static string presence does not prove runtime reachability or endpoint semantics.",
        "This audit does not authenticate to HSReplay or retrieve live ratings.",
        "Bundled card-tier JSON is reported as an artifact; its freshness is not inferred.",
    ]
    return metadata


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "target",
        nargs="?",
        default="/Applications/HSTracker.app",
        help="HSTracker .app bundle or executable (default: installed app)",
    )
    args = parser.parse_args()
    print(json.dumps(audit(Path(args.target)), indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

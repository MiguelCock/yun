#!/usr/bin/env python3
"""Enforce the C3 file-size budget with a ratchet baseline.

Files under src/ and test/ may not exceed the configured line limit unless they
are listed in scripts/file-size-baseline.json with their current budget. Split
PRs must lower or remove baseline entries; new files over the limit fail.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASELINE = ROOT / "scripts" / "file-size-baseline.json"
SCAN_DIRS = ("src", "test")
DEFAULT_LIMIT = 800
DEFAULT_REASON = "pending split (#573)"


def line_count(path: Path) -> int:
    return len(path.read_text(encoding="utf-8").splitlines())


def collect_files(root: Path) -> dict[str, int]:
    files: dict[str, int] = {}
    for scan_dir in SCAN_DIRS:
        base = root / scan_dir
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*.c3")):
            rel = path.relative_to(root).as_posix()
            files[rel] = line_count(path)
    return files


def load_baseline(path: Path) -> tuple[int, dict[str, dict]]:
    if not path.is_file():
        return DEFAULT_LIMIT, {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise SystemExit(f"file-size check: invalid baseline {path}: {exc}")
    if not isinstance(data, dict):
        raise SystemExit(f"file-size check: baseline root must be an object: {path}")
    limit = data.get("limit", DEFAULT_LIMIT)
    if not isinstance(limit, int) or limit <= 0:
        raise SystemExit(f"file-size check: baseline limit must be a positive integer")
    files = data.get("files", {})
    if not isinstance(files, dict):
        raise SystemExit(f"file-size check: baseline files must be an object")
    for rel, entry in files.items():
        if not isinstance(entry, dict):
            raise SystemExit(f"file-size check: baseline entry {rel} must be an object")
        max_lines = entry.get("max_lines")
        if not isinstance(max_lines, int) or max_lines <= 0:
            raise SystemExit(f"file-size check: baseline entry {rel} needs max_lines")
    return limit, files


def update_baseline(root: Path, path: Path, files: dict[str, int], limit: int) -> int:
    old: dict[str, dict] = {}
    if path.is_file():
        _, old = load_baseline(path)
    entries: dict[str, dict] = {}
    for rel, count in sorted(files.items()):
        if count <= limit:
            continue
        reason = old.get(rel, {}).get("reason", DEFAULT_REASON)
        entries[rel] = {"max_lines": count, "reason": reason}
    payload = {"version": 1, "limit": limit, "files": entries}
    path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"file-size baseline updated: {len(entries)} files over {limit} lines -> {path}")
    return 0


def check(root: Path, path: Path, files: dict[str, int], limit: int) -> int:
    _, entries = load_baseline(path)
    errors: list[str] = []
    for rel, count in sorted(files.items()):
        entry = entries.get(rel)
        if entry is None:
            if count > limit:
                errors.append(
                    f"{rel}: {count} lines exceeds the {limit}-line limit; "
                    "split it into cohesive same-module files"
                )
            continue
        budget = int(entry["max_lines"])
        if budget <= limit:
            errors.append(f"{rel}: baseline budget {budget} must be > {limit}")
        if count > budget:
            errors.append(
                f"{rel}: {count} lines exceeds its baseline budget {budget} "
                f"(+{count - budget}); split instead of growing it"
            )
        elif count <= limit:
            errors.append(
                f"{rel}: {count} lines is now within the {limit}-line limit; "
                "remove it from the baseline with --update"
            )
        elif count < budget:
            errors.append(
                f"{rel}: {count} lines shrank below baseline budget {budget}; "
                "ratchet the baseline down with --update"
            )
    for rel in sorted(entries):
        if rel not in files:
            errors.append(f"{rel}: stale baseline entry (file no longer exists)")
    if errors:
        for error in errors:
            print(f"file-size check: ERROR: {error}", file=sys.stderr)
        print(
            "file-size check: split oversized files or run "
            "`python3 scripts/check-file-sizes.py --update` after intentional changes",
            file=sys.stderr,
        )
        return 1
    print(
        f"file-size check passed: {len(files)} C3 files scanned, "
        f"{len(entries)} baselined (> {limit} lines)"
    )
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=ROOT,
        help="repository root to scan (default: this repository)",
    )
    parser.add_argument(
        "--baseline",
        type=Path,
        default=None,
        help="baseline JSON path (default: <root>/scripts/file-size-baseline.json)",
    )
    parser.add_argument(
        "--update",
        action="store_true",
        help="rewrite the baseline from the current tree",
    )
    args = parser.parse_args()
    root = args.root.resolve()
    baseline = args.baseline.resolve() if args.baseline else root / "scripts" / "file-size-baseline.json"
    limit, _ = load_baseline(baseline) if not args.update else (DEFAULT_LIMIT, {})
    files = collect_files(root)
    if args.update:
        return update_baseline(root, baseline, files, limit)
    return check(root, baseline, files, limit)


if __name__ == "__main__":
    raise SystemExit(main())

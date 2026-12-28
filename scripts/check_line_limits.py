#!/usr/bin/env python3
"""Fail when a handwritten Go or Dart source file exceeds 1000 lines."""

from __future__ import annotations

import pathlib
import sys

LIMIT = 1000
ROOTS = ("backend", "app")
SKIP_PARTS = {
    ".dart_tool",
    ".git",
    ".gradle",
    ".kotlin",
    "build",
    "reference",
    "third_party",
    "vendor",
}
SKIP_SUFFIXES = (
    ".g.dart",
    ".freezed.dart",
    ".mocks.dart",
    ".pb.go",
    "_generated.go",
)


def main() -> int:
    repo = pathlib.Path(__file__).resolve().parent.parent
    violations: list[str] = []
    checked = 0
    for root_name in ROOTS:
        root = repo / root_name
        if not root.exists():
            continue
        for path in root.rglob("*"):
            if path.suffix not in {".go", ".dart"} or not path.is_file():
                continue
            if any(part in SKIP_PARTS for part in path.parts):
                continue
            if path.name.startswith("GeneratedPluginRegistrant"):
                continue
            if any(path.name.endswith(suffix) for suffix in SKIP_SUFFIXES):
                continue
            checked += 1
            with path.open("r", encoding="utf-8", errors="replace") as handle:
                lines = sum(1 for _ in handle)
            if lines > LIMIT:
                violations.append(f"{path.relative_to(repo)}: {lines} lines")
    if violations:
        print("Files over the 1000-line limit:")
        for violation in violations:
            print(f"  {violation}")
        return 1
    print(f"Line limit check passed ({checked} files).")
    return 0


if __name__ == "__main__":
    sys.exit(main())

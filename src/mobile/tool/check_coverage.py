"""Enforce measured Flutter coverage floors for the mobile app and state layer."""

from __future__ import annotations

from pathlib import Path
import sys


LCOV_PATH = Path("coverage/lcov.info")
TOTAL_MINIMUM = 80.0
STATE_MINIMUM = 80.0
CRITICAL_FILE_MINIMUMS = {
    "lib/state/session_controller.dart": 50.0,
    "lib/state/workspace_controller.dart": 75.0,
    "lib/ui/screens/unsupported_role_screen.dart": 80.0,
}


def read_lcov(path: Path) -> dict[str, tuple[int, int]]:
    files: dict[str, tuple[int, int]] = {}
    source: str | None = None
    found = hit = 0

    def save_current() -> None:
        if source is not None:
            files[source.replace("\\", "/")] = (hit, found)

    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("SF:"):
            save_current()
            source = line[3:]
            found = hit = 0
        elif line.startswith("LF:"):
            found = int(line[3:])
        elif line.startswith("LH:"):
            hit = int(line[3:])
    save_current()
    return files


def percentage(hit: int, found: int) -> float:
    return (100.0 * hit / found) if found else 0.0


def main() -> int:
    if not LCOV_PATH.is_file():
        print(f"Coverage report not found: {LCOV_PATH}", file=sys.stderr)
        return 1

    files = read_lcov(LCOV_PATH)
    dart_files = {
        source: counts for source, counts in files.items() if source.startswith("lib/")
    }
    total_hit = sum(hit for hit, _ in dart_files.values())
    total_found = sum(found for _, found in dart_files.values())
    total = percentage(total_hit, total_found)
    print(f"Flutter app line coverage: {total:.2f}% (minimum {TOTAL_MINIMUM:.0f}%)")
    failures = total < TOTAL_MINIMUM

    state_files = {
        source: counts
        for source, counts in dart_files.items()
        if source.startswith("lib/state/")
    }
    state_hit = sum(hit for hit, _ in state_files.values())
    state_found = sum(found for _, found in state_files.values())
    state = percentage(state_hit, state_found)
    print(f"Flutter state-layer line coverage: {state:.2f}% (minimum {STATE_MINIMUM:.0f}%)")
    failures |= state < STATE_MINIMUM

    for required_file, minimum in CRITICAL_FILE_MINIMUMS.items():
        counts = dart_files.get(required_file)
        if counts is None:
            print(f"Required coverage source is missing: {required_file}", file=sys.stderr)
            failures = True
            continue
        measured = percentage(*counts)
        print(f"{required_file}: {measured:.2f}% (minimum {minimum:.0f}%)")
        failures |= measured < minimum

    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())

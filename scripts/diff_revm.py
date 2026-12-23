#!/usr/bin/env python3
"""Compare official state tests using zig-evm and revme, one file at a time."""

import argparse
import json
import subprocess
import sys
from collections import Counter
from collections.abc import Iterator
from pathlib import Path

Key = tuple[str, str, int, int, int]
Results = dict[Key, dict]


def parse(output: str) -> Results:
    rows = {}
    for line in output.splitlines():
        if not line.lstrip().startswith("{"):
            continue  # revme prints progress and a summary alongside JSON
        obj = json.loads(line)
        name = obj.get("name") or obj.get("test")
        logs = obj.get("logsHash") or obj.get("postLogsHash") or obj.get("logsRoot")
        if not name or not logs or type(obj.get("pass")) is not bool:
            raise ValueError(f"incomplete outcome: {line}")
        key = (obj["fork"].upper(), name, *(int(obj.get(i, 0)) for i in "dgv"))
        if key in rows:
            raise ValueError(f"duplicate outcome: {key}")
        rows[key] = {
            "pass": obj["pass"],
            "stateRoot": obj["stateRoot"].lower(),
            "gasUsed": int(str(obj["gasUsed"]), 0),
            "logsHash": logs.lower(),
        }
    if not rows:
        raise ValueError("no JSON outcomes")
    return rows


def run(command: list[str]) -> Results:
    proc = subprocess.run(command, check=False, capture_output=True, text=True)
    output = proc.stdout + "\n" + proc.stderr
    try:
        if proc.returncode not in (0, 1):
            raise ValueError(f"exit {proc.returncode}")
        # v120 silently skips some expected exceptions before EVM execution.
        if (
            command[1] == "statetest"
            and proc.returncode == 0
            and "All tests passed!" in output
            and "{" not in output
        ):
            return {}
        rows = parse(output)
        if proc.returncode and all(row["pass"] for row in rows.values()):
            raise ValueError("runner failed without a failing case")
        return rows
    except (ValueError, KeyError, AttributeError, TypeError) as exc:
        raise ValueError(f"{command[0]}: {exc} ({output.strip()[-250:]})") from exc


def compare(zig: Results, revm: Results) -> Iterator[tuple[Key, list[str]]]:
    for key in sorted(zig.keys() | revm.keys()):
        if key not in zig:
            yield key, ["missing zig-evm"]
        elif key not in revm:
            yield key, ["missing revme"]
        else:
            yield key, [k for k, v in zig[key].items() if v != revm[key][k]]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fixtures", type=Path)
    parser.add_argument("--zigevm", default="zig-out/bin/state-test")
    parser.add_argument("--revme", default="revme")
    args = parser.parse_args()
    files = sorted(args.fixtures.rglob("*.json"))
    if not files:
        parser.error(f"no JSON fixtures under {args.fixtures}")
    missing = Counter()
    totals = Counter()
    mismatches = Counter()
    differences = []
    errors = 0
    for path in files:
        try:
            zig = run([args.zigevm, "--json-outcome", str(path)])
            revm = run([args.revme, "statetest", "--json-outcome", str(path)])
        except OSError as exc:
            parser.error(str(exc))
        except ValueError as exc:
            print(f"{path}: {exc}", file=sys.stderr)
            errors += 1
            continue
        for key, fields in compare(zig, revm):
            fork, name, d, g, v = key
            if key not in zig or key not in revm:
                missing[fork] += 1
            else:
                totals[fork] += 1
                mismatches[fork] += bool(fields)
            if fields:
                differences.append(
                    (
                        fork,
                        path.parent.name,
                        str(path.relative_to(args.fixtures)),
                        name,
                        f"{d}/{g}/{v}",
                        ", ".join(fields),
                    )
                )

    print("Fork | Opcode category | File | Test | d/g/v | Disagreements")
    for row in sorted(differences):
        print(" | ".join(row))
    print("\nFork | Paired | Disagreements | Missing")
    for fork in sorted(totals.keys() | missing.keys()):
        print(f"{fork} | {totals[fork]} | {mismatches[fork]} | {missing[fork]}")
    if errors:
        print(
            f"{errors} fixture file(s) excluded due to runner errors", file=sys.stderr
        )
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())

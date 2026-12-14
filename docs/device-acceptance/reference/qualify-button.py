"""Run at the checkout root after macOS CI and a fresh counter measurement."""
import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile


def run(command, expected=None):
    result = subprocess.run([sys.executable, *command], capture_output=True, text=True)
    if expected:
        if result.returncode != 1 or expected not in result.stderr:
            raise RuntimeError(f"expected {expected}, got exit={result.returncode} {result.stderr}")
        print("rejected exit=1", result.stderr.strip())
    else:
        result.check_returncode()
        print(result.stdout.strip())


def replay(directory, root, name):
    host = Path("_build/hosts", name)
    c11 = host / "roundtrip.txt"
    ios = host / "ios.txt"
    checker = ["scripts/check-platform-replay.py"]
    run([*checker, c11, ios, root])
    raw = ios.read_text().splitlines()
    step = next(line for line in raw if " step=2 " in line)
    for change, expected in [
        (None, "wrong journey length"),
        (step.replace(",256,", ",257,"), "platform journey counters"),
        (step.replace("step=2", "step=6"), "platform journey disagreement"),
        (step + "\n" + step, "wrong journey length"),
    ]:
        target = directory / "bad.txt"
        changed = [change if line == step else line for line in raw]
        target.write_text("\n".join(r for r in changed if r))
        run([*checker, c11, target, root], expected)
    records = c11.read_text().replace(" 176 ", " 177 ", 1)
    target.write_text(records)
    run([*checker, target, ios, root], "archive journey disagreement")
    run([*checker, c11, ios, root])


def qualify(directory, path, revision):
    command = ["scripts/button-benchmark.py", "check", "ios", "simulator", "A1", "--revision", revision]
    run([*command, path])
    samples = [json.loads(line) for line in path.read_text().splitlines()]
    for label, transform, expected in [
        ("missing", lambda rows: rows.pop(4), "expected 44 samples"),
        ("unknown", lambda rows: rows[4].update(another=1), "unknown fields"),
        ("wrong revision", lambda rows: rows[4].update(revision="0"*40), "wrong version or target"),
        ("wrong screen", lambda rows: rows[5].update(hz=rows[4]["hz"]+1), "changed conditions"),
        ("wrong variant", lambda rows: rows[5].update(variant="unknown"), "wrong run order"),
        ("double commit", lambda rows: rows[4]["stats"].__setitem__(10,3), "unexpected bridge counts"),
        ("wrong bytes", lambda rows: rows[4]["stats"].__setitem__(9,257), "unexpected bridge counts"),
        ("wrong action", lambda rows: rows[5].update(end="2"), "wrong visible transition"),
        ("retained", lambda rows: rows[-1].update(refs=1), "draw or release"),
        ("missing display", lambda rows: rows[1].update(frames=[]), "missing or invalid frame data"),
        ("unknown round", lambda rows: rows[-1].update(round=9), "wrong run order"),
    ]:
        altered = copy.deepcopy(samples)
        transform(altered)
        target = directory / "bad.jsonl"
        target.write_text("".join(json.dumps(r)+"\n" for r in altered))
        print(label, end=" ")
        run([*command, target], expected)
    run([*command, path])


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(dir="_build") as scratch:
        out = Path(scratch)
        replay(out, "1", "counter")
        replay(out, "2", "pairs")
        qualify(out, Path(sys.argv[1]), sys.argv[2])

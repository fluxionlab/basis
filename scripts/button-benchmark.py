"""Collect and recompute the fixed Q-10 counter cohort. Run at repository root."""
import argparse
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def record(pairs):
    result = dict(pairs)
    require(len(result) == len(pairs), "duplicate field")
    return result


def collect(args):
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    require(not subprocess.check_output(["git", "status", "--porcelain", "--", "src", "scripts",
                                         "platforms", "moon.mod", "moon.work"]), "commit sources first")
    if args.platform == "ios":
        require(bool(os.environ.get("BASIS_BENCH_DEVICE")) == (args.kind == "device"), "check iOS target")
    command = (["bash", "scripts/benchmark-ios.sh"] if args.platform == "ios"
               else [sys.executable, "scripts/benchmark-android.py", args.kind])
    with args.file.open("x") as out:
        # Retain partial cohorts. Never append a rerun to another measurement.
        with subprocess.Popen(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as proc:
            for line in proc.stdout:
                if line.startswith("BENCH "):
                    _, index, data = line.split(" ", 2)
                    row = json.loads(data, object_pairs_hook=record)
                    row.update(index=int(index), revision=revision, scene="counter", unit=args.unit)
                    print(json.dumps(row, sort_keys=True, separators=(",", ":")), file=out, flush=True)
                elif "error:" in line:
                    print("Build or test diagnostic. Inspect the local tool output.", file=sys.stderr)
            require(proc.wait() == 0, "platform command failed")
    return revision


def positive(x):
    return type(x) is int and x > 0


def inspect(row, index, variant, round_no, args, revision):
    time_keys = {"mount_us", "queue_us", "update_us", "paint_us", "release_us", "input_us"}
    if round_no == 1:
        time_keys.update({"ready_us", "cold_us"})
    required = time_keys | {"revision", "scene", "platform", "variant", "unit", "index", "round",
                           "start", "end", "hz", "mode", "kind", "system", "size", "peak_rss",
                           "heap", "refs", "release_rss", "frames", "draws", "measures", "layouts"}
    if variant == "basis":
        required.add("stats")
    if args.platform == "android":
        required.add("java_heap")
        if variant == "basis":
            required.add("paragraphs")
    require(set(row) == required, f"missing or unknown fields: {set(row) ^ required}")
    require((row["revision"], row["platform"], row["unit"], row["kind"], row["scene"]) ==
            (revision, args.platform, args.unit, args.kind, "counter"), "wrong version or target")
    require(type(row["index"]) is int and type(row["round"]) is int and
            (row["index"], row["variant"], row["round"]) == (index, variant, round_no), "wrong run order")
    require(row["mode"] == ("Release" if args.platform == "ios" else "debug"), "wrong mode")
    require(type(row["system"]) is str and re.fullmatch(r"\d+(?:\.\d+)*", row["system"]), "unknown system")
    require(type(row["size"]) is list and len(row["size"]) == 3 and all(
        type(v) in (int, float) and math.isfinite(v) and v > 0 for v in [row["hz"], *row["size"]]), "display")
    require((row["start"], row["end"]) == ("0", "1"), "wrong visible transition")
    require(all(type(row[key]) is int and row[key] >= 0 for key in time_keys), "invalid duration")
    require(all(row[k] > 0 for k in time_keys - {"queue_us"}), "empty duration")
    if round_no == 1:
        require(row["cold_us"] + row["mount_us"] <= row["ready_us"] + 1, "impossible launch timing")
    require(abs(row["input_us"] - sum(row[k] for k in ("queue_us", "update_us", "paint_us"))) <= 2,
            "input phases disagree")
    require(all(positive(row[k]) for k in required & {"layouts", "measures", "heap", "peak_rss",
                                                     "draws", "java_heap"}), "invalid resource count")
    require(row["draws"] >= 2 and type(row["refs"]) is int and row["refs"] == 0, "draw or release")
    if variant == "basis":
        stats = row["stats"]
        require(type(stats) is list and len(stats) == 17 and all(type(n) is int for n in stats)
                and stats[7] in (3, 4) and stats ==
                [1,1,2,1,2,1,7,stats[7],4,256,2,7,2,3,3,0,0], "unexpected bridge counts")
        require(row.get("paragraphs", row["measures"]) == 2, "wrong paragraph count")
    memory = row["release_rss"]
    require(type(memory) is list and len(memory) == 2 and all(positive(m) for m in memory)
            and max(memory) <= row["peak_rss"], "inconsistent RSS")
    require(type(row["frames"]) is list and row["frames"] and all(
        type(frame) is list and len(frame) == 2 and all(positive(n) for n in frame)
        for frame in row["frames"]), "missing or invalid frame data")
    return (row["system"], row["mode"], row["size"], row["hz"])


def report(rows, variant):
    selected = [r for r in rows if r["variant"] == variant]
    measured = [r for r in selected if 1 <= r["index"] <= 10]
    repeated = [r for r in selected if r["index"] == 11]
    frames = [f for r in measured for f in r["frames"]]
    late = sum(2*span > 3*budget for span, budget in frames)
    print(variant, "warmup=2 formal=10 remount=10")
    for field in sorted(k for k in measured[0] if k.endswith("_us")):
        values = sorted(r[field] for r in measured)
        print(field, "p50/p95/p99", *(values[math.ceil(p*len(values))-1] for p in (.5,.95,.99)))
    print("late/total", f"{late}/{len(frames)}", f"{late/len(frames):.2%}")
    print("peak_rss", max(r["peak_rss"] for r in measured),
          "max_release_rss", max(max(r["release_rss"]) for r in measured),
          "max_release_us", max(r["release_us"] for r in measured))
    print("measures/layouts/draws", *(sum(r[k] for r in measured) for k in ("measures","layouts","draws")))
    if variant == "basis":
        print("commands/bytes/commits", *(sum(r["stats"][i] for r in measured) for i in (8,9,10)))
    for field in ("heap", "refs", "java_heap"):
        if field in repeated[0]:
            values = [r[field] for r in repeated]
            print(field, *values)
            require(not all(a < b for a,b in zip(values, values[1:])), "investigate sustained growth")


def verify(args, revision):
    require(re.fullmatch("[0-9a-f]{40}", revision), "expected exact revision")
    rows = [json.loads(line, object_pairs_hook=record) for line in args.file.read_text().splitlines()]
    expected = [(index, "basis" if (index + second) % 2 else "native", number)
                for index in range(-1,12) for second in range(2)
                for number in range(1,11 if index == 11 else 2)]
    require(len(rows) == len(expected), f"expected {len(expected)} samples, found {len(rows)}")
    conditions = None
    for n, (row, key) in enumerate(zip(rows, expected), 1):
        try:
            actual = inspect(row, *key, args, revision)
            if conditions is None:
                conditions = actual
            require(conditions == actual, "changed conditions")
        except ValueError as error:
            raise ValueError(f"row {n}: {error}") from error
    print(revision, args.unit, args.platform, args.kind, *conditions)
    for variant in ("basis", "native"):
        report(rows, variant)
    print("counter pairs=1 samples=44 failed=0 unknown=0")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("collect","check"))
    parser.add_argument("platform", choices=("ios","android"))
    parser.add_argument("kind", choices=("simulator","device"))
    parser.add_argument("unit", help="anonymous alias, e.g. A1")
    parser.add_argument("file", type=Path)
    parser.add_argument("--revision")
    args = parser.parse_args()
    try:
        require(re.fullmatch("[A-Z][0-9]", args.unit), "expected anonymous unit alias")
        require((args.action == "check") == bool(args.revision), "only check requires --revision")
        verify(args, args.revision or collect(args))
    except (OSError, KeyError, TypeError, ValueError) as error:
        sys.exit(f"Invalid cohort: {error}")

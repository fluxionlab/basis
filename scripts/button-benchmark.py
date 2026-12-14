"""Collect and recompute the fixed Q-10 cohorts. Run at repository root."""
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
    command.append(args.scene)
    with args.file.open("x") as out:
        # Retain partial cohorts. Never append a rerun to another measurement.
        with subprocess.Popen(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as proc:
            for line in proc.stdout:
                if line.startswith("BENCH "):
                    _, index, data = line.split(" ", 2)
                    row = json.loads(data, object_pairs_hook=record)
                    row.update(index=int(index), revision=revision, scene=args.scene, unit=args.unit)
                    print(json.dumps(row, sort_keys=True, separators=(",", ":")), file=out, flush=True)
                elif "error:" in line:
                    print("Build or test diagnostic. Inspect the local tool output.", file=sys.stderr)
            require(proc.wait() == 0, "platform command failed")
    return revision


def positive(x):
    return type(x) is int and x > 0


def article(row, platform, variant):
    require(row["start"] == "行3·5" and all(row[k] == "行3·57" for k in ("edited", "excerpt", "restored", "end")),
            "wrong visible transition")
    require(type(row["capable"]) is bool and type(row["dark"]) is bool and
            ((platform == "ios" and isinstance(row["font"], str) and row["font"].startswith("UICTContentSize"))
             or (platform == "android" and type(row["font"]) in (int, float)
                 and math.isfinite(row["font"]) and row["font"] > 0)), "unknown system conditions")
    for key, expected in (("rows",32), ("opens",1), ("attempts",2), ("closes",1), ("caret",5),
                          ("feedback",int(row["capable"]))):
        require(type(row[key]) is int and row[key] == expected, f"wrong {key}")
    for key, low, high in (("cancel_peak", .4, .5), ("commit_peak", .7, .86)):
        require(type(row[key]) in (int, float) and low <= row[key] <= high, "wrong edge excursion")
    if variant == "native":
        return
    stats = row["stats"]
    # basis_stat returns signed 32-bit values. Only the two detached page
    # scope fields (51, 52) have negative values in this final snapshot.
    require(positive(row["paragraphs"]) and type(stats) is list and len(stats) == 55
            and all(type(n) is int for n in stats) and all(0 <= n < 2**31 for n in stats[:51])
            and stats[0] == 1 and stats[15:17] == [0,0]
            and stats[22:24] == [0,0] and stats[28] == 0 and stats[33] == 0 and stats[34] >= row["rows"]
            and stats[17] - stats[29] == stats[21] and stats[43] == 1 and stats[46] == 0
            and stats[48:] == [1,1,1,-1,-1,0,0], "unexpected article counters")
    previous = [0,0,0]
    require(type(row["batches"]) is list and row["batches"], "missing flush samples")
    for values in row["batches"]:
        require(type(values) is list and len(values) == 3 and all(positive(n) for n in values), "bad flush sample")
        commands, size, commits = [a-b for a,b in zip(values, previous)]
        # editor_decode bounds each frame to 2 * EDITOR_ROWS + 6 commands.
        # The largest command is a value with EDITOR_UNITS UTF-16 units.
        require((commits == 0 and size == commands == 0) or
                (commits == 1 and 1 <= commands <= 2*64 + 6 and size % 8 == 0
                 and 32 + 8*commands <= size <= 32 + (40 + 2*256)*commands), "invalid flush delta")
        previous = values
    require(previous == stats[8:11], "flush totals disagree")


def canvas(row, platform, variant):
    def position(key, expected):
        value = row[key]
        if platform == "ios":
            return value == str(expected)
        return isinstance(value, str) and re.fullmatch("[1-9][0-9]{1,2}", value) and abs(int(value)-expected) <= 2

    require(row["start"] == row["q"] == "80" and position("turn",128) and position("end",80),
            "wrong marker trajectory")
    require(type(row["scroll"]) is int and row["scroll"] == 0 and type(row["ups"]) is int and row["ups"] == 2
            and positive(row["outbound_moves"]) and positive(row["return_moves"]), "wrong gesture")
    require(positive(row["draws"]) and row["draws"] >= 3 and len(row["frames"]) >= 2,
            "missing chart presentations")
    width, _, density = row["size"]
    scale = 1 if platform == "ios" else density
    left = width/2 - 128*scale
    expected = (left, 48*scale, 256*scale, 160*scale)
    require(left >= 0 and type(row["chart"]) is list and len(row["chart"]) == 4
            and all(type(x) in (int,float) and abs(x-y) <= 1 / (density if platform == "ios" else 1)
                    for x,y in zip(row["chart"], expected)), "wrong chart geometry")
    if variant == "native":
        return
    moves = row["outbound_moves"] + row["return_moves"]
    batches = row["batches"]
    require(type(batches) is list and batches and batches[0] == [3,1176,1], "wrong initial surfaces")
    previous = [0,0,0]
    for i, values in enumerate(batches):
        require(type(values) is list and len(values) == 3 and all(positive(n) for n in values),
                "bad canvas flush sample")
        if i:
            # P moved. One chart plus the 48-byte caption binding. The old
            # and new marker bounds form either one or two damage rectangles.
            delta = tuple(a-b for a,b in zip(values, previous))
            require(delta in ((0,0,0), (1,568,1), (1,600,1)), "invalid canvas flush delta")
        previous = values
    require(positive(row["paragraphs"]) and row["paragraphs"] == 1 and previous[2] == row["draws"]
            and previous[2] <= moves+1, "wrong chart workload")
    stats = row["stats"]
    # basis.h and canvas.h. There is one initial caption input. P is the
    # only captured marker and the board remains empty for this whole run.
    require(type(stats) is list and all(type(n) is int and -1 <= n < 2**31 for n in stats)
            and stats == [1, moves+5, 0,0,1,0,4,4, *previous, 24,0,0,4,0,0, moves+4,
                          0,0,13,9,0,int(row["end"]),2,moves,2,0,1,2,2,80,0,-1,-1,-1,-1,0],
            "unexpected canvas counters")


def inspect(row, index, variant, round_no, args, revision):
    time_keys = {"mount_us", "queue_us", "update_us", "paint_us", "release_us", "input_us"}
    if round_no == 1:
        time_keys.update({"ready_us", "cold_us"})
    if args.scene == "article":
        time_keys.update({"edit_us", "cancel_us", "commit_us"})
    if args.scene == "canvas":
        time_keys.update({"outbound_us", "return_us"})
    required = time_keys | {"revision", "scene", "platform", "variant", "unit", "index", "round",
                           "start", "end", "hz", "mode", "kind", "system", "size", "peak_rss",
                           "heap", "refs", "release_rss", "frames", "draws", "measures", "layouts"}
    if variant == "basis":
        required.add("stats")
    if args.scene == "article":
        required.update({"rows", "edited", "excerpt", "restored", "caret", "opens", "attempts", "closes",
                         "cancel_peak", "commit_peak", "capable", "feedback", "font", "dark"})
        if variant == "basis":
            required.update({"paragraphs", "batches"})
    if args.scene == "canvas":
        required.update({"chart", "turn", "q", "ups", "scroll", "outbound_moves", "return_moves"})
        if variant == "basis":
            required.update({"paragraphs", "batches"})
    if args.platform == "android":
        required.add("java_heap")
        if variant == "basis":
            required.add("paragraphs")
    require(set(row) == required, f"missing or unknown fields: {set(row) ^ required}")
    require((row["revision"], row["platform"], row["unit"], row["kind"], row["scene"]) ==
            (revision, args.platform, args.unit, args.kind, args.scene), "wrong version or target")
    require(type(row["index"]) is int and type(row["round"]) is int and
            (row["index"], row["variant"], row["round"]) == (index, variant, round_no), "wrong run order")
    require(row["mode"] == ("Release" if args.platform == "ios" else "debug"), "wrong mode")
    require(type(row["system"]) is str and re.fullmatch(r"\d+(?:\.\d+)*", row["system"]), "unknown system")
    require(type(row["size"]) is list and len(row["size"]) == 3 and all(
        type(v) in (int, float) and math.isfinite(v) and v > 0 for v in [row["hz"], *row["size"]]), "display")
    if args.scene == "counter":
        require((row["start"], row["end"]) == ("0", "1"), "wrong visible transition")
    elif args.scene == "article":
        article(row, args.platform, variant)
    else:
        canvas(row, args.platform, variant)
    require(all(type(row[key]) is int and row[key] >= 0 for key in time_keys), "invalid duration")
    require(all(row[k] > 0 for k in time_keys - {"queue_us"}), "empty duration")
    if round_no == 1:
        require(row["cold_us"] + row["mount_us"] <= row["ready_us"] + 1, "impossible launch timing")
    require(abs(row["input_us"] - sum(row[k] for k in ("queue_us", "update_us", "paint_us"))) <= 2,
            "input phases disagree")
    require(all(positive(row[k]) for k in required & {"layouts", "heap", "peak_rss",
                                                     "draws", "java_heap"}), "invalid resource count")
    require(positive(row["measures"]) or (args.scene in ("article", "canvas") and args.platform == "ios"
            and type(row["measures"]) is int and row["measures"] == 0), "invalid measure count")
    require(type(row["refs"]) is int and row["refs"] == 0, "draw or release")
    if args.scene == "counter":
        require(row["draws"] >= 2, "draw or release")
    if variant == "basis" and args.scene == "counter":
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
    if args.platform == "ios":
        require(all(budget + 1 >= 1e6 / row["hz"] for _, budget in row["frames"]),
                "budget below minimum display interval")
    conditions = (row["system"], row["mode"], row["size"], row["hz"])
    if args.scene == "article":
        conditions += (row["font"], row["dark"], row["capable"])
    if args.scene == "canvas":
        require(row["input_us"] <= row["outbound_us"], "drag timing")
        conditions += (row["chart"],)
    return conditions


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
    print(args.scene, "pairs=1 samples=44 failed=0 unknown=0")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("collect","check"))
    parser.add_argument("platform", choices=("ios","android"))
    parser.add_argument("kind", choices=("simulator","device"))
    parser.add_argument("unit", help="anonymous alias, e.g. A1")
    parser.add_argument("file", type=Path)
    parser.add_argument("--scene", choices=("counter", "article", "canvas"), default="counter")
    parser.add_argument("--revision")
    args = parser.parse_args()
    try:
        require(re.fullmatch("[A-Z][0-9]", args.unit), "expected anonymous unit alias")
        require((args.action == "check") == bool(args.revision), "only check requires --revision")
        verify(args, args.revision or collect(args))
    except (OSError, KeyError, TypeError, ValueError) as error:
        sys.exit(f"Invalid cohort: {error}")

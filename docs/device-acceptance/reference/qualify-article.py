"""Perturb one observation at a time. Run after stage-two.py and iOS capture."""
from copy import deepcopy
import json
from pathlib import Path
import subprocess
import sys
import tempfile


def run(command, why=None):
    result = subprocess.run([sys.executable, *command], capture_output=True, text=True)
    if why is None:
        result.check_returncode()
    elif result.returncode != 1 or why not in result.stderr or 'Traceback' in result.stderr:
        sys.exit(f"expected rejection {why}, got {result.returncode} {result.stderr}")
    else:
        print("rejected exit=1", why)


def ordered(log, scratch):
    """Break one accepted-base observation on one backend at a time."""
    source = log.read_text()
    check = [Path(__file__).with_name("stage-two.py"), scratch, scratch.parent / "records"]
    for stage, target in enumerate(("native", "js", "wasm-gc"), 4):
        start = source.index(f"==> [{stage}/7]")
        stop = source.index(f"==> [{stage+1}/7]")
        segment = source[start:stop]
        before = "E1 path=0 step=3 action=3 keys=66,65,67 shown=65,66,67 base=1"
        if segment.count(before) != 1:
            sys.exit("missing E1 refusal")
        changed = segment.replace(before, before[:-1] + "2")
        scratch.write_text(source[:start] + changed + source[stop:])
        run(check, f"mismatched {target} and C11 E1")
    scratch.write_text(source)
    run(check)
    print("K1 backend mismatches rejected=3 restored=pass")


def replay(directory, scratch):
    for root, checker, args, prefix, old, new, message in [
        ("editor", "check-editor-platform", [directory / "editor-c11.txt"],
         "BasisEditor E1 path=0 step=3 ", "base=1", "base=2", "platform disagreement"),
        ("editor", "check-editor-handover", [], "Handover path=0 ", "mark=0,2", "mark=-1,-1", "wrong handover"),
        ("editor", "check-editor-coverage", ["--ios"], "BasisWindow mode=2 scale=2 W4Head n=10000 step=3 ",
         "offset=240", "offset=241", "Editor passed=0"),
        ("editor", "check-adaptive", ["ios"], "Adaptive A5 step=8 ", "anchor=146", "anchor=98", "wrong A5 frame"),
        ("editor", "check-adaptive", ["ios"], "Adaptive A6 step=74 ", "clean=1", "clean=0", "wrong A6 exit"),
        ("editor", "check-code-entry", ["ios"], "Code F step=2 ", "tag=2", "tag=1", "Code mismatch"),
        ("editor", "passkey-journey", ["check"], "Passkey path=14 step=7 op=oldAccept ",
         "counts=222101C", "counts=222100CS", "Passkey mismatch"),
        ("article", "check-navigation", ["ios"], "N1 frame cap=0 step=7 ",
         "page=1,0,0,0,4", "page=0,0,0,0,0", "wrong presentation"),
        ("article", "check-navigation", ["ios"], "N1 frame cap=1 step=7 ",
         "feedback=0", "feedback=1", "wrong presentation"),
        ("article", "check-navigation", ["ios"], "N4 exit cap=0 ",
         "clean=1", "clean=0", "navigation passed=0"),
    ]:
        target = directory / (root + "-ios.txt")
        command = ["scripts/" + checker + ".py", *args]
        run([*command, target])
        logs = target.read_text().splitlines()
        pos = next(i for i, line in enumerate(logs) if line.startswith(prefix))
        if old not in logs[pos]:
            sys.exit(f"Missing observation at {prefix}")
        logs[pos] = logs[pos].replace(old, new, 1)
        scratch.write_text("\n".join(logs) + "\n")
        print(prefix, end="")
        run([*command, scratch], message)
        run([*command, target])


def qualify(path, revision, scratch):
    command = ["scripts/button-benchmark.py", "check", "ios", "simulator", "A1", "--scene", "article",
               "--revision", revision]
    run([*command, path])
    data = [json.loads(line) for line in path.read_text().splitlines()]
    cases = [
        ("missing", lambda r: r.pop(0), "expected 44 samples"),
        ("duplicate", lambda r: r.append(r[0]), "expected 44 samples"),
        ("wrong order", lambda r: r.insert(0, r.pop(3)), "wrong run order"),
        ("unknown", lambda r: r[2].update(extra=True), "unknown fields"),
        ("wrong version", lambda r: r[0].update(revision="0"*40), "wrong version or target"),
        ("wrong scene", lambda r: r[3].update(scene="counter"), "wrong version or target"),
        ("font", lambda r: r[1].update(font=r[1]["font"] + "L"), "changed conditions"),
        ("appearance", lambda r: r[4].update(dark=not r[4]["dark"]), "changed conditions"),
        ("extra submit", lambda r: r[4]["batches"][-1].__setitem__(2, 9999), "invalid flush delta"),
        ("header only", lambda r: r[4]["batches"][0].__setitem__(1, 32), "invalid flush delta"),
        ("oversized order", lambda r: r[4]["batches"][0].__setitem__(0, 135), "invalid flush delta"),
        ("oversized payload", lambda r: r[4]["batches"][0].__setitem__(1, 1000000), "invalid flush delta"),
        ("byte count", lambda r: r[4]["stats"].__setitem__(9, 1024), "flush totals disagree"),
        ("navigation leak", lambda r: r[4]["stats"].__setitem__(49, 0), "unexpected article counters"),
        ("pending", lambda r: r[4]["stats"].__setitem__(16, 1), "unexpected article counters"),
        ("truncated", lambda r: r[4]["stats"].pop(), "unexpected article counters"),
        ("heap growth", lambda r: [r[i].update(heap=i) for i in range(34, 44)], "investigate sustained growth")
    ]
    for index in range(55):
        for value in (-111, 2**31):
            cases.append((f"stats[{index}]={value}",
                          lambda r, i=index, v=value: r[4]["stats"].__setitem__(i, v),
                          "unexpected article counters"))
    for pos in (4, 5):
        for key, value, why in [
            ("rows", 64, "wrong rows"), ("edited", "行3·5", "wrong visible transition"),
            ("restored", "", "wrong visible transition"), ("excerpt", "行1·5", "wrong visible transition"),
            ("caret", 4, "wrong caret"), ("cancel_peak", .01, "wrong edge excursion"),
            ("commit_peak", .5, "wrong edge excursion"), ("attempts", 1, "wrong attempts"),
            ("closes", 2, "wrong closes"), ("feedback", 2, "wrong feedback"),
            ("frames", [[16667,1]], "budget below minimum"), ("draws", 0, "invalid resource count"),
            ("input_us", 0, "empty duration"), ("refs", 1, "draw or release"),
        ]:
            cases.append((data[pos]["variant"] + " " + key,
                          lambda r, i=pos, k=key, v=value: r[i].update({k:v}), why))
    for label, mutate, why in cases:
        rows = deepcopy(data)
        mutate(rows)
        scratch.write_text("".join(json.dumps(r) + "\n" for r in rows))
        print(label, end=" ")
        run([*command, scratch], why)
    run([*command, path])
    print(f"K2 rejected={len(cases)} restored=pass")


if __name__ == "__main__":
    folder = Path(sys.argv[1])
    with tempfile.TemporaryDirectory(dir="_build") as tmp:
        scratch = Path(tmp) / "probe.txt"
        if len(sys.argv) == 4:
            ordered(Path(sys.argv[3]), scratch)
        replay(folder, scratch)
        print("K1 rejected=10 restored=pass")
        qualify(folder / "ios.jsonl", sys.argv[2], scratch)

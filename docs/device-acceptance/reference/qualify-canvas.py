"""Check single-observation failures in the recorded canvas input, host and device trace."""
from copy import deepcopy
import json
from pathlib import Path
import subprocess
import sys
import tempfile


def judge(args, reason=None):
    p = subprocess.run([sys.executable, *args], text=True, capture_output=True)
    if not reason:
        p.check_returncode()
        return p.stdout
    if p.returncode != 1 or reason not in p.stderr or "Traceback" in p.stderr:
        sys.exit(f"expected exit 1 with {reason}, got {p.returncode} {p.stderr}")
    print("rejected exit=1", reason)


def host(folder, tmp):
    ios = folder / "canvas-ios.txt"
    archive = folder / "canvas-c11.txt"
    command = ["scripts/check-canvas.py", "ios"]
    judge([*command, ios, archive])
    source = ios.read_text().splitlines()
    cases = [
        ("ChartE1 input 2 ", -1, "0", "wrong platform callback"),
        ("ChartE1 frame 4 ", 4, "3", "wrong platform frame"),
        ("ChartE1 frame 5 ", -1, "0", "wrong platform damage or pixel count"),
        ("ChartE2 frame 7 ", -1, "-", "wrong board damage"),
        ("ChartE2 frame 10 ", -1, "-", "wrong board damage"),
        ("ChartE3 input 1 3 ", -1, "0", "wrong E3 interception"),
        ("ChartE3 input 3 5 ", 6, "1", "unexpected E3 input"),
        ("ChartE3 frame 4 4 ", -1, "PQB", "wrong E3 focus order"),
        ("ChartE3 frame 6 3 ", -1, "PQB", "wrong E3 focus order"),
        ("ChartE4 frame 3 ", 8, "2", "unexpected CanvasE4 frame 3"),
        ("ChartE4 state 0 1 ", 5, "2", "unexpected CanvasE4 state 0"),
        ("ChartE4 input 0 8 ", 6, "7", "unexpected CanvasE4 input 0"),
        ("ChartE4 closed 2 ", -1, "clean=0", "unexpected CanvasE4 closed 2"),
        ("ChartE4 closed 3 ", None, "", "missing or extra E4 records"),
    ]
    for prefix, field, value, reason in cases:
        rows = source.copy()
        pos, = [i for i,line in enumerate(rows) if line.startswith(prefix)]
        if field is None:
            del rows[pos]
        else:
            parts = rows[pos].split()
            parts[field] = value
            rows[pos] = " ".join(parts)
        print(prefix, end="")
        tmp.write_text("\n".join(rows)+"\n")
        judge([*command, tmp, archive], reason)
    judge([*command, ios, archive])
    print(f"K1 host rejected={len(cases)} restored=pass")


def match(log, tmp):
    check = [Path(__file__).with_name("stage-three.py"), tmp.parent / "records", tmp]
    original = log.read_text()
    for stage, target in enumerate(("native","js","wasm-gc"), 4):
        begin = original.index(f"==> [{stage}/7]")
        end = original.index(f"==> [{stage+1}/7]")
        text = original[begin:end]
        refusal = "CanvasE1 frame 4 1 2 64"
        if text.count(refusal) != 1:
            sys.exit("missing E1 refusal")
        tmp.write_text(original[:begin] + text.replace(refusal, "CanvasE1 frame 4 1 3 48") + original[end:])
        judge(check, f"different C11 and macOS {target} journey")
    tmp.write_text(original)
    judge(check)
    print("K1 ordered rejected=3 restored=pass")


def pair(folder, revision, tmp):
    command = ["scripts/button-benchmark.py", "check", "ios", "simulator", "A1", "--scene", "canvas",
               "--revision", revision]
    path = folder / "ios.jsonl"
    original = judge([*command, path])
    data = [json.loads(line) for line in path.read_text().splitlines()]
    cases = [
        ("short", lambda r:r.pop(), "expected 44 samples"),
        ("extra", lambda r:r.append(r[0]), "expected 44 samples"),
        ("duplicate", lambda r:r.__setitem__(3,r[0]), "wrong run order"),
        ("unknown", lambda r:r[0].update(unexpected=0), "missing or unknown fields"),
        ("missing", lambda r:r[0].pop("turn"), "missing or unknown fields"),
        ("initial", lambda r:r[4]["batches"][0].__setitem__(0,2), "wrong initial surfaces"),
        ("size", lambda r:r[4]["batches"][1].__setitem__(1,1177), "invalid canvas flush delta"),
        ("commit", lambda r:r[4]["batches"][1].__setitem__(2,3), "invalid canvas flush delta"),
        ("paragraph", lambda r:r[4].update(paragraphs=2), "wrong chart workload"),
    ]
    for n in range(len(data[4]["stats"])):
        cases.append((f"slot {n}", lambda r,i=n:r[4]["stats"].__setitem__(i,r[4]["stats"][i]+1),
                      "unexpected canvas counters"))
    for pos in (4,5):
        for k,v,reason in [
            ("turn","80","wrong marker trajectory"), ("start","79","wrong marker trajectory"),
            ("end","128","wrong marker trajectory"), ("q","81","wrong marker trajectory"),
            ("chart",[0,48,256,160],"wrong chart geometry"), ("ups",1,"wrong gesture"),
            ("scroll",2,"wrong gesture"), ("outbound_moves",0,"wrong gesture"),
            ("return_moves",0,"wrong gesture"), ("frames",[[16667,16667]],"missing chart presentations"),
            ("frames",[[16667,1]]*3,"budget below minimum"), ("draws",1,"missing chart presentations"),
            ("system","27.0","changed conditions"), ("unit","B1","wrong version or target"),
            ("refs",2,"draw or release"), ("heap",0,"invalid resource count"), ("input_us",1,"input phases"),
            ("return_us",0,"empty duration"), ("release_rss",[1,2**50],"inconsistent RSS")
        ]:
            cases.append((data[pos]["variant"] + " " + k, lambda r,i=pos,k=k,v=v:r[i].update({k:v}), reason))
    for name,change,reason in cases:
        rows = deepcopy(data)
        change(rows)
        tmp.write_text("".join(json.dumps(row)+"\n" for row in rows))
        print(name,end=" ")
        judge([*command,tmp],reason)
    if judge([*command,path]) != original:
        sys.exit("restoration mismatch")
    print(f"K2 rejected={len(cases)} restored=pass")


if __name__ == "__main__":
    folder = Path(sys.argv[1])
    with tempfile.TemporaryDirectory(dir="_build") as path:
        tmp = Path(path) / "broken.txt"
        host(folder,tmp)
        if len(sys.argv) == 4:
            match(Path(sys.argv[3]),tmp)
        if len(sys.argv) >= 3:
            pair(folder,sys.argv[2],tmp)

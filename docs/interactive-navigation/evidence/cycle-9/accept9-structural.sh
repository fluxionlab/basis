#!/usr/bin/env bash
# Run from a clean checkout with the same JDK/API dependencies as ci.sh.
set -euo pipefail
export BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
out=$(mktemp -d "$PWD/_build/nav-owner.XXXXXX")
git archive HEAD platforms/android/app/src/main scripts | tar -xf - -C "$out"
cd "$out"
python3 - <<'PY'
from pathlib import Path
import subprocess
path = Path("platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java")
original = path.read_text()
source = "if (drawer != null) drawer.place(this);"
assert original.count(source) == 1
late = original.replace(source, "")
insert = "            applyNavigation(page, drawerId, transaction, progress, excerpt);\n            // Before the first picture"
assert late.count(insert) == 1
for title, body, diagnostic in [
    ("wrong receiver", original.replace(source,"if (drawer != null) detail.place(this);"), "resize place drawer"),
    ("post-batch placement", late.replace(insert,"            " + source + "\n" + insert), "applyEditors place drawer"),
    ("second inset writer", original.replace(insert,"            overlayInsets = Insets.NONE;\n" + insert), "applyEditors write overlayInsets"),
    ("missing size change", original.replace("current.resize();", "", 1), "window listeners"),
    ("restored", original, None),
]:
    path.write_text(body)
    run = subprocess.run(["bash","scripts/check-android-owners.sh"], capture_output=True, text=True)
    print(title, "exit", run.returncode)
    if diagnostic:
        print(run.stderr.strip())
        assert run.returncode == 1 and diagnostic in run.stderr and "Android ownership violation" in run.stderr
    else:
        assert run.returncode == 0 and run.stdout.count("violations=0") == 2
        for line in run.stdout.splitlines():
            if line.startswith("overlay "): print(line)
PY

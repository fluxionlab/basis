#!/usr/bin/env bash
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
out=_build/hosts/canvas
python3 scripts/check-button-abi.py "$out"
python3 scripts/check-canvas.py c11 "$out/roundtrip.txt" "$out/memory.txt"
python3 scripts/check-canvas.py bounds "$out/bounds.txt"
python3 scripts/check-canvas.py ios "$out/ios.txt" "$out/roundtrip.txt"
python3 - <<'PY'
from pathlib import Path
from statistics import median
import subprocess
import time
reference = Path('_build/hosts/canvas/roundtrip.txt').read_bytes().splitlines()
assert len(reference)==63
for name, cmd in [
    ('Memory', ['_build/native/debug/test/fluxionlab/basis/app/app.whitebox_test.exe', 'canvas_wbtest.mbt:0-3']),
    ('C11', ['_build/hosts/canvas/roundtrip']),
]:
    times = []
    for _ in range(5):
        start = time.perf_counter_ns()
        result = subprocess.run(cmd, check=True, capture_output=True)
        times.append((time.perf_counter_ns() - start)/1e6)
        assert [row for row in result.stdout.splitlines() if row.startswith(b'CanvasE')] == reference
        if name == 'Memory':
            assert result.stderr.count(b'"outcome":"return"') == 3
    print(name, 'ms', times, 'median ms/record', round(median(times)/len(reference), 6))
PY
for sdk in iphoneos iphonesimulator; do
    echo "$sdk"
    app="_build/hosts/DerivedData/Build/Products/Release-$sdk/Basis.app/Basis"
    nm -j "$app" | grep -E '^(-\[Chart |.\[CounterController (applyCanvas|chart|board|loseBoard|displayScale)|_basis_canvas_input$|_canvas_input$|_moonbit_init$)'
done
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
"$deps/jdk/Contents/Home/bin/javap" -cp _build/chart-java/main lab.fluxion.basis.Chart 'lab.fluxion.basis.Chart$Page'
"$deps/jdk/Contents/Home/bin/javap" -cp _build/chart-java/main 'lab.fluxion.basis.CounterActivity$Host' | grep -E 'Chart|[bB]oard|applyCanvas'
python3 scripts/check-jni.py nm _build/chart-java/jni.o
echo 'exit=0'

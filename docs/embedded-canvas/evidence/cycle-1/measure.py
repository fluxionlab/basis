"""Run after ci.sh from repository root. Includes process launch and stdout."""
from pathlib import Path
from statistics import median
import subprocess
import time

reference = Path('_build/hosts/canvas/roundtrip.txt').read_bytes().splitlines()
assert len(reference) == 23
for name, cmd in [
    ('Memory', ['_build/native/debug/test/fluxionlab/basis/app/app.whitebox_test.exe', 'canvas_wbtest.mbt:0-2']),
    ('C11', ['_build/hosts/canvas/roundtrip']),
]:
    times = []
    for _ in range(5):
        start = time.perf_counter_ns()
        result = subprocess.run(cmd, check=True, capture_output=True)
        times.append((time.perf_counter_ns() - start)/1e6)
        assert [row for row in result.stdout.splitlines() if row.startswith(b'CanvasE1 ')] == reference
        if name == 'Memory':
            assert result.stderr.count(b'"outcome":"return"') == 2
    print(name, 'ms', times, 'median ms/record', round(median(times)/len(reference), 6))

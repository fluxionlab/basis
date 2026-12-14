"""Time the classifiers five times per observed host, excluding compilation/replay."""
from pathlib import Path
import re
import statistics
import subprocess
import sys

log = Path(sys.argv[1]).read_text()
for index, backend in enumerate(('native', 'js', 'wasm-gc', 'c11', 'ios'), 4):
    if index < 7:
        source = 'moon'
        path = Path('_build') / f'n2-{backend}.txt'
        part = log.split(f'==> [{index}/7]', 1)[1].split(f'==> [{index+1}/7]', 1)[0]
        path.write_text(part.split('MoonBit discovery passed=', 1)[0])
    else:
        source = backend
        path = Path('_build/hosts/article') / ('roundtrip.txt' if backend == 'c11' else 'ios.txt')
    samples = []
    for _ in range(5):
        output = subprocess.check_output(['python3', 'scripts/check-navigation.py', source, path], text=True)
        groups = re.findall(r'^K1/K2 (N[12]) .* passed=(\d+) failed=0 unknown=0 ms/record=([\d.]+)$',
                            output, re.M)
        assert [(g, int(count)) for g, count, _ in groups] == [('N1', 28 if backend == 'ios' else 43), ('N2', 36)]
        samples.append(float(groups[0][2]))
    print(backend, output.rstrip(), sep='\n')
    print('ms/record', samples, 'median', statistics.median(samples))

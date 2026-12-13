"""Compile the chart's shared input for native consumers."""
import ast
from pathlib import Path
import re
import sys

text = Path('src/app/canvas_wbtest.mbt').read_text()
tables = re.findall(r'^let (canvas_e\w+) : [^=]+ = (\[[^\]]*\])', text, re.M)
if [name for name, _ in tables] != ['canvas_e1']:
    sys.exit('missing or unknown canvas journey')
for name, literal in tables:
    rows = ast.literal_eval(literal)
    if not rows or any(len(r) != 5 or not all(type(v) is int for v in r) for r in rows):
        sys.exit('malformed canvas input')
    if len(sys.argv) > 1:
        path, = sys.argv[1:]
        Path(path).write_text('package lab.fluxion.basis;\nfinal class CanvasJourney {\n'
                              '    static final int[][] E1 = {\n' +
                              ''.join('        {' + ', '.join(map(str, r)) + '},\n' for r in rows) +
                              '    };\n}\n')
    print(f'static const int {name}[][5] = {{')
    for row in rows:
        print('    {' + ', '.join(map(str, row)) + '},')
    print('};')

faults, = re.findall(r'^let canvas_faults : [^=]+ = (\[[^\]]*\])', text, re.M)
print('static const int canvas_faults[][2] = {')
for offset, value in ast.literal_eval(faults):
    if not (0 <= offset < 520 and 0 <= value <= 255):
        sys.exit('malformed canvas fault')
    print(f'    {{{offset}, {value}}},')
print('};')

bounds = Path('src/app/canvas_boundary_wbtest.mbt').read_text()
sizes, = re.findall(r'^let chart_sizes : [^=]+ = (\[[^\]]*\])', bounds, re.M)
print('static const double chart_sizes[][3] = {')
for width, height, scale in ast.literal_eval(sizes):
    print(f'    {{{width}, {height}, {scale}}},')
print('};')

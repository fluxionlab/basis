"""Compile the chart's shared input for native consumers."""
import ast
from pathlib import Path
import re
import sys

text = Path('src/app/canvas_wbtest.mbt').read_text()
tables = re.findall(r'^let (canvas_e\w+) : [^=]+ = (\[[^\]]*\])', text, re.M)
if [name for name, _ in tables] != ['canvas_e1', 'canvas_e2', 'canvas_e3', 'canvas_e4a', 'canvas_e4b', 'canvas_e4c']:
    sys.exit('missing or unknown canvas journey')
java = []
for name, literal in tables:
    rows = ast.literal_eval(literal)
    if not rows or any(len(r) != 5 or not all(type(v) is int for v in r) for r in rows):
        sys.exit('malformed canvas input')
    java.append('    static final int[][] ' + name.split('_')[1].upper() + ' = {\n' +
                ''.join('        {' + ', '.join(map(str, r)) + '},\n' for r in rows) +
                '    };\n')
    print(f'static const int {name}[][5] = {{')
    for row in rows:
        print('    {' + ', '.join(map(str, row)) + '},')
    print('};')

if len(sys.argv) > 1:
    path, = sys.argv[1:]
    Path(path).write_text('package lab.fluxion.basis;\nfinal class CanvasJourney {\n' +
                          ''.join(java) + '}\n')

faults, = re.findall(r'^let canvas_faults : [^=]+ = (\[[^\]]*\])', text, re.M)
print('static const int canvas_faults[][2] = {')
for offset, value in ast.literal_eval(faults):
    if not (0 <= offset < 928 and 0 <= value <= 255):
        sys.exit('malformed canvas fault')
    print(f'    {{{offset}, {value}}},')
print('};')

bounds = Path('src/app/canvas_boundary_wbtest.mbt').read_text()
sizes, = re.findall(r'^let chart_sizes : [^=]+ = (\[[^\]]*\])', bounds, re.M)
print('static const double chart_sizes[][3] = {')
for width, height, scale in ast.literal_eval(sizes):
    print(f'    {{{width}, {height}, {scale}}},')
print('};')

offsets, = re.findall(r'^let caption_faults : [^=]+ = (\[[^\]]*\])', text, re.M)
indices = ast.literal_eval(offsets)
if not indices or not all(type(index) is int and 0 <= index < 1176 for index in indices):
    sys.exit('malformed caption fault')
print('static const int caption_faults[] = {' + ','.join(map(str, indices)) + '};')

grids, = re.findall(r'^let caption_grids : [^=]+ = (\[[^\]]*\])', bounds, re.M)
rows = ast.literal_eval(grids)
if rows != [(48,1,1), (47.5,1,1), (47.49,1,1), (32,1,1), (.25,2,2), (.25,1,2), (.125,2,2)]:
    sys.exit('missing or changed caption viewport boundary')
print('static const double caption_grids[][3] = {')
for width, before, after in rows:
    print(f'    {{{width}, {before}, {after}}},')
print('};')

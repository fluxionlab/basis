"""Compile the editor fixture for the native replays."""
import ast
from pathlib import Path
import re

tables = re.findall(r'^let (\w+) : [^=]+ = (\[[^\]]*\])', Path('src/app/editor_wbtest.mbt').read_text(), re.M)
if [name for name, _ in tables] != ['e1']:
    raise ValueError('missing or unknown editor input table')
for name, literal in tables:
    rows = ast.literal_eval(literal)
    if not rows or any(len(row) != 2 or not all(type(n) is int for n in row) for row in rows):
        raise ValueError(name)
    print(f'static const int {name}[][2] = {{')
    for row in rows:
        print('    {' + ', '.join(map(str, row)) + '},')
    print('};')

"""Compile the MoonBit test's literal input tables into a test-only C header."""
import ast
from pathlib import Path
import re

source = Path('src/app/journey_wbtest.mbt').read_text()
tables = re.findall(r'^let (\w+) : [^=]+ = (\[[^\]]*\])', source, re.M)
if [name for name, _ in tables] != ['journey', 'event_faults', 'view_faults', 'ink_faults', 'mixed_faults']:
    raise ValueError('missing or unknown input table')
print('#define ROWS(a) (sizeof(a) / sizeof((a)[0]))')
for name, literal in tables:
    rows = ast.literal_eval(literal)
    columns = 7 if name == 'journey' else 2
    if not rows or any(len(row) != columns or not all(type(n) is int for n in row) for row in rows):
        raise ValueError(name)
    if name != 'journey':
        print('#ifndef __OBJC__')
    print(f'static const int {name}[][{columns}] = {{')
    for row in rows:
        print('    {' + ', '.join(map(str, row)) + '},')
    print('};')
    if name != 'journey':
        print('#endif')

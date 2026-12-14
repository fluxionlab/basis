"""Compile the MoonBit test's literal input tables into a test-only C header."""
import ast
from pathlib import Path
import re
import sys

source = Path('src/app/journey_wbtest.mbt').read_text()
tables = re.findall(r'^let (\w+) : [^=]+ = (\[[^\]]*\])', source, re.M)
if [name for name, _ in tables] != ['journey', 'event_faults', 'view_faults', 'ink_faults', 'mixed_faults', 'recovery', 'idle_recovery', 'interleaved', 'rotated', 'topology', 'ownership', 'structure_faults', 'attachments', 'captions']:
    raise ValueError('missing or unknown input table')
print('#define ROWS(a) (sizeof(a) / sizeof((a)[0]))')
java = ['package lab.fluxion.basis;', 'final class Journey {']
for name, literal in tables:
    rows = ast.literal_eval(literal)
    columns = 4 if name == 'attachments' else 7 if name in ('journey', 'recovery', 'idle_recovery', 'interleaved', 'rotated', 'topology', 'ownership') else 2
    if not rows or any(len(row) != columns or not all(type(n) is int for n in row) for row in rows):
        raise ValueError(name)
    platform = columns == 7 or name == 'captions'
    if platform:
        field = 'ROWS' if name == 'journey' else name.upper()
        java.append(f'    static final int[][] {field} = {{')
        java.extend('        {' + ', '.join(map(str, row)) + '},' for row in rows)
        java.append('    };')
    else:
        print('#ifndef __OBJC__')
    print(f'static const int {name}[][{columns}] = {{')
    for row in rows:
        print('    {' + ', '.join(map(str, row)) + '},')
    print('};')
    if not platform:
        print('#endif')
if len(sys.argv) > 1:
    Path(sys.argv[1]).write_text('\n'.join(java + ['}', '']))

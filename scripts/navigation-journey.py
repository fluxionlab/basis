"""Compile the MoonBit navigation input for the ordinary article hosts."""
import ast
from pathlib import Path
import re
import sys

text = Path('src/app/navigation_wbtest.mbt').read_text()
tables = re.findall(r'^let (n\d+(?:_[a-z]+)?) : [^=]+ = (\[[^\]]*\])', text, re.M)
if [name for name, _ in tables] != ['n1', 'n2', 'n3', 'n4', 'n4_half', 'n4_refused', 'n4_replace', 'n4_repeat', 'n1_handover']:
    sys.exit('missing or unknown navigation input')
java = ['package lab.fluxion.basis;', 'final class NavigationJourney {']
for name, literal in tables:
    data = ast.literal_eval(literal)
    if not data or any(len(row) != 3 or any(type(x) is not int for x in row) for row in data):
        sys.exit('malformed navigation input')
    java.append(f'    static final int[][] {name.upper()} = {{')
    print(f'static const int {name}[][3] = {{')
    for row in data:
        values = '{' + ', '.join(map(str, row)) + '},'
        print('    ' + values)
        java.append('        ' + values)
    java.append('    };')
    print('};')
if len(sys.argv) == 2:
    Path(sys.argv[1]).write_text('\n'.join(java + ['}', '']))

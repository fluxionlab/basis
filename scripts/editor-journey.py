"""Compile the editor fixture for the native replays."""
import ast
import base64
import struct
import zlib
from pathlib import Path
import re
import sys

tables = re.findall(r'^let (\w+) : [^=]+ = (\[[^\]]*\])', Path('src/app/editor_wbtest.mbt').read_text(), re.M)
if [name for name, _ in tables] != ['e1', 'e2', 'e4', 'overlap', 'repair', 'e3_samples', 'e3', 'handover', 'w1', 'window_sizes', 'window_edges', 'w2', 'w4_head', 'w4_batch', 'w2_width', 'w2_pixel', 'w3_commit', 'w3_cancel', 'w3_refusal', 'publication', 'otp_fill']:
    raise ValueError('missing or unknown editor input table')
java = ['package lab.fluxion.basis;', 'final class EditorJourney {']
for name, literal in tables:
    rows = ast.literal_eval(literal)
    if (name == 'e2' and len(rows) < 6) or (name == 'overlap' and len(rows) != 5):
        raise ValueError('invalid editor replay prefix or overlap count')
    if name == 'e3_samples':
        if not rows or len({row[0] for row in rows}) != len(rows):
            raise ValueError('missing or duplicate E3 samples')
        samples = {row[0] for row in rows}
        size = max(samples) + 1
        java.extend([f'    static final String[] TEXT = new String[{size}];',
                     f'    static final int[][] SAMPLE = new int[{size}][];', '    static {'])
        print('static const EditorValue e3_samples[] = {')
        for action, text, version, start, end, mark, limit in rows:
            data = text.encode('utf-16-le')
            units = [int.from_bytes(data[i:i+2], 'little') for i in range(0, len(data), 2)]
            java.append(f'        TEXT[{action}] = new String(new char[]{{' + ', '.join(map(str, units)) + '});')
            java.append(f'        SAMPLE[{action}] = new int[]{{{version},{start},{end},{mark},{limit},1}};')
            print(f'    [{action}] = {{{version}, {start}, {end}, {mark}, {limit}, 1, {len(units)}, {{' +
                  ', '.join(map(str, units or [0])) + '}},')
        java.append('    }')
        print('};')
        continue
    if name not in ('e1', 'repair', 'e3', 'handover', 'publication'):
        if not rows or not all(type(n) is int for n in rows):
            raise ValueError(name)
        java.append(f'    static final int[] {name.upper()} = {{' + ', '.join(map(str, rows)) + '};')
        print(f'static const int {name}[] = {{' + ', '.join(map(str, rows)) + '};')
        continue
    if not rows or any(len(row) != 2 or not all(type(n) is int for n in row) for row in rows):
        raise ValueError(name)
    if name == 'e3':
        actions = {action for _, action in rows}
        if actions != samples | set(range(70, 79)) | {0, 80} or samples & ({0, 80} | set(range(70, 79))):
            raise ValueError('missing or unclassified E3 input')
    java.append(f'    static final int[][] {name.upper()} = {{')
    java.extend('        {' + ', '.join(map(str, row)) + '},' for row in rows)
    java.append('    };')
    print(f'static const int {name}[][2] = {{')
    for row in rows:
        print('    {' + ', '.join(map(str, row)) + '},')
    print('};')
adaptive = Path('src/app/adaptive_wbtest.mbt').read_text()
for name, width in [('a1', 8), ('a2', 2), ('a3', 2), ('a4', 2), ('a5', 2), ('a6', 2)]:
    literal, = re.findall(r'^let ' + name + r' : [^=]+ = (\[[^\]]*\])', adaptive, re.M)
    rows = ast.literal_eval(literal)
    if not rows or any(len(row) != width or any(type(n) is not int for n in row) for row in rows):
        raise ValueError(name)
    java.append(f'    static final int[][] {name.upper()} = {{')
    print(f'static const int {name}[][{width}] = {{')
    for row in rows:
        fields = '{' + ', '.join(map(str, row)) + '},'
        java.append('        ' + fields)
        print('    ' + fields)
    java.append('    };')
    print('};')
# Local encoded test inputs for the two real platform decoders. The
# third fixture is truncated inside the PNG signature, before any IHDR.
def png(height, pixel):
    def chunk(name, body):
        return struct.pack('>I', len(body)) + name + body + struct.pack('>I', zlib.crc32(name + body))
    return (bytes.fromhex('89504e470d0a1a0a') + chunk(b'IHDR', struct.pack('>2I5B', 80, height, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress((bytes([0]) + bytes.fromhex(pixel)*80)*height)) + chunk(b'IEND', b''))


red, blue = png(64, 'ff0000'), png(88, '0000ff')
java.append('    static final String[] PNG = {')
print('static const char *const picture_png[] = {')
for data in (red[:4], red, blue):
    encoded = '"' + base64.b64encode(data).decode() + '",'
    print('    ' + encoded)
    java.append('        ' + encoded)
java.append('    };')
print('};')
if len(sys.argv) > 1:
    Path(sys.argv[1]).write_text('\n'.join(java + ['}', '']))

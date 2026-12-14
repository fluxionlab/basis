"""Judge each E1/E2/E3/E4 tick/callback and compare the complete memory and C11 payloads."""
from ast import literal_eval
import os
from math import floor
from collections import Counter
from pathlib import Path
import re
from statistics import median
from struct import pack, unpack
import sys
from time import perf_counter_ns

sys.dont_write_bytecode = True
from protocol_types import c_variants


def require(value, why):
    if not value:
        sys.exit(f'CanvasE1 {why}')


def variants(package, name):
    api = Path('.deps/locus/src', package, 'pkg.generated.mbti').read_text()
    body, = re.findall(r'^pub(?:\(all\))? enum '+name+r' \{\n([^}]+)\}', api, re.M)
    return [re.fullmatch(r'  (\w+)(?:\(.*\))?', row)[1] for row in body.splitlines()]


def inventory():
    operations = variants('display_list', 'RenderOp')
    require(operations == [
        'PushTransform', 'PopTransform', 'PushClipRect', 'PushClipRoundedRect', 'PushClipPath',
        'PopClip', 'PushOpacityLayer', 'PopOpacityLayer', 'DrawRectFill', 'DrawRectStroke',
        'DrawRoundedRectFill', 'DrawRoundedRectStroke', 'DrawBoxShadow', 'DrawPathFill',
        'DrawPathStroke', 'DrawTextRun', 'DrawImage'], f'unknown render vocabulary {operations}')
    tags = Path('.deps/locus/src/display_list/wire_types.mbt').read_text()
    codes = re.findall(r'^const OP_((?:PUSH|POP|DRAW)_\w+) : Int32 = (\d+)$', tags, re.M)
    require([(k.replace('_', ''), int(v)) for k, v in codes] ==
            [(name.upper(), i) for i, name in enumerate(operations, 1)], 'locus wire codes changed')
    print('CanvasE1 K1 supported', *(operations[i-1] for i in (1, 2, 9, 16)),
          'unsupported', *(name for i, name in enumerate(operations, 1) if i not in (1, 2, 9, 16)))
    events = variants('input', 'PointerEventKind')
    require(events == ['Down', 'Move', 'Up', 'Wheel', 'Cancel', 'Enter', 'Leave'],
            f'unknown pointer vocabulary {events}')
    external = [e for e in events if e not in ('Wheel', 'Enter', 'Leave')]
    external.extend(['Grey', 'Red', 'Blue', 'Undo', 'Lost', 'Adjust', 'Erase', 'Remove_Chart',
                     'Caption', 'Rebind', 'Drop_Label', 'Switch'])
    require(c_variants('Canvas') == {'Input': ['CANVAS_'+e.upper() for e in external]},
            'unexpected native inputs')
    print('CanvasE1 K2 native', *external, 'synthetic Enter Leave excluded Wheel (touch input)')
    traces = Path('src/app/canvas_wbtest.mbt').read_text()
    inputs, = re.findall(r'^let canvas_e4a : [^=]+ = (\[[^\]]*\])', traces, re.M)
    for name, rows in [('b',[(13,0,0,0,1),(-1,0,0,0,0),(16,0,0,0,2),(0,0,0,0,1),
                             (-2,0,0,0,1),(-3,0,352,0,1),(-4,0,2,0,1),(9,0,0,0,1),
                             (-5,0,0,0,1),(-6,7,64,80,1),(1,7,64,80,0),(2,7,64,64,0),
                             (3,7,64,64,1),(0,0,0,0,1)]),
                       ('c',[(13,0,0,0,1),(-1,0,0,0,0),(1,7,64,80,1)])]:
        actual = re.findall(r'^let canvas_e4'+name+r' : [^=]+ = (\[[^\]]*\])',traces,re.M)
        require(len(actual)==1 and literal_eval(actual[0]) == rows, f'missing or changed E4{name} input')
    faults, = re.findall(r'^let caption_faults : [^=]+ = (\[[^\]]*\])', traces, re.M)
    require(literal_eval(inputs) == [(13,65538,0,1,1),(14,65540,0,1,1),(16,65540,0,-1,0),
                                     (15,131076,1,1,1),(12,65538,0,1,1),(0,0,-1,0,1)],
            'missing or changed caption callback')
    require(literal_eval(faults) == [26,32,36,41,44,912,916,920,924,952,960,968,976,
                                     984,992,1000,1004,1016,1040], 'missing or changed caption fault')
    api = Path('src/app/pkg.generated.mbti').read_text()
    roots = re.findall(r'^pub fn (\w+)\(@core.Runtime\) -> Column$', api, re.M)
    require(roots == ['adaptive', 'article', 'canvas', 'counter', 'document', 'editor',
                      'pairs', 'windowed'], f'unknown root {roots}')
    declared, = re.findall(r'in ([a-z|]+)\)', Path('scripts/build-button-root.sh').read_text())
    require(sorted(declared.split('|')) == sorted(set(roots)-{'adaptive', 'document'}),
            'unknown selectable root')
    print('CanvasE1 root canvas, non-canvas roots', *(x for x in roots if x != 'canvas'))
    # The old fault table patches an 80-byte fill. Even a supported text
    # opcode is invalid with that record length.
    return sum(1 << i for i in range(19) if i not in (1, 2, 9))


def fill(w, h, rgba):
    return pack('<ii4dii4d', 9, 80, 0, 0, w, h, 1, 0, *(k/255 for k in rgba))


def translated(x, y, paint):
    return pack('<ii6d', 1, 56, 1, 0, 0, 1, x, y) + paint + pack('<ii', 2, 8)


FULL = (0, 0, 256, 160)
GREY = (8, 16, 240, 128)
RED = (40, 48, 48, 48)
BLUE = (64, 64, 48, 48)
MOVED = (176, 64, 48, 48)


def envelope(tag, top, scale, damage, count, ops):
    size = 24 + 8*len(damage) + len(ops)
    return (pack('<2i7d', tag, size, 320, 640, 32, top, 256, 160, scale) +
            pack('<6i', 0x5344434c, 1, len(damage)//4, count, size, 0) +
            pack(f'<{len(damage)}d', *damage) + ops)


def batch(base, *surfaces):
    data = b''.join(surfaces)
    return pack('<8i', 0x46534142, 3, 32+len(data), 1, base+1, base, len(surfaces), 32) + data


def chart(scale, y, damage, q=80):
    ops = fill(256, 160, [234, 241, 250, 255])
    ops += translated(62, 8, fill(4, 144, [147, 171, 201, 255]))
    ops += translated(52, y-12, fill(24, 24, [23, 104, 234, 255]))
    both = damage == FULL or 180 in damage
    if both:
        ops += translated(190, 8, fill(4, 144, [147, 171, 201, 255]))
        ops += translated(180, q-12, fill(24, 24, [23, 104, 234, 255]))
    return envelope(65538, 48, scale, damage, 13 if both else 7, ops)


def packet(step, base, y):
    if step in (0, 5):
        return batch(base, chart(1, y, FULL), envelope(65539, 304, 1, FULL, 0, b''))
    return batch(base, chart(1, y, (52, y-12, 24, 40)))


# Frozen damage, ordered ink and trigger for each board update. A blank
# presentation is distinct from the next idle tick.
BOARD = [
    (FULL, ''), (GREY, 'G'), (RED, 'GR'), (BLUE, 'GRB'),
    ((40, 48, 56, 48), 'GRB'), (BLUE+MOVED, 'GRB'),
    (FULL, 'GRB'), (FULL, 'GRB'), (MOVED, 'G'), ((48, 48, 48, 48), 'G'),
    (GREY, ''), ((), ''), (RED, 'R')]


def board_expected():
    inputs = touches = commands = size = base = 0
    events = {1: [(5, 0, 0)], 2: [(6, 0, 0)], 3: [(7, 0, 0)],
              4: [(1, 56, 64), (2, 64, 64), (3, 64, 64)],
              5: [(1, 104, 96), (2, 216, 96), (3, 216, 96)],
              7: [(9, 0, 0)], 8: [(8, 0, 0)], 9: [(8, 0, 0)],
              10: [(8, 0, 0)], 12: [(6, 0, 0)]}
    rows = []
    for step, (damage, ink) in enumerate(BOARD):
        for kind, x, y in events.get(step, []):
            inputs += 1
            touches += kind <= 4
            active = int(kind <= 2)
            rows.append(f'CanvasE2 input {step} {7 if kind <= 4 else 0} {kind} {x} {y} '
                        f'{7 if active else 1} {active} {active}')
        scale = 1 if step < 6 else 2
        if damage:
            colors = {
                'G': translated(8, 16, fill(240, 128, [128, 128, 128, 255])),
                'R': translated(48 if 4 <= step < 9 else 40, 48, fill(48, 48, [255, 0, 0, 128])),
                'B': translated(64 if step < 5 else 176, 64, fill(48, 48, [0, 0, 255, 128]))}
            surfaces = [chart(scale, 80, FULL)] if step in (0, 6) else []
            surfaces.append(envelope(65539, 304, scale, damage, 3*len(ink),
                                     b''.join(colors[k] for k in ink)))
            data = batch(base, *surfaces)
            words = unpack(f'<{len(data)//4}i', data)
            rows.append(f'CanvasE2 packet {step} ' + ','.join(map(str, words)))
            base += 1
            commands += len(surfaces)
            size += len(data)
        stats = [1, inputs, 0, 0, scale, 0, 3, 3, commands, size, base, 23, 0, 0, 3, 0, 0,
                 touches, 0, 0, 13, 8, 0, 80, 0, 0, 0, 0, 0, 0, 0]
        rows.append(f'CanvasE2 frame {step} {int(bool(damage))} {base} 0 '
                    + ','.join(map(str, stats)) + f' {256*160*scale*scale}')
    return rows + ['CanvasE2 exit 13 clean=1']


def e3_expected():
    # Independent frozen action order. Every tuple defines one tick.
    down = ((1, 7), (1, 11))
    move = ((2, 7), (2, 11))
    up, cancel = ((3, 7),), ((4, 11),)
    cases = [
        [(), down, move, up, cancel],
        [(), down, move, cancel, up],
        [(), down[:1], move[:1], up, down[1:], cancel],
        [(), down, ((4, 7), (4, 11)), down, ((12, 0),), up + cancel],
        [(), down[:1]+move[:1]+up, ((106, 0),), ((101, 7), (102, 7), (103, 7)), ((108, 0),)],
        [(), ((10, 1),), ((106, 0),), ((110, 1),), ((111, 1),)]]
    for run, steps in enumerate(cases, 1):
        contacts, captured = set(), set()
        counts = Counter()
        base = size = commands = inputs = calls = stops = 0
        for step, events in enumerate(steps):
            for code, pointer in events:
                flags = 1
                if run == 4 and step == 5:
                    flags = -1
                else:
                    inputs += 1
                    kind = code % 100
                    if kind <= 4:
                        calls += 1
                        blank = run == 3 and pointer == 11
                        if blank:
                            stops += kind == 1
                        elif code < 100:
                            counts[kind] += 1
                        if kind == 1:
                            contacts.add(pointer)
                            if not blank:
                                captured.add(pointer)
                        if kind in (3, 4):
                            contacts.remove(pointer)
                            captured.discard(pointer)
                        flags = int(not blank) + 2*int(pointer in captured) + 4*int(bool(captured))
                yield (f'CanvasE3 input {run} {step} {code} {pointer} {flags} {len(contacts)} {len(captured)} '
                       f'{calls} {stops} {counts[3]} {counts[4]} {counts[3]+counts[4]}')
            removed = run == 4 and step >= 4
            offset = 32 if run == 3 and step == 5 else 0
            p = q = 80
            if run <= 2 and step >= 2:
                p, q = 64, 96
            if run == 3 and step >= 2:
                p = 12
            if run >= 5 and step >= 1:
                p = 64
            red = {2: 40, 3: 48}.get(step, -1) if run >= 5 else -1
            data = b''
            if step == 0:
                data = packet(0, base, 80)
                commands += 1
            elif run <= 2 and step == 2:
                data = batch(base, chart(1, 64, (52, 52, 24, 40, 180, 68, 24, 40), 96))
            elif run == 3 and step == 2:
                data = batch(base, chart(1, 12, (52, 0, 24, 24, 52, 68, 24, 24)))
            elif run == 4 and step == 4:
                data = pack('<8i', 0x46534142, 3, 32, 1, 2, 1, 65536, 32)
                calls += 2
                counts[4] += 2
                contacts.clear()
                captured.clear()
            elif run >= 5 and step == 1:
                data = packet(3, base, 64)
            elif run >= 5:
                damage = {2: RED, 3: (40, 48, 56, 48), 4: (48, 48, 48, 48)}[step]
                ink = translated(red, 48, fill(48, 48, [255, 0, 0, 128])) if red >= 0 else b''
                data = batch(base, envelope(65539, 304, 1, damage, 3 if ink else 0, ink))
            if data:
                base += 1
                size += len(data)
                commands += 1
                yield f'CanvasE3 packet {run} {step} ' + ','.join(map(str, unpack(f'<{len(data)//4}i', data)))
            stats = [1, inputs, 0, 0, 1, 0, 3, 3, commands, size, base, 7 if removed else 23,
                     0, 0, 2 if removed else 3, 0, 0, calls, len(contacts), len(captured),
                     0 if removed else 13, 3 if removed else 8, 0, p, *[counts[k] for k in range(1, 5)],
                     0, counts[1], counts[3]+counts[4], q, stops, red, 48 if red >= 0 else -1,
                     -1, -1, int(removed)]
            yield f'CanvasE3 frame {run} {step} {int(bool(data))} {base} {offset} ' + ','.join(map(str, stats))
        yield f'CanvasE3 exit {run} {len(steps)} clean=1'


def e3(source, log):
    mobile = source in ('ios', 'android')
    prefix = 'ChartE3 ' if mobile else 'CanvasE3 '
    rows = [row.split() for row in log.splitlines() if row.startswith(prefix)]
    expected = [row.split() for row in e3_expected() if not mobile or ' packet ' not in row]
    require(len(rows) == len(expected), f'missing or extra E3 records {len(rows)}/{len(expected)}')
    pixels = 0
    if mobile:
        geometry, = [row.split() for row in log.splitlines() if row.startswith('ChartE1 geometry ')]
        w, density = int(geometry[2]), float(geometry[4])
        snap = lambda p: floor(p+.5)
        width = snap(min(w, w/2 + 128*density)) - snap(max(0, w/2 - 128*density))
        h = lambda y: snap((y+160)*density)-snap(y*density)
    for actual, ref in zip(rows, expected):
        base = actual[1:len(ref)]
        require(base == ref[1:], f'unexpected E3 {" ".join(ref[1:4])} {actual}')
        extra = actual[len(ref):]
        if mobile and ref[1] == 'input':
            require(extra == [str(int(ref[8]) > 0 and 1 or 0)], f'wrong E3 interception {actual}')
        elif ref[1] == 'frame':
            values = list(map(int,ref[7].split(',')))
            if mobile:
                area = width*(h(304)+(0 if values[37] else h(48)))
                require(len(extra) == 5 and int(extra[0]) == area and int(extra[1]) >= 0 and
                        int(extra[2]) > 0 and int(extra[3]) == int(values[19] > 0),
                        f'wrong E3 resources {actual}')
                tree = 'B' if values[37] else 'PQB'
                if values[33] >= 0:
                    tree += 'R'
                require(extra[4] == tree, f'wrong E3 focus order {actual}')
            else:
                require(not extra, 'extra E3 frame fields')
                area = 40960*(2-values[37])
            pixels += area
        else:
            require(not extra, 'extra E3 fields')
    return len(rows), pixels


def check_interaction(source, log):
    elapsed = []
    for _ in range(5):
        start = perf_counter_ns()
        records, pixels = e3(source, log)
        elapsed.append(perf_counter_ns()-start)
    print(f'CanvasE3 K2 {source} frames=32 callbacks=38 exits=6 pixels={pixels} '
          f'passed={records} failed=0 unknown=0 ms/record={median(elapsed)/records/1e6:.6f}')


def shared_expected(mobile):
    # One 32-square text run after all fills. First mount is a full chart
    # and empty sheet. A->B->A repaints only the caption. Label removal
    # changes no surface. Last drawing completion changes no view.
    glyph = translated(112, 16, pack('<4i9d2i5d', 16,136,1,0, 0,0,0,32,32,0,0,0,1,
                                      0,0, 0,0,0,0,1))
    packets = []
    for step in range(4):
        data = b''
        count = 65536 if step == 3 else 131072
        if step < 3:
            data = pack('<4i4d', 65540 if not step else 131076,1,int(step<2),1,16,488,32,32)
        if step < 2:
            ops = chart(1,80,FULL)[120:] if step == 0 else fill(256,160,[234,241,250,255])
            data += envelope(65538,48,1,FULL if not step else (112,16,32,32),4 if step else 16,ops+glyph)
            count += 1
        if not step:
            data += envelope(65539,304,1,FULL,0,b'')
            count += 1
        packets.append(pack('<8i', 0x46534142,3,32+len(data),1,step+1,step,count,32)+data)
    for k in range(5):
        if k < 4 and not mobile:
            packet = packets[k]
            yield f'CanvasE4 packet {k} ' + ','.join(map(str,unpack(f'<{len(packet)//4}i',packet)))
        shown, active = int(k<2), int(k<3)
        reads = min(2,k+1)
        stats = [1,min(k+1,4),0,0,reads,0,4,4,[3,5,6,8,8][k],sum(map(len,packets[:k+1])),
                 min(k+1,4),7+16*active+shown,0,0,2+active+shown,0,0,0,0,0,13*active,3+6*active,0,
                 80,0,0,0,0,active,0,0,80,0,-1,-1,-1,-1,1-active]
        yield (f'CanvasE4 frame {k} {shown} {reads} {reads-active} {reads} {reads-shown} '
               f'{reads-int(k<4)} '+','.join(map(str,stats)))
    yield 'CanvasE4 exit 5 clean=1'
    for recovery in (0,1):
        yield f'CanvasPool {recovery} rejected=1 old=2 new={recovery} clean=1'


    yield from recovery_expected(mobile)


def recovery_packet(k, token, base):
    if k in (3, 8, 10):
        return b''
    scale, generation = 1 + (k >= 5), 1 + (k >= 7)
    data = pack('<4i4d', 65540,token,token,generation,16,488,32,32)
    surfaces = []
    if k == 9:
        surfaces.append(chart(scale,64,(52,52,24,40)))
    elif k != 6:
        glyph = translated(112,16,pack('<4i9d2i5d',16,136,token,0, 0,0,0,32,32,0,0,0,1,
                                       0,0, 0,0,0,0,1))
        if k == 1:  # Rejected candidate changed only the glyph.
            ops = fill(256,160,[234,241,250,255])
            surfaces.append(envelope(65538,48,scale,(112,16,32,32),4,ops+glyph))
        else:
            surfaces.append(envelope(65538,48,scale,FULL,16,chart(scale,80,FULL)[120:]+glyph))
    if k not in (1, 9):
        surfaces.append(envelope(65539,304,scale,FULL,0,b''))
    for surface in surfaces:
        if k >= 4:
            surface = surface[:8]+pack('<3d',352,640,48)+surface[32:]
        data += surface
    return pack('<8i',0x46534142,3,32+len(data),generation,base+1,base,131072+len(surfaces),32)+data


def recovery_expected(mobile):
    # Per-attachment tokens restart, unlike the app's cumulative metrics.
    for run in range(4):
        commands = size = sequence = base = 0
        inputs = {0:[13],1:[1]} if run else {0:[13],1:[16],6:[9],8:[-6],9:[1,2,3]}
        length = 2 if run else 11
        for step in range(length):
            for kind in inputs.get(step, []):
                held = int(kind in (1,2))
                flags = -1 if kind==-6 else 1+6*held
                sequence += kind != -6
                yield f'CanvasE4 input {run} {step} {kind} {7 if kind<=3 else 0} {flags} {held} {held}'
            k = 0 if run else step
            if k == 7:
                base = 0
            token = 1 if not k or k>=7 else 2 if k<5 else 3
            packet = b'' if run and step else recovery_packet(k,token,base)
            if packet:
                if not mobile:
                    yield f'CanvasE4 batch {run} {step} '+','.join(map(str,unpack(f'<{len(packet)//4}i',packet)))
                size += len(packet)
                commands += 1 if k in (6,9) else 2 if k in (1,4) else 3
                base += k != 1
            drag, active = int(k>=9), int(run and step)
            solves = 1+(k>=1)+(k>=4)+(k>=5)+(k>=7)
            hit = [0,2,2,4,6][solves-1]
            misses = [4,6,10,12,14][solves-1]
            boxes = 4+3*(k>=4)+4*(k>=7)
            stats = [1,sequence,0,0,solves,hit,misses,boxes,commands,size,base,24,0,0,4,0,0,
                     active+3*drag,active,active,13,9,0,80-16*drag,active+drag,drag,drag,0,1,
                     active+drag,drag,80,0,-1,-1,-1,-1,0]
            shown = 1 if k==1 else token
            freed = token-1-int(k in (1,2))
            yield (f'CanvasE4 state {run} {step} {int(bool(packet))} {shown} {token} {token-1} '
                   f'{token} {token-1} {freed} '+','.join(map(str,stats)))
        yield f'CanvasE4 closed {run} {length} freed=1 clean=1'


def shared_records(source, log):
    mobile = source in ('ios','android')
    name = 'Chart' if mobile else 'Canvas'
    lines = [line.replace(name,'Canvas',1) for line in log.splitlines()
             if line.startswith((name+'E4 ',name+'Pool '))]
    expected = list(shared_expected(mobile))
    require(len(lines) == len(expected),f'missing or extra E4 records {len(lines)}/{len(expected)}')
    pixels = 0
    for line, target in zip(lines,expected):
        if ' frame ' in target:
            step = int(target.split()[2])
            area = (1+int(step<3))*40960
            if mobile:
                line, count, measures, layouts = line.rsplit(' ',3)
                geometry, = [row.split() for row in log.splitlines() if row.startswith('ChartE1 geometry ')]
                width, density = int(geometry[2]), float(geometry[4])
                snap = lambda p: floor(p+.5)
                w = snap(min(width,width/2+128*density))-snap(max(0,width/2-128*density))
                h = lambda y: snap((y+160)*density)-snap(y*density)
                area = w * (h(304) + int(step<3)*h(48))
                require(int(count)==area and int(measures)>=0 and int(layouts)>0,
                        f'wrong E4 raster or traversal {step}')
            pixels += area
        if ' state ' in target:
            run, step = map(int,target.split()[2:4])
            density = 1
            if mobile:
                line, count, measures, layouts = line.rsplit(' ',3)
                density = float(geometry[4])
            density *= 1+(step>=5)
            left = 32 if step<4 else 48
            span = lambda start, length: floor((start+length)*density+.5)-floor(start*density+.5)
            area = span(left,256)*(span(48,160)+span(304,160))
            if mobile:
                require(int(count)==area and int(measures)>=0 and int(layouts)>0,
                        f'wrong recovery pixels or traversal {run}/{step}')
            pixels += area
        require(line==target, f'unexpected {" ".join(target.split()[:3])} {line}')
    return len(lines), pixels


def check_shared(source, log):
    elapsed = []
    for _ in range(5):
        start = perf_counter_ns()
        records, pixels = shared_records(source, log)
        elapsed.append(perf_counter_ns()-start)
    print(f'CanvasE4 K1 {source} frames=22 pools=2 recovery=1 closeWithCapture=3 callbacks=13 pixels={pixels} '
          f'passed={records} failed=0 unknown=0 ms/record={median(elapsed)/records/1e6:.6f}')


def board_records(log):
    return [line for line in log.splitlines() if line.startswith('CanvasE2 ')]


def check_board(log):
    actual = board_records(log)
    reference = board_expected()
    require(len(actual) == len(reference), 'missing or extra board records')
    for line, expected in zip(actual, reference):
        require(line == expected, f'unexpected {" ".join(expected.split()[:3])}: {line}')
    return len(actual)


def board_platform(source, log, peer):
    check_board(peer)
    traces = [row.split() for row in log.splitlines() if row.startswith('ChartE2 ')]
    reference = [row.split() for row in board_records(peer) if row.split()[1] != 'packet']
    require(len(traces) == len(reference), 'missing or extra board platform records')
    geometry, = [row.split() for row in log.splitlines() if row.startswith('ChartE1 geometry ')]
    w, density = int(geometry[2]), float(geometry[4])
    prior = (0, 0)
    total = 0
    for actual, expected in zip(traces, reference):
        if expected[1] != 'frame':
            require(actual[1:] == expected[1:], f'wrong board callback or exit {actual}')
            continue
        step = int(expected[2])
        require(len(actual) == 13 and actual[1:7] == expected[1:7], f'wrong board frame {actual}')
        damage, ink = BOARD[step]
        detail = ','.join(map(str, [len(ink), *damage])) if damage else '-'
        require(actual[-1] == detail, f'wrong board damage {actual}')
        require(list(map(int, actual[8:10])) == [1+int(step >= 6), int(expected[4])],
                f'wrong board presentations {actual}')
        factor = 1 if step < 6 else 2
        snap = lambda p: floor(p+.5)
        width = snap(min(w, w/2 + 128*density)*factor) - snap(max(0, w/2 - 128*density)*factor)
        height = snap(464*density*factor) - snap(304*density*factor)
        area = width*height
        require(int(actual[7]) == area and area > 0, f'wrong board pixel count {actual}')
        total += 2*area
        work = tuple(map(int,actual[10:12]))
        require(work[0] >= prior[0] and work[1] >= max(2,prior[1])
                and (source == 'ios' or work[0] >= 2)
                and (step in (0, 6) or work == prior), f'unexpected board traversal {actual}')
        prior = work
    return len(traces), total, prior


def records(log):
    return [line for line in log.splitlines() if line.startswith('CanvasE1 ')]


def check(rows, mask):
    # Independent E1 expectations. A static tick never changes the baseline.
    expected = []
    events = {2: [(1, 80)], 3: [(2, 64)], 4: [(2, 48)], 6: [(3, 48)], 8: [(1, 48), (4, 48)]}
    counts = Counter()
    logical = 80
    inputs = base = shown = commands = size = active = 0
    for step in range(11):
        for kind, y in events.get(step, []):
            inputs += 1
            counts[kind] += 1
            active = int(kind <= 2)
            flags = 7 if active else 1
            if kind == 2:
                logical = y
            expected.append(f'CanvasE1 input {step} 7 {kind} 64 {y} {flags} {active} {active} {counts[kind]}')
        calls = int(step in (0, 3, 4, 5))
        if calls:
            data = packet(step, base, logical)
            words = unpack(f'<{len(data)//4}i', data)
            expected.append(f'CanvasE1 packet {step} ' + ','.join(map(str, words)))
            size += len(data)
            commands += 2 if step in (0, 5) else 1
            if step != 4:
                base += 1
                shown = logical
        offset = 32 if step == 9 else 0
        stats = [1, inputs, 0, 0, 1, 0, 3, 3, commands, size, base, 23, 0, 0, 3, 0, 0,
                 inputs, active, active, 13, 8, 0, logical, *[counts[i] for i in range(1, 5)],
                 0, counts[1], counts[3]+counts[4]]
        expected.append(f'CanvasE1 frame {step} {calls} {base} {shown} {offset} {48+shown-offset} 0 '
                        + ','.join(map(str, stats)))
    expected += ['CanvasE1 exit 11 clean=1', f'CanvasE1 invalid 34 {mask} 13 clip=1 replay=1 duplicate=1']
    require(len(rows) == len(expected), f'missing or extra records {len(rows)}/{len(expected)}')
    for line, reference in zip(rows, expected):
        require(line == reference, f'unexpected {" ".join(reference.split()[:3])}: {line}')


def boundaries(source, log):
    expected = []
    for state in range(4):
        base = 2 if state in (1, 2) else 3
        shown = 64 if base == 2 else 48
        for end in (3, 4):
            for y in (64, 48):
                flags = 7 if y == shown else 0
                expected.append(f'ChartBounds hit {state} {end} {y} {base} {flags} 3')
    for mode in range(3):
        for row in range(13):
            accepted = int(row not in (0, 5, 11))
            # An invalid size must preserve the original host and active drag.
            if not accepted:
                base = 2 if mode else 0
            else:
                base = 2 if mode == 1 and row != 4 else 1
            expected.append(f'ChartBounds size {mode} {row} {accepted} {base}')
    if source == 'moon':
        for height in (480, 560, 640, 820):
            for initial in (32, 160):
                for refused in (0, 1):
                    offset = min(initial, max(64, 640-height))
                    expected.append(f'ChartBounds scroll {height} {initial} {refused} {offset} 7')
    for mode in range(5):
        for row in range(7):
            # Pending label removal still commits on the old grid when
            # the resize itself is rejected. Others keep their old base.
            base = [1,2,1,2,3][mode] + int(row != 6 or mode == 2)
            expected.append(f'ChartBounds caption {mode} {row} {base}')
    actual = [line for line in log.splitlines() if line.startswith('ChartBounds ')]
    require(len(actual) == len(expected), f'missing or extra {source} boundaries')
    for line, reference in zip(actual, expected):
        require(line == reference, f'wrong boundary {line!r}, expected {reference!r}')
    print(f'CanvasE1 bounds {source} passed={len(expected)} failed=0 unknown=0')


def discovered(source, log):
    if source == 'ios':
        expected = [('ChartTests/testBoardJourney', 'Passed'), ('ChartTests/testChartJourney', 'Passed'),
                    ('ChartTests/testInteraction', 'Passed'), ('ChartTests/testSharedParagraph','Passed'),
                    ('WindowGestureTests/testChartGestures', 'Passed')]
        prefixes = ['XCTest discovered ']
    else:
        expected = [('lab.fluxion.basis.ChartTest', method) for method in ('board', 'gestures', 'interaction', 'journey', 'sharedParagraph', 'surfaceLoss')]
        prefixes = ['canvasTest compiled: ', 'canvasTest discovered: ']
        loss = [row for row in log.splitlines() if row.startswith('ChartLoss')]
        require(loss == [f'ChartLoss {phase} {end} {x} 2 7' for phase in range(3)
                         for end in (1, 3) for x in (56, 140)], f'wrong loss callbacks {loss}')
    for prefix in prefixes:
        actual = [case for line in log.splitlines() if line.startswith(prefix)
                  for case in literal_eval(line[len(prefix):])]
        require(sorted(actual) == expected, f'unknown {source} chart tests {actual}')


def platform(source, log, peer):
    discovered(source, log)
    rows = [line.split() for line in log.splitlines() if line.startswith('ChartE1 ')]
    baseline = [line.split() for line in peer if line.split()[1] in ('input', 'frame', 'exit')]
    require(len(rows) == 1+len(baseline), 'missing or extra platform records')
    require(rows[0][:2] == ['ChartE1', 'geometry'], 'missing chart geometry')
    w, h, density, *edges = rows[0][2:]
    w, h, s = int(w), int(h), float(density)
    require(w > 0 and h > 0 and 0 < s <= 64, 'invalid viewport')
    snap = lambda p: floor(p+.5)
    left = snap(max(0, w/2 - 128*s))
    top = snap(48*s)
    right = snap(min(w, w/2 + 128*s))
    bottom = snap(208*s)
    require(list(map(int, edges)) == [w, snap(max(h + 64*s, 640*s)), left, top, right, bottom],
            f'unexpected chart geometry {rows[0]}')
    area = (right-left)*(bottom-top)
    require(area > 0, 'empty chart')
    prior = (0, 0)
    for actual, reference in zip(rows[1:], baseline):
        require(actual[1:3] == reference[1:3], f'wrong platform order {actual}')
        if reference[1] == 'input':
            flags = int(reference[7])
            require(actual[1:] == reference[1:] + [str((flags >> 2) & 1)],
                    f'wrong platform callback {actual}')
        elif reference[1] == 'exit':
            require(actual[1:] == reference[1:], 'wrong platform exit')
        else:
            step, calls, base, shown, offset = map(int, reference[2:7])
            expected = reference[1:6] + [str(snap(offset*s)),
                        str(top+snap((bottom-top)*shown/160)-snap(offset*s))]
            expected += reference[8:] + [str(base)]
            require(len(actual) == 15 and actual[1:11] == expected,
                    f'wrong platform frame {actual}')
            work = tuple(map(int, actual[11:13]))
            require(work[0] >= prior[0] and work[1] >= max(1, prior[1])
                    and (source == 'ios' or work[0] > 0)
                    and (step not in range(1, 9) or work == prior),
                    f'unexpected chart traversal {step} {prior}->{work}')
            prior = work
            damage = {0: '0,0,256,160', 3: '52,52,24,40', 4: '52,36,24,40', 5: '0,0,256,160'}
            require(actual[13] == damage.get(step, '0,0,0,0') and int(actual[14]) == area,
                    f'wrong platform damage or pixel count {actual}')
    return len(rows), area, prior


source, path, *others = sys.argv[1:]
log = Path(path).read_text()
if source == 'report':
    for key in ('K1', 'K2', 'bounds'):
        marker = f'CanvasE1 {key} c11 '
        require(sum(line.startswith(marker) for line in log.splitlines()) == 1,
                f'missing or duplicate {key} native gate')
    for target, needed in [('ios', sys.platform == 'darwin'),
                           ('android', os.environ.get('BASIS_ANDROID') == 'required')]:
        if needed:
            for key in ('K1', 'K2'):
                prefix = f'CanvasE1 {key} {target} '
                require(sum(line.startswith(prefix) for line in log.splitlines()) == 1,
                        f'missing or duplicate {key} {target} gate')
    for target, needed in [('c11', True), ('ios', sys.platform == 'darwin'),
                           ('android', os.environ.get('BASIS_ANDROID') == 'required')]:
        if needed:
            prefix = f'CanvasE2 K1 {target} '
            require(sum(line.startswith(prefix) for line in log.splitlines()) == 1,
                    f'missing or duplicate board {target} gate')
            prefix = f'CanvasE3 K2 {target} '
            require(sum(line.startswith(prefix) for line in log.splitlines()) == 1,
                    f'missing or duplicate interaction {target} gate')
            require(sum(line.startswith(f"CanvasE4 K1 {target} ") for line in log.splitlines()) == 1,
                    f'missing or duplicate caption {target} gate')
    sys.exit(0)
if source in ('ios', 'android'):
    peer, = others
    rows = records(Path(peer).read_text())
    check(rows, inventory())
    elapsed = []
    for _ in range(5):
        start = perf_counter_ns()
        count, area, work = platform(source, log, rows)
        elapsed.append(perf_counter_ns()-start)
    print(f'CanvasE1 K1 {source} frames=11 pixels={11*area} measures={work[0]} layouts={work[1]} failed=0 unknown=0')
    print(f'CanvasE1 K2 {source} callbacks=6 terminal=2 exits=1 failed=0 unknown=0')
    print(f'CanvasE1 {source} passed={count} failed=0 unknown=0 ms/record={median(elapsed)/count/1e6:.6f}')
    elapsed = []
    peer_log = Path(peer).read_text()
    for _ in range(5):
        start = perf_counter_ns()
        count, pixels, work = board_platform(source, log, peer_log)
        elapsed.append(perf_counter_ns()-start)
    print(f'CanvasE2 K1 {source} frames=13 pixels={pixels} measures={work[0]} layouts={work[1]} '
          f'passed={count} failed=0 unknown=0 ms/record={median(elapsed)/count/1e6:.6f}')
    check_interaction(source, log)
    check_shared(source,log)
    sys.exit(0)
if source in ('bounds', 'moon-bounds'):
    boundaries('c11' if source == 'bounds' else 'moon', log)
    sys.exit(0)
require(source in ('moon', 'c11'), 'unknown source')
mask = inventory()
rows = records(log)
elapsed = []
for _ in range(5):
    start = perf_counter_ns()
    check(rows, mask)
    elapsed.append(perf_counter_ns()-start)
if source == 'c11':
    peer, = others
    memory = Path(peer).read_text()
    require(rows == records(memory), 'memory and native records diverged')
    require(board_records(log) == board_records(memory), 'memory and native board records diverged')
else:
    memory = log
board_cost = []
for _ in range(5):
    start = perf_counter_ns()
    count = check_board(log)
    board_cost.append(perf_counter_ns()-start)
check_interaction(source, log)
if source == 'c11':
    e3('moon', memory)
    shared_records('moon',memory)
check_shared(source,log)
tests = re.findall(r'^\[fluxionlab/basis\] test app/canvas_wbtest.mbt:\d+ \("([^"]+)"\) ok$', memory, re.M)
require(sorted(tests) == ['CanvasE1 chart confirmation, synchronous routing and scroll',
                         'CanvasE1 malformed frames and stale input never reach the host',
                         'CanvasE2 independent chart and board pixels',
                         'CanvasE3 multi-touch, removal and accessible adjustments',
                         'CanvasE4 rejection, replacement and closure without another frame',
                         'CanvasE4 shared paragraph and delayed retirement'],
        f'incomplete test discovery {tests}')
print(f'CanvasE1 K1 {source} frames=11 packets=4 full=2 partial=2 failed=0 unknown=0')
print(f'CanvasE1 K2 {source} callbacks=6 terminal=2 exits=1 failed=0 unknown=0')
print(f'CanvasE1 {source} passed={len(rows)} failed=0 unknown=0 ms/record={median(elapsed)/len(rows)/1e6:.6f}')
print(f'CanvasE2 K1 {source} frames=13 pixels={2*256*160*(6+7*4)} packets=12 '
      f'passed={count} failed=0 unknown=0 ms/record={median(board_cost)/count/1e6:.6f}')

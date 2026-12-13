"""Cross-check the documented samples against this run's macOS logs and products."""
from ast import literal_eval
from collections import Counter
from pathlib import Path
import re
import sys
from markdown_tree import parse
from rebuild import expected_callback


def require(ok, message):
    if not ok:
        sys.exit(f'Report mismatch: {message}')


def guide(folder):
    return Path('docs', folder, 'run.md')


def rows(folder):
    for row in parse(guide(folder)).iter('table_row'):
        yield [''.join(cell.itertext()).strip() for cell in row]


def matches(text, expression):
    return re.findall('^' + expression + '$', text, re.M)


install, full = [Path(log).read_text() for log in sys.argv[1:]]
require('==> All basis CI gates passed.' in full and not re.search(r'\bwarning:', full, re.I), 'CI completion')
require(matches(install, 'exit=0') == ['exit=0'], 'ordinary install exit')
names, = matches(Path('scripts/test-native-hosts.sh').read_text(), r'for name in (.+); do')
roots = names.split()
require(len(set(roots)) == len(roots) > 0, 'empty or duplicate sample')
examples = [title for block in parse(Path('README.mbt.md')).iter('code_block')
            if block.get('info') == 'mbt check' for title in matches(block.text, r'test "([^"]+)" \{')]
require(len(examples) >= 2, 'missing README test or version')
targets = matches(install, 'moon test --target (\\S+) ./src -v')
require(targets == ['native', 'js', 'wasm-gc'], f'backend set {targets}')
for text in (install, full):
    run = matches(text, r'\[fluxionlab/basis\] test README\.mbt\.md:\d+ \("([^"]+)"\) ok')
    require(run == examples * len(targets), f'README execution {run}')
totals = matches(full, r'MoonBit discovery passed=(\d+) failed=0 unknown=0')
require(len(totals) == len(targets) and len(set(totals)) == 1, 'Moon discovery')
print('README', targets, examples, 'suite totals', totals)

sections = re.split(r'^bash scripts/test-ios.sh --install (\w+)\n', install, flags=re.M)
require(sorted(sections[1::2]) == sorted(roots), f'install roots {sections[1::2]}')
for name, text in zip(sections[1::2], sections[2::2]):
    devices = matches(text, rf'Installing ordinary {name} on iOS Simulator (\S+)')
    launches = matches(text, r'([\w.-]+): ([1-9]\d*)')
    require(matches(text, rf'{name} ordinary archive: moonbit_init=1 fixture=0 symbols=\d+') and
            len(devices) == len(launches) == 1, f'ordinary install {name}')
    device, = devices
    (app_id, pid), = launches
    _, symbol = expected_callback(name)
    reopened = matches(text, rf'Scheme launch {name} ([\w.-]+): ([1-9]\d*)')
    require(matches(text, rf'Scheme Basis {name} (\w+) {symbol} image={name == "article"}')
            == ['iphoneos', 'iphonesimulator'] and len(reopened) == 1,
            f'scheme rebuild {name}')
    (reopened_id, reopened_pid), = reopened
    receipts = matches(text, r'((?:Verified|Stopped) .+)')
    expected = [f'{phase} {source} {name} {device} {app_id} {process}'
                for source, process in [('script', pid), ('scheme', reopened_pid)]
                for phase in ('Verified', 'Stopped')]
    require(app_id == reopened_id and pid != reopened_pid and receipts == expected and
            text.index(expected[1]) < text.index('Scheme Basis '), f'launch identity {name}')
    print('installed', name, app_id, 'script', pid, 'scheme', reopened_pid, 'callback', symbol)

layout = re.findall(r'^(\w+) (ordinary|replay) archive: moonbit_init=1 fixture=(\d+) symbols=\d+', full, re.M)
require(layout == [(r, 'replay' if r == 'editor' else 'ordinary', str(int(r == 'editor'))) for r in roots],
        f'unexpected CI selection {layout}')
sections = re.split(r'^\w+ (?:ordinary|replay) archive: .+\n', full, flags=re.M)[1:]
ios = {}
for root, section in zip(roots, sections):
    exports, = matches(section, r'ABI exports=(\d+) callbacks=\d+ failed=0 unknown=0')
    reports = matches(section, r'XCTest discovered (\[.*\])')
    if root == 'windowed':
        require(not reports and 'Standalone windowed build for iOS Simulator' in section, root)
        print(root, 'standalone build, editor suite covers windowing')
        continue
    report, = reports
    cases = literal_eval(report)
    count, = matches(section, r'Passed XCTest passed (\d+) of \1')
    require(len(set(cases)) == len(cases) == int(count) > 0 and all(s == 'Passed' for _, s in cases), root)
    ios[root] = int(count)
    print(root, 'exports', exports, 'XCTest', count, *[case for case, _ in cases])

# Mutable prose totals drift across milestones. Verify even the historical
# regression where the standalone editor guide said XCTest 8/8.
for path in Path('docs').glob('*/run.md'):
    for given, total in re.findall(r'XCTest\s+(\d+)/(\d+)', path.read_text()):
        require(path.parent.name == 'keyed-editor' and int(given) == int(total) == ios['editor'],
                f'{path} XCTest {given}/{total} vs {ios}')
for folder, kind in [('adaptive-content', 'A'), ('interactive-navigation', 'N')]:
    table = {cells[0].split()[-1]: int(cells[1]) for cells in rows(folder)
             if re.fullmatch(kind + r'\d+', cells[0].split()[-1])}
    for host, repetitions in [('moon', len(targets)), ('c11', 1), ('ios', 1)]:
        actual = matches(full, rf'K\S+ ({kind}\d+) {host} passed=(\d+) failed=0 unknown=0.*')
        expected = table.copy()
        if kind == 'N' and host != 'ios':
            extra, = re.findall(r'另有 (\d+) 条多次换代交错', guide(folder).read_text())
            expected['N1'] += int(extra)
        require(table and Counter(actual) == Counter([(k, str(v)) for k, v in expected.items()] * repetitions),
                f'{folder} {host} {table} vs {actual}')
        print(host, expected, 'x', repetitions)
for group, count in re.findall(r'\[(E\d+)\]\([^)]+\)[^。]*?(\d+) 帧', guide('embedded-canvas').read_text()):
    require(matches(full, rf'Canvas{group} K1 ios frames={count} .*'), f'{group} frames {count}')
for expected in re.findall(r'`([^\n`]+failed=0 unknown=0)`', guide('credential-entry').read_text()):
    require(expected in full, f'credential replay {expected}')
for position, cells in enumerate(rows('native-button-app'), start=1):
    require(cells[0] in roots and len(cells) == 4, cells)
    journey = Path('src/app/journey_wbtest.mbt').read_text().split('= [', 1)[1].split(']', 1)[0]
    values = [str(row[position]) for row in literal_eval('[' + journey + ']')]
    require([values[i] for i in (0, 2, 5)] == cells[1:], f'button values {cells}')
    require(matches(full, rf'Platform recovery root={position} passed=39 failed=0 unknown=0'), cells[0])
    print(cells[0], values, 'recovery 39/39')
print(f'Coverage roots={len(roots)} XCTest={sum(ios.values())} failed=0 unknown=0')

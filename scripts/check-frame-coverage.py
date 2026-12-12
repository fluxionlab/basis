"""Match actual replay coverage to the compiler's protocol and control types."""
import json
from pathlib import Path
import re
import subprocess
import sys


def moon_variants():
    # Resolve both types through the compiler, including private Command.
    definitions = json.loads(subprocess.check_output([
        'moon', 'ide', 'peek-def', 'Event', 'Command', '--loc', 'src/app/protocol.mbt', '--json']))
    args = ['moon', 'ide', 'hover', '--json']
    for definition in definitions:
        loc, = definition['result']
        args.extend(['--loc', loc['path'] + ':' + loc['range'].split('-')[0]])
    types = {}
    for item in json.loads(subprocess.check_output(args)):
        lines = item['result']['contents'][0].splitlines()
        if lines[0] != '```moonbit' or lines[-2:] != ['}', '```']:
            sys.exit(f'unknown MoonBit type format: {lines}')
        kind = re.fullmatch(r'enum (\w+) \{', lines[1])[1]
        types[kind] = ['BASIS_' + re.fullmatch(r'  (\w+)(?:\(.*\))?', line)[1].upper()
                       for line in lines[2:-2]]
    if set(types) != {'Event', 'Command'}:
        sys.exit(f'unknown protocol types: {types}')
    return types


def c_variants():
    ast = json.loads(subprocess.check_output([
        'clang', '-std=c11', '-I' + str(Path.home()/'.moon/include'), '-Isrc/button_native',
        '-Xclang', '-ast-dump=json', '-fsyntax-only', '-x', 'c', 'platforms/shared/basis.h']))
    types = {}
    for node in ast['inner']:
        if node['kind'] != 'EnumDecl' or not node.get('name', '').startswith('Basis'):
            continue
        name = node['name'][5:]
        if name in types:
            sys.exit(f'duplicate protocol declaration: {name}')
        types[name] = []
        for i, field in enumerate(node['inner'], 1):
            if field['kind'] != 'EnumConstantDecl' or i >= 32:
                sys.exit(f'unknown protocol member: {field}')
            # Both wire vocabularies are dense and one-based. Reject aliases,
            # gaps and reordered codes even if a bitset alone would hide them.
            if 'inner' in field:
                value, = field['inner']
                if int(value['value']) != i:
                    sys.exit(f'wrong protocol code: {field["name"]}')
            elif i == 1:
                sys.exit(f'zero protocol code: {name}')
            types[name].append(field['name'])
    return types


log = Path(sys.argv[1]).read_text()
population = c_variants()
moon = moon_variants()
if set(population) != {'Event', 'Command', 'Slot'} or any(
        population[k] != names for k, names in moon.items()):
    sys.exit(f'unknown or mismatched protocol: {population} vs {moon}')
records = re.findall(r'^K2 events=(\d+) commands=(\d+) controls=(\d+) rejected=(\d+)$', log, re.M)
if len(records) != 1:
    sys.exit(f'missing or duplicate K2 run: {records}')
for key, actual in zip(('Event', 'Command', 'Slot', 'Command'), records[0]):
    members = population[key]
    if not members or int(actual) != sum(1 << i for i in range(1, len(members)+1)):
        sys.exit(f'unknown or missing K2 coverage: {key} {members} mask={actual}')
for kind, members in population.items():
    print(f'K2 {kind} passed={len(members)} failed=0 unknown=0', *members)

roots = [int(sys.argv[2])] if len(sys.argv) == 3 else [1, 2]
actual = re.findall(r'^S1 root=(\d+) retry=(\d+) row=(\d+) ', log, re.M)
expected = [(str(root), str(retry), str(row)) for root in roots for retry in (0, 1) for row in range(5)]
if sorted(actual) != sorted(expected):
    sys.exit(f'unknown or missing S1 rows: {actual}')
print(f'S1 passed={len(actual)} failed=0 unknown=0')

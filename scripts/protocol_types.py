"""Discover the two wire vocabularies from MoonBit and Clang."""
import json
from pathlib import Path
import re
import subprocess
import sys


def moon_variants(source, kinds, prefix):
    # Resolve both types through the compiler, including private Command.
    definitions = json.loads(subprocess.check_output([
        'moon', 'ide', 'peek-def', *kinds, '--loc', source, '--json']))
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
        types[kind] = [prefix + '_' + re.fullmatch(r'  (\w+)(?:\(.*\))?', line)[1].upper()
                       for line in lines[2:-2]]
    if set(types) != set(kinds):
        sys.exit(f'unknown protocol types: {types}')
    return types


def c_variants(prefix):
    ast = json.loads(subprocess.check_output([
        'clang', '-std=c11', '-I' + str(Path.home()/'.moon/include'), '-Isrc/button_native',
        '-Xclang', '-ast-dump=json', '-fsyntax-only', '-x', 'c', 'platforms/shared/basis.h']))
    types = {}
    for node in ast['inner']:
        if node['kind'] != 'EnumDecl' or not node.get('name', '').startswith(prefix):
            continue
        name = node['name'][len(prefix):]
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

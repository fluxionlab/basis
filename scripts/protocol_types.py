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


# Every extension has its own mandatory trajectory. E1 exercises the first
# two events / three commands. W1 adds scroll and window. A2 covers toolbar gestures and themes. A3 covers font scale.
EDITOR_VOCABULARY = dict(
    EditorEvent=['EDITOR_SNAPSHOT', 'EDITOR_MOVE', 'EDITOR_SCROLL', 'EDITOR_DOWN',
                 'EDITOR_CANCEL', 'EDITOR_RELEASE', 'EDITOR_BACKGROUND', 'EDITOR_FOREGROUND',
                 'EDITOR_ACCENT', 'EDITOR_DARK', 'EDITOR_LIGHT', 'EDITOR_ACTIVATE', 'EDITOR_FONTSCALE',
                 'EDITOR_REQUEST', 'EDITOR_DECODED', 'EDITOR_BACKSTART', 'EDITOR_BACKPROGRESS',
                 'EDITOR_BACKCANCEL', 'EDITOR_BACKCOMMIT', 'EDITOR_OPENDRAWER'],
    EditorCommand=['EDITOR_ORDER', 'EDITOR_BOX', 'EDITOR_VALUE', 'EDITOR_WINDOW', 'EDITOR_TOOLBAR', 'EDITOR_ILLUSTRATION',
                   'EDITOR_NAVIGATION'])

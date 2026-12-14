"""Require the ordinary article entry in this run, even when other roots pass."""
from ast import literal_eval
import os
from pathlib import Path
import sys

lines = Path(sys.argv[1]).read_text().splitlines()
samples = [line for line in lines if line.startswith('Standalone article ')]
if samples != ['Standalone article rows=32 image=288x96 edits=1 actions=1 clean=1']:
    sys.exit(f'Missing or incorrect standalone article: {samples}')


def require(prefix, case):
    results = [item for line in lines if line.startswith(prefix)
               for item in literal_eval(line[len(prefix):])]
    if results.count(case) != 1:
        sys.exit(f'Missing or duplicate ordinary article case: {case}')


def navigation(source, count):
    for group, records in [('N1', count), ('N2', 36), ('N3', 60), ('N4', 156)]:
        prefix = f'K1/K2 {group} {source} passed={records} failed=0 unknown=0 ms/record='
        if sum(line.startswith(prefix) for line in lines) != 1:
            sys.exit(f'Missing or duplicate ordinary navigation gate: {source} {group}')


if sys.platform == 'darwin':
    require('XCTest discovered ', ('ArticleTests/testArticle', 'Passed'))
    require('XCTest discovered ', ('NavigationTests/testNavigation', 'Passed'))
    require('XCTest discovered ', ('WindowGestureTests/testArticleEdge', 'Passed'))
    navigation('ios', 28)
if os.environ.get('BASIS_ANDROID') == 'required':
    for phase in ('compiled', 'discovered'):
        require('articleTest ' + phase + ': ', ('lab.fluxion.basis.ArticleTest', 'article'))
        require('articleTest ' + phase + ': ', ('lab.fluxion.basis.NavigationTest', 'navigation'))
        require('articleTest ' + phase + ': ', ('lab.fluxion.basis.NavigationTest', 'overlayGeometry'))
        require('articleTest ' + phase + ': ', ('lab.fluxion.basis.SystemBackTest', 'ordinaryBack'))
    navigation('android', 28)
navigation('c11', 43)
print('Ordinary article passed=1 failed=0 unknown=0')

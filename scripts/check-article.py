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


if sys.platform == 'darwin':
    require('XCTest discovered ', ('ArticleTests/testArticle', 'Passed'))
if os.environ.get('BASIS_ANDROID') == 'required':
    for phase in ('compiled', 'discovered'):
        require('articleTest ' + phase + ': ', ('lab.fluxion.basis.ArticleTest', 'article'))
print('Ordinary article passed=1 failed=0 unknown=0')

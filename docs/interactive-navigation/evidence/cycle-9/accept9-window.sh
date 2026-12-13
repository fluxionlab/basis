#!/usr/bin/env bash
# One outer layout notification and one Insets notification in each order.
# During the first notification the other half still has the old dimensions.
set -euo pipefail
probe=$(mktemp "$PWD/_build/window-order.XXXXXX")
python3 - "$probe" <<'PY'
from pathlib import Path
import sys
src = Path('docs/interactive-navigation/evidence/cycle-9/overlay.sh').read_text()
def change(old, new):
    global src
    assert src.count(old) == 1
    src = src.replace(old, new)
change('before lost-detail lost-drawer wrong-height stale-margin current','before current')
change('for (boolean layout : new boolean[]{false,true})','for (boolean layout : new boolean[]{true})')
change('cases=32', 'cases=16')
change('            h.input(w,heightNow,0,10,w-390,20,ime,sizeFirst);','''
            int oldW = h.screen.width, oldH = h.screen.height;
            h.scheduled = false;
            WindowInsets next = new WindowInsets(0,20,2*(w-390),40,2*ime);
            if (!sizeFirst) h.screen.listener.apply(h.screen,next);
            h.screen.width = 2*w;
            h.screen.height = 2*heightNow;
            h.changed(oldW,oldH);
            if (sizeFirst) h.screen.listener.apply(h.screen,next);''')
change('if (i == 1 && !reverse && sizeFirst && layoutSignal)','if (i == 1 && !reverse)')
Path(sys.argv[1]).write_text(src)
PY
bash "$probe"

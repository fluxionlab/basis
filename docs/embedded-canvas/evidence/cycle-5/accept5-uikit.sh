#!/usr/bin/env bash
# Real UIKit response methods and bitmaps. Location is a deterministic test token.
set -eo pipefail
probe=$(mktemp "$PWD/_build/tmp/duplicate.XXXXXX")
trap 'rm -f "$probe"' EXIT
python3 - "$probe" <<'PY'
from pathlib import Path
import sys
source = Path('docs/embedded-canvas/evidence/cycle-4/accept4-ios.sh').read_text()
def patch(key, updated):
    global source
    assert source.count(key)==1
    source=source.replace(key,updated)
patch('XCTAssertTrue([h loseBoard]);','[h didReceiveMemoryWarning];')
patch('            if (end==CANVAS_UP)', '''            int calls = [h stat:CANVAS_CALLS];
            [board touchesBegan:press withEvent:nil];
            XCTAssertEqual(board.contacts,1u);
            XCTAssertEqual([h stat:CANVAS_CALLS],calls);
            [board touchesMoved:press withEvent:nil];
            XCTAssertEqual(h.kind,CANVAS_MOVE);
            XCTAssertEqual(h.response,x==56?7:0);
            XCTAssertEqual([h stat:CANVAS_CALLS],calls+1);
            if (end==CANVAS_UP)''')
patch('            XCTAssertEqual(board.contacts,0u);','''            [board touchesMoved:press withEvent:nil];
            [board touchesCancelled:press withEvent:nil];
            [board touchesEnded:press withEvent:nil];
            XCTAssertEqual([h stat:CANVAS_CALLS],calls+2);
            XCTAssertEqual(board.contacts,0u);''')
Path(sys.argv[1]).write_text(source.replace("ChartE2 accept4", "ChartE2 accept5"))
PY
bash "$probe"

#!/usr/bin/env bash
# Supplemental isolated iOS test. Keep serial with all other simulator runs.
set -euo pipefail
src="$PWD"
out=$(mktemp -d "$src/_build/accept8-UIKit.XXXXXX")
git archive HEAD scripts platforms/ios platforms/shared src/button_native src/app | tar -xf - -C "$out"
cd "$out"
python3 - <<'PY'
from pathlib import Path
path=Path("platforms/ios/EditorTests.m")
source=path.read_text()
a=source.index('- (UIEdgeInsets)editorSafeArea {',source.index('@implementation ArticleReplay'))
b=source.index('- (int32_t)editorFontScale',a)
source=source[:a]+'''
- (UIEdgeInsets)editorSafeArea {
    return UIEdgeInsetsMake(10,0,20,self.view.bounds.size.width-390);
}
- (CGFloat)editorKeyboardOverlap {
    return self.view.bounds.size.height == 300 ? 0 : self.view.bounds.size.height-280;
}
'''+source[b:]
a=source.index('    [self replay:n1')
b=source.index('\n}',a)
source=source[:a]+'''
    for (int height = 320; height <= 560; height += 240) {
        ArticleReplay *h = [ArticleReplay new];
        h.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
        h.view.frame = CGRectMake(0,0,390,300);
        [h beginAppearanceTransition:YES animated:NO];
        [window addSubview:h.view];
        [h endAppearanceTransition];
        XCTAssertTrue([h.preview accessibilityActivate] && [h flush]);
        [h.view layoutIfNeeded];
        XCTAssertTrue([h.detail beginBack] && [h.detail progressBack:0.5] && [h flush]);
        h.calls = 0;
        h.view.frame = CGRectMake(0,0,430,300);
        [h.view layoutIfNeeded];
        XCTAssertTrue([h flush]);
        [h.view layoutIfNeeded];
        XCTAssertEqual(h.calls,0);
        XCTAssertEqual(h.detail.sheet.frame.origin.x,215);
        XCTAssertEqual(CGRectGetMaxX(h.detail.openDrawer.frame),374);
        XCTAssertTrue([h.detail endBack:NO] && [h flush]);
        XCTAssertTrue([h.detail.openDrawer accessibilityActivate] && [h flush]);
        [h.view layoutIfNeeded];
        XCTAssertTrue([h.drawer beginBack] && [h.drawer progressBack:0.5] && [h flush]);
        XCTAssertEqual(h.drawer.sheet.transform.ty,145);
        h.calls = 0;
        h.view.frame=CGRectMake(0,0,430,height);
        [h.view layoutIfNeeded];
        XCTAssertTrue([h flush]);
        [h.view layoutIfNeeded];
        XCTAssertEqual(h.calls,0);
        XCTAssertEqual(h.drawer.sheet.transform.ty,135);
        XCTAssertEqual(h.drawer.sheet.bounds.size.height,270);
        XCTAssertTrue([h.drawer endBack:NO] && [h flush]);
        [h.view layoutIfNeeded];
        XCTAssertEqual(CGRectGetMaxY(h.drawer.sheet.frame),280);
        XCTAssertEqual([h.view hitTest:CGPointMake(48,42) withEvent:nil],h.drawer.back);
        XCTAssertTrue([h close]);
        [h.view removeFromSuperview];
    }'''+source[b:]
path.write_text(source)
p=Path('scripts/test-ios.sh')
script=p.read_text().replace('tests+=(-only-testing:BasisUITests)','tests=(-only-testing:BasisTests/NavigationTests/testNavigation)')
p.write_text(script[:script.index('        bundle=')] + script[script.index('    fi\n    product='):])
PY
bash scripts/test-ios.sh "$src/_build/hosts/article/button_native.c" article

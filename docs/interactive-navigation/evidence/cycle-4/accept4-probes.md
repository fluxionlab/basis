# c4 独立反例

在干净克隆 `b867e71` 上使用本轮普通 article 的 `_build/hosts/article/button_native.c`。原有 [门禁和负例](accept4-gates.txt) 均通过。这里单独使用真实 UIKit 窗口和相同的归档生成物。两次探针的 xcodebuild 都退出 65，均已进入目标断言。任务起点 `29b21f5` 没有抽屉和详情，见 [首切基线](../cycle-1/baseline.txt)。

## 复跑方法

在仓库根完成原门禁后执行。把下文第一个或第二个 Objective-C 片段单独保存至 `_build/extra.m`，每次从干净源码制作探针。按原 runner 的普通 article 配置仅选择 `ArticleTests/testArticle`。原门禁中的全部测试发现与覆盖要求保持不变。测试插入位置在已经输入「好」并确认原字段仍为第一响应者之后。原先的固定 N2 分帧驱动打开抽屉、启动返回，且键盘重叠为 0。

```bash
set -eu
repo="$PWD"
probe=$(mktemp -d "$PWD/_build/accept-n2.XXXXXX")
git archive HEAD scripts platforms/ios platforms/shared src/button_native src/app | tar -xf - -C "$probe"
cp _build/extra.m "$probe/"
cd "$probe"
python3 - <<'PYTHON'
from pathlib import Path
p=Path('platforms/ios/EditorTests.m')
s=p.read_text()
i=s.index("    // Drop the ordinary root")
p.write_text(s[:i]+Path('extra.m').read_text()+'\n'+s[i:])
p=Path('scripts/test-ios.sh')
s=p.read_text().replace('tests+=(-only-testing:BasisUITests)','tests=(-only-testing:BasisTests/ArticleTests/testArticle)')
p.write_text(s[:s.index('        bundle=')]+'    fi\ndone\n')
PYTHON
rc=0
bash scripts/test-ios.sh "$repo/_build/hosts/article/button_native.c" article || rc=$?
xcrun xcresulttool get log --type action --path _build/hosts/run.*/tests.xcresult > traces.json
python3 - <<'PYTHON'
import json
def walk(o):
    if isinstance(o,dict):
        if 'testName' in o:
            for line in o.get('emittedOutput','').splitlines():
                if 'N2 ' in line or ': error: -[ArticleTests' in line: print(line)
        else:
            for v in o.values(): walk(v)
    if isinstance(o,list):
        for v in o: walk(v)
walk(json.load(open('traces.json')))
PYTHON
exit "$rc"
```

## IN-C4-01 详情在被覆盖时收到终结

用原生按钮的辅助激活与普通边缘识别器所用的 `routeEdge` 入口。先由「文章信息」排入打开抽屉。同一轮主线程即使又收到详情边缘开始，待抽屉关闭后，详情返回仍须可操作。例 0 无手势，例 1 在覆盖前取消，例 2–5 在覆盖后分别取消、失败、短拖结束和长拖结束。若原手势从未获准开始，也不要求它继续。失败后手动结束只为让同一窗口继续下一组，正常用户不应需要补发终结。

```objc
    self.continueAfterFailure = YES;
    for (int variant=0; variant<6; ++variant) {
        XCTAssertTrue([host.preview accessibilityActivate]);
        XCTAssertTrue([host flush]);
        [host.view layoutIfNeeded];
        ArticleDetail *d = host.detail;
        XCTAssertTrue([d.openDrawer accessibilityActivate]);
        BOOL started = variant != 0 && [d routeEdge:UIGestureRecognizerStateBegan translation:CGPointZero];
        if (variant==1 && started) XCTAssertTrue([d routeEdge:UIGestureRecognizerStateCancelled translation:CGPointZero]);
        XCTAssertTrue([host flush]);
        [host.view layoutIfNeeded];
        BOOL covered = host.drawer != nil;
        BOOL terminal = NO;
        if (variant >= 2 && started) {
            UIGestureRecognizerState ends[] = {UIGestureRecognizerStateCancelled, UIGestureRecognizerStateFailed,
                UIGestureRecognizerStateEnded, UIGestureRecognizerStateEnded};
            terminal = [d routeEdge:ends[variant-2] translation:CGPointMake(variant==5?d.bounds.size.width:0,0)];
        }
        if (covered) {
            XCTAssertTrue([host.drawer.back accessibilityActivate]);
            XCTAssertTrue([host flush]);
            XCTAssertNil(host.drawer);
            XCTAssertEqual(host.detail, d);
        }
        int before = [host stat:EDITOR_CLOSES];
        BOOL action = [d.back accessibilityActivate];
        XCTAssertTrue([host flush]);
        NSLog(@"N2 extra variant=%d began=%d covered=%d terminal=%d action=%d closed=%d detail=%d",variant,started,covered,terminal,action,[host stat:EDITOR_CLOSES]-before,host.detail!=nil);
        XCTAssertNil(host.detail, @"variant=%d the detail must be closable after dismissing the drawer", variant);
        if (host.detail) {
            [d endBack:NO];
            XCTAssertTrue([host flush]);
            XCTAssertTrue([d.back accessibilityActivate]);
            XCTAssertTrue([host flush]);
            XCTAssertNil(host.detail);
        }
    }
    self.continueAfterFailure = NO;
```

```text
N2 extra variant=0 began=0 covered=1 terminal=0 action=1 closed=1 detail=0
N2 extra variant=1 began=1 covered=1 terminal=0 action=1 closed=1 detail=0
N2 extra variant=2 began=1 covered=1 terminal=0 action=1 closed=0 detail=1
N2 extra variant=3 began=1 covered=1 terminal=0 action=1 closed=0 detail=1
N2 extra variant=4 began=1 covered=1 terminal=0 action=1 closed=0 detail=1
N2 extra variant=5 began=1 covered=1 terminal=0 action=1 closed=0 detail=1
EditorTests.m:96 XCTAssertNil(host.detail) failed, variants 2, 3, 4, 5
```

这里的 `terminal=0` 在例 0–1 表示没有在覆盖后发送终结，在例 2–5 表示发送被拒。覆盖期拒绝旧事件本身正确。问题在于回到详情后按钮激活虽返回真，关闭计数没有变化，详情也没有卸载。普通边缘开始、进度、终结均路由到同一局部事务，`beginBack` 遇到非零活动号拒绝开始，`open:` 同样受阻。

## IN-C4-02 停靠键盘与抽屉可达性

首次在上述六组之后观测到高度 340 时键盘顶边为 534，整个按钮落在 566–614。单独冷启复测，用 224 作对照。沿用仓库 `EditorTests.m` 已有的停靠输入视图方式。只向第一响应者提供真实 UIInputView，等系统导线和列表底边稳定，未注入视口、按钮框或键盘遮挡。关闭项的探针断言检查静止状态。

```objc
    self.continueAfterFailure = YES;
    for (int height=224; height<=340; height+=116) {
    first.inputView = [[UIInputView alloc] initWithFrame:CGRectMake(0,0,host.view.bounds.size.width,height) inputViewStyle:UIInputViewStyleKeyboard];
    [first reloadInputViews];
    NSPredicate *show = [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
        CGFloat y=CGRectGetMinY(host.view.keyboardLayoutGuide.layoutFrame);
        return y>0 && y<=host.view.bounds.size.height-height+1 && y>=host.view.bounds.size.height-height-1 && fabs(CGRectGetMaxY(host.column.frame)-y)<1;
    }];
    [self expectationForPredicate:show evaluatedWithObject:host handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    XCTAssertTrue([host.preview accessibilityActivate]);
    XCTAssertTrue([host flush]);
    [host.view layoutIfNeeded];
    XCTAssertTrue([host.detail.openDrawer accessibilityActivate]);
    XCTAssertTrue([host flush]);
    [host.view layoutIfNeeded];
    NSPredicate *settled = [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
        return host.drawer.back.window && !host.scheduled;
    }];
    [self expectationForPredicate:settled evaluatedWithObject:host handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    CGRect closeRect=[host.drawer.back convertRect:host.drawer.back.bounds toView:host.view];
    CGFloat keyboardY=CGRectGetMinY(host.view.keyboardLayoutGuide.layoutFrame);
    NSLog(@"N2 docked view=%.1f guide=%.1f listBottom=%.1f close=%.1f..%.1f focus=%d",host.view.bounds.size.height,keyboardY,CGRectGetMaxY(host.column.frame),CGRectGetMinY(closeRect),CGRectGetMaxY(closeRect), first.isFirstResponder);
    XCTAssertLessThanOrEqual(CGRectGetMaxY(closeRect),keyboardY+0.5, @"drawer close must be accessible above the keyboard");
    XCTAssertTrue([host.drawer.back accessibilityActivate]); XCTAssertTrue([host flush]);
    XCTAssertTrue([host.detail.back accessibilityActivate]); XCTAssertTrue([host flush]);
    }
    self.continueAfterFailure = NO;
```

```text
2026-12-13 11:30:01.021483+0800 Basis[74733:76740603] N2 docked view=874.0 guide=650.0 listBottom=650.0 close=566.0..614.0 focus=1
2026-12-13 11:30:03.079505+0800 Basis[74733:76740603] N2 docked view=874.0 guide=534.0 listBottom=534.0 close=566.0..614.0 focus=1
92: error: -[ArticleTests testArticle] : ((CGRectGetMaxY(closeRect)) less than or equal to (keyboardY+0.5)) failed: ("614") is greater than ("534.5") - drawer close must be accessible above the keyboard
```

两次窗口高度一致。高度 224 时关闭项仍可见，高度 340 时整个抽屉位于键盘下方，无法触及按钮或起拖区域。两次均保留第一响应者。测试最后的直接辅助激活只用于还原现场，不能证明遮挡时可触摸。该问题与同帧手势的反例各自成立。

## 同类核对

- [UIKit](../../../../platforms/ios/Counter.m) 的 `beginBack`、`endBack:`、`open:`、`applyNavigation:` 和 `sendBack:detail:transaction:progress:`，以及 [Android](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/ArticleDetail.java) 的 `begin`、`end`、`cover`、触摸与系统回调均要考虑同一逻辑页被临时覆盖后再恢复。两端都有局部活动号，发送被拒时不会清除。Android 还另有指针和预测状态。关闭按钮本身将开始与终结连续发送，单独关闭不遗留待结束的手势。抽屉没有再上层开页，直接卸载时两端都走 detach。当前仅详情在被覆盖后会被原样恢复。
- [UIKit 的 layoutSubviews](../../../../platforms/ios/Counter.m) 将抽屉锚定到整个窗口底部，只用安全区上边控制高度。[Android Activity](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java) 的普通图文根选择 SOFT_INPUT_ADJUST_NOTHING，已经将 IME 传给列表。[ArticleDetail](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/ArticleDetail.java) 使用 Gravity.BOTTOM、窗口高度和上边距，未计算 IME。详情返回和打开抽屉的按钮位于上方，不是本次底部遮挡者。覆盖前后与大小变化时都应核对可用区域。Android 同类证据为代码和编译结果，未作设备实测。

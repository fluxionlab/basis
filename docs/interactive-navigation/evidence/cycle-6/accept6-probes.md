# c6 独立复验的附加输入

主门禁使用仓内干净克隆 `_build/accept-n6` 的 `122a21e`，产品与 `c9b723a` 相同。按[复跑说明](run.md)使用依赖和工具。下列独立探针只在克隆的 `_build` 副本内生成输入，产品代码原样使用。模拟器任务串行。下面三个脚本分别存入 `_build/review/overlap.sh`、`_build/review/variants.sh` 和 `_build/review/records.py`。从克隆根目录执行。

## iOS 同区域横拖与下拖

用本次真实 article 归档和窗口。从归一化 (0.005, 0.70) 起拖。此处位于抽屉内且在左边缘，两个识别器同时有机会接管。每轴先在半程内松手，确认仍是模态且背景不可达，再过半松手，只退抽屉。通过返回按钮回到预览。仅在这个额外探针里选取两个新增用例，正式套件仍由原脚本按产物发现。

`bash _build/review/overlap.sh` 退出 0。iPhone 18 Pro 模拟器，iOS 27.2。下列结果依次为总数、通过、失败、跳过、运行警告和失败名称。

`[2, 2, 0, 0, [], []]`

```bash
set -euo pipefail
src="$PWD"
run=$(mktemp -d "$PWD/_build/c6-overlap.XXXXXX")
git archive HEAD scripts platforms/ios platforms/shared src/button_native src/app | tar -xf - -C "$run"
cd "$run"
python3 - <<'PY'
from pathlib import Path
p = Path("scripts/test-ios.sh")
s = p.read_text().replace("tests=(-only-testing:BasisTests)","tests=(-only-testing:BasisUITests)")
s = s.replace('tests+=(-only-testing:BasisUITests)',':')
p.write_text(s[:s.index("        bundle=")]+'    fi\ndone\n')
p=Path('platforms/ios/WindowGestureTests.m')
s=p.read_text().split('@implementation WindowGestureTests')[0]+'@implementation WindowGestureTests\n'
for axis in ['Edge','Drag']:
    s += """
- (void)testOverlapAXIS {
    XCUIApplication *app = [XCUIApplication new];
    [app launch];
    XCUIElement *preview=app.buttons[@"预览"], *info=app.buttons[@"文章信息"];
    XCUIElement *close=app.buttons[@"关闭抽屉"], *back=app.buttons[@"返回列表"];
    XCTAssertTrue([preview waitForExistenceWithTimeout:5]);
    [preview tap];
    XCTAssertTrue([info waitForExistenceWithTimeout:5]);
    [info tap];
    XCTAssertTrue([close waitForExistenceWithTimeout:5]);
    XCUICoordinate *start=[app coordinateWithNormalizedOffset:CGVectorMake(0.005, 0.70)];
    [start pressForDuration:0.1 thenDragToCoordinate:
        [start coordinateWithOffset:CGVectorMake(SHORT)]];
    XCTAssertTrue(close.isHittable);
    XCTAssertFalse(info.exists || preview.exists || back.exists);
    [start pressForDuration:0.1 thenDragToCoordinate:
        [start coordinateWithOffset:CGVectorMake(LONG)]];
    XCTAssertTrue([info waitForExistenceWithTimeout:5]);
    XCTAssertTrue(back.isHittable);
    XCTAssertFalse(close.exists || preview.exists);
    [back tap];
    XCTAssertTrue([preview waitForExistenceWithTimeout:5]);
    [app terminate];
}
""".replace('AXIS',axis).replace('SHORT','125, 32' if axis=='Edge' else '35, 110').replace('LONG','275, 60' if axis=='Edge' else '60, 200')
p.write_text(s+'@end\n')
PY
code=0
bash scripts/test-ios.sh "$src/_build/hosts/article/button_native.c" article >out.log 2>&1 || code=$?
tail -12 out.log
echo "overlap exit=$code"
xcrun xcresulttool get test-results summary --path _build/hosts/run.*/tests.xcresult
exit "$code"
```

另用 `bash "$e/scroll.sh" 29b21f5` 在同一模拟器重跑没有导航的任务基线。退出 65。两处先按 0.1 秒再拖的附加检查仍无法满足「插图从辅助遍历中消失」的假设，两处 0.01 秒直接滑动都满足。这与[当前版本](current-scroll.txt)结果一致，不将失败记作通过。附加探针没有证明系统输入框应如何处理按住后的选区或滚动操作。Q-06 要求的直接滑动和手势接管另在正式套件和上述探针核实。

`[4, 2, 2, 0, [], ['testScroll0', 'testScroll2']]`

## Android 触摸与系统回调交错

仅对真实 Java 事件处理方法做分支诊断，沿用 [dispatch.sh](dispatch.sh) 最小环境。按各版本 Activity 的 onPause 调用中断。设备回调、KEYCODE_BACK、窗口、实际触觉和读屏均待[设备验证](run.md#门禁与分级移交)。先用 `f3dd498` 的实际源码和旧的所有权门禁。原门禁返回 0，两套产物无违规。原始十例退出 1，逐行等于[修前记录](android-red.txt)。额外双层各七例要求微抖后正向拖动一次确认，反向和错轴后转正均不确认，中断后旧回调不响应，预测接管后的旧抬起不能抢走终结。进一步核对输出中的开始、进度、取消与确认顺序。两层合计旧代码 6 处违例，当前代码全部符合。最初提取旧例时遗漏了诊断脚本，未执行判定，补齐后两版均从相同入口取证。

```bash
e=docs/interactive-navigation/evidence/cycle-6
before=$(mktemp -d "$PWD/_build/review/pre.XXXXXX")
git archive f3dd498 platforms/android/app/src/main scripts | tar -xf - -C "$before"
mkdir -p "$before/_build" "$before/$e"
cp "$e/dispatch.sh" "$before/$e/"
here="$PWD"
(cd "$before" && bash scripts/check-android-owners.sh)
(cd "$before" && bash "$e/dispatch.sh") # exit 1
(cd "$before" && bash "$here/_build/review/variants.sh") # exit 1
bash _build/review/variants.sh
```

```bash
set -euo pipefail
tmp=$(mktemp -d "$PWD/_build/c6-other.XXXXXX")
python3 - "$tmp" <<'PY'
from pathlib import Path
import sys
base=Path("docs/interactive-navigation/evidence/cycle-6/dispatch.sh").read_text()
a=base.index('            for(String name:new String[]')
b=base.index('        if(failures>0)',a)
body="""
            for(String name:new String[]{"noise","reverse","lock","interrupted-gesture","interrupted-touch","stale-after-restart","take-over-before-up"}){
                Host h=new Host();
                ArticleDetail d=new ArticleDetail(h,drawer);
                var old=(ArticleDetail.PredictiveBack)d.system;
                System.out.print("drawer="+drawer+" "+name);
                float x=drawer?145:5,y=drawer?560:200;
                float dx=drawer?0:205,dy=drawer?165:0;
                if(name.equals("interrupted-gesture")||name.equals("stale-after-restart")){
                    old.onBackStarted(new BackEvent(0));
                    old.onBackProgressed(new BackEvent(0.8f));
                    d.interrupt();
                    if(name.equals("interrupted-gesture")) old.onBackInvoked();
                    else {
                        var next=(ArticleDetail.PredictiveBack)d.system;
                        next.onBackStarted(new BackEvent(0));
                        old.onBackProgressed(new BackEvent(0.99f));
                        old.onBackInvoked();
                        next.onBackCancelled();
                    }
                } else {
                    d.dispatchTouchEvent(new MotionEvent(0,x,y));
                    if(name.equals("noise")) d.dispatchTouchEvent(new MotionEvent(2,x+3,y-4));
                    if(name.equals("reverse")) d.dispatchTouchEvent(new MotionEvent(2,x-dx/5,y-dy/5));
                    if(name.equals("lock")) d.dispatchTouchEvent(new MotionEvent(2,x+dy/4,y+dx/4));
                    d.dispatchTouchEvent(new MotionEvent(2,x+dx,y+dy));
                    if(name.equals("interrupted-touch")) {
                        d.interrupt();
                        old.onBackInvoked();
                    }
                    if(name.equals("take-over-before-up")){
                        old.onBackStarted(new BackEvent(0));
                        old.onBackProgressed(new BackEvent(0.25f));
                    }
                    d.dispatchTouchEvent(new MotionEvent(1,x+dx,y+dy));
                    if(name.equals("take-over-before-up"))old.onBackCancelled();
                }
                int expected=name.equals("noise")?1:0;
                if(h.commits!=expected)failures++;
                System.out.println(" commits="+h.commits+" expected="+expected);
            }
        }
"""
activity=Path("platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java").read_text()
call=activity.split('void onPause() {',1)[1].split('host.top() != null) host.top().',1)[1].split(';',1)[0]
assert call in ('interrupt()', 'end(false)')
body=body.replace('d.interrupt();','d.'+call+';')
Path(sys.argv[1],"run.sh").write_text(base[:a]+body+base[b:])
PY
bash "$tmp/run.sh"
```

```text
drawer=false noise 16/1 17/1 17/1 19/1 commits=1 expected=1
drawer=false reverse 16/1 17/1 17/1 19/1 commits=1 expected=0
drawer=false lock 16/1 17/1 17/1 19/1 commits=1 expected=0
drawer=false interrupted-gesture 16/1 17/1 18/1 commits=0 expected=0
drawer=false interrupted-touch 16/1 17/1 18/1 16/2 19/2 commits=1 expected=0
drawer=false stale-after-restart 16/1 17/1 18/1 commits=0 expected=0
drawer=false take-over-before-up 16/1 17/1 18/1 16/2 17/2 18/2 commits=0 expected=0
drawer=true noise 16/1 17/1 17/1 19/1 commits=1 expected=1
drawer=true reverse 16/1 17/1 17/1 19/1 commits=1 expected=0
drawer=true lock 16/1 17/1 17/1 19/1 commits=1 expected=0
drawer=true interrupted-gesture 16/1 17/1 18/1 commits=0 expected=0
drawer=true interrupted-touch 16/1 17/1 18/1 16/2 19/2 commits=1 expected=0
drawer=true stale-after-restart 16/1 17/1 18/1 commits=0 expected=0
drawer=true take-over-before-up 16/1 17/1 18/1 16/2 17/2 18/2 commits=0 expected=0
Exception in thread "main" java.lang.AssertionError: 6 invalid outcomes
	at Probe.main(Probe.java:219)
```

```text
drawer=false noise 16/1 17/1 19/1 commits=1 expected=1
drawer=false reverse 16/1 18/1 commits=0 expected=0
drawer=false lock 16/1 18/1 commits=0 expected=0
drawer=false interrupted-gesture 16/1 17/1 18/1 commits=0 expected=0
drawer=false interrupted-touch 16/1 17/1 18/1 commits=0 expected=0
drawer=false stale-after-restart 16/1 17/1 18/1 16/2 18/2 commits=0 expected=0
drawer=false take-over-before-up 16/1 17/1 18/1 16/2 17/2 18/2 commits=0 expected=0
drawer=true noise 16/1 17/1 19/1 commits=1 expected=1
drawer=true reverse 16/1 18/1 commits=0 expected=0
drawer=true lock 16/1 18/1 commits=0 expected=0
drawer=true interrupted-gesture 16/1 17/1 18/1 commits=0 expected=0
drawer=true interrupted-touch 16/1 17/1 18/1 commits=0 expected=0
drawer=true stale-after-restart 16/1 17/1 18/1 16/2 18/2 commits=0 expected=0
drawer=true take-over-before-up 16/1 17/1 18/1 16/2 17/2 18/2 commits=0 expected=0
```

## 五路记录比对与负例

执行 `python3 _build/review/records.py`。首次比较包含旧文件的一行说明，未进行扰动。两边均只提取 N1、N2 的 frame 和 exit 行后，本轮五路各 28 + 36 条与原始记录逐字一致，另有四路各 15 条交接由正式判定器核对。依次错换事务号、取消时增发反馈、退出未清理、返回中滚动偏移跳变。再对 iOS 错报普通手势接管次数。21 项均在预期断言退出 1，最后一项判未知，其余均判失败。

```python
from pathlib import Path
import subprocess, sys
review=Path('_build/review')
base=Path('docs/interactive-navigation/evidence')
ci=Path('_build/c6-ci.log').read_text()
hosts={}
for i, backend in enumerate(['native','js','wasm-gc'],4):
    hosts[backend]=('moon',ci.split(f'==> [{i}/7]',1)[1].split(f'==> [{i+1}/7]',1)[0].split('MoonBit discovery passed=',1)[0])
for key,path in [('c11','roundtrip'),('ios','ios')]:
    hosts[key]=(key,Path(f'_build/hosts/article/{path}.txt').read_text())
for key,(src,text) in hosts.items():
    for group,refs in [('N1',('cycle-1/n1-frames.txt','cycle-3/ios-frames.txt')),('N2',('cycle-4/memory-frames.txt','cycle-4/ios-frames.txt'))]:
        ref=base/refs[src=='ios']
        orig=[s for s in ref.read_text().splitlines() if s.startswith((group+' frame',group+' exit'))]
        act=[x for x in text.splitlines() if x.startswith((group+' frame',group+' exit'))]
        print(f'{key} {group} frames={len(act)} compare={ref} identical={act==orig}')
        assert act==orig
    cases=[('N2 frame cap=1 step=12 ','page=1,3,50','page=1,2,50','wrong presentation'),
           ('N2 frame cap=0 step=13 ','feedback=0','feedback=1','wrong presentation'),
           ('N2 exit cap=1 ','clean=1','clean=0','wrong exit'),
           ('N1 frame cap=1 step=10 ','offset=0','offset=1','wrong presentation')]
    if src=='ios':
        cases+= [('Article back route=2','starts=7','starts=6','incorrect ordinary back routes')]
    for prefix,old,new,reason in cases:
        exact,=[s for s in text.splitlines() if s.startswith(prefix)]
        assert old in exact
        candidate=review/f'{key}.invalid'
        candidate.write_text(text.replace(exact, exact.replace(old,new)))
        res=subprocess.run([sys.executable,'scripts/check-navigation.py',src,candidate],text=True,capture_output=True)
        print(f'{key} {prefix.strip()} exit={res.returncode} {res.stderr.strip().split(", expected")[0][:150]}')
        assert res.returncode==1 and reason in res.stderr
```

```text
native N1 frames=28 compare=docs/interactive-navigation/evidence/cycle-1/n1-frames.txt identical=True
native N2 frames=36 compare=docs/interactive-navigation/evidence/cycle-4/memory-frames.txt identical=True
native N2 frame cap=1 step=12 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N2 frame cap=1 step=12 op=17 calls=1 mask=128 flags=1 page=1,2,50,0,4 drawer=3,160 feedback=
native N2 frame cap=0 step=13 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N2 frame cap=0 step=13 op=18 calls=1 mask=128 flags=1 page=1,0,0,0,4 drawer=3,0 feedback=1 o
native N2 exit cap=1 exit=1 navigation passed=0 failed=1 unknown=0 wrong exit N2 exit cap=1 clean=0 retired=2 feedback=3
native N1 frame cap=1 step=10 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=1 step=10 op=17 calls=1 mask=128 flags=1 page=1,2,50,195,4 feedback=0 offset=1
js N1 frames=28 compare=docs/interactive-navigation/evidence/cycle-1/n1-frames.txt identical=True
js N2 frames=36 compare=docs/interactive-navigation/evidence/cycle-4/memory-frames.txt identical=True
js N2 frame cap=1 step=12 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N2 frame cap=1 step=12 op=17 calls=1 mask=128 flags=1 page=1,2,50,0,4 drawer=3,160 feedback=
js N2 frame cap=0 step=13 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N2 frame cap=0 step=13 op=18 calls=1 mask=128 flags=1 page=1,0,0,0,4 drawer=3,0 feedback=1 o
js N2 exit cap=1 exit=1 navigation passed=0 failed=1 unknown=0 wrong exit N2 exit cap=1 clean=0 retired=2 feedback=3
js N1 frame cap=1 step=10 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=1 step=10 op=17 calls=1 mask=128 flags=1 page=1,2,50,195,4 feedback=0 offset=1
wasm-gc N1 frames=28 compare=docs/interactive-navigation/evidence/cycle-1/n1-frames.txt identical=True
wasm-gc N2 frames=36 compare=docs/interactive-navigation/evidence/cycle-4/memory-frames.txt identical=True
wasm-gc N2 frame cap=1 step=12 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N2 frame cap=1 step=12 op=17 calls=1 mask=128 flags=1 page=1,2,50,0,4 drawer=3,160 feedback=
wasm-gc N2 frame cap=0 step=13 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N2 frame cap=0 step=13 op=18 calls=1 mask=128 flags=1 page=1,0,0,0,4 drawer=3,0 feedback=1 o
wasm-gc N2 exit cap=1 exit=1 navigation passed=0 failed=1 unknown=0 wrong exit N2 exit cap=1 clean=0 retired=2 feedback=3
wasm-gc N1 frame cap=1 step=10 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=1 step=10 op=17 calls=1 mask=128 flags=1 page=1,2,50,195,4 feedback=0 offset=1
c11 N1 frames=28 compare=docs/interactive-navigation/evidence/cycle-1/n1-frames.txt identical=True
c11 N2 frames=36 compare=docs/interactive-navigation/evidence/cycle-4/memory-frames.txt identical=True
c11 N2 frame cap=1 step=12 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N2 frame cap=1 step=12 op=17 calls=1 mask=128 flags=1 page=1,2,50,0,4 drawer=3,160 feedback=
c11 N2 frame cap=0 step=13 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N2 frame cap=0 step=13 op=18 calls=1 mask=128 flags=1 page=1,0,0,0,4 drawer=3,0 feedback=1 o
c11 N2 exit cap=1 exit=1 navigation passed=0 failed=1 unknown=0 wrong exit N2 exit cap=1 clean=0 retired=2 feedback=3
c11 N1 frame cap=1 step=10 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=1 step=10 op=17 calls=1 mask=128 flags=1 page=1,2,50,195,4 feedback=0 offset=1
ios N1 frames=28 compare=docs/interactive-navigation/evidence/cycle-3/ios-frames.txt identical=True
ios N2 frames=36 compare=docs/interactive-navigation/evidence/cycle-4/ios-frames.txt identical=True
ios N2 frame cap=1 step=12 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N2 frame cap=1 step=12 op=17 calls=1 mask=128 flags=1 page=1,2,50,0,4 drawer=3,160 feedback=
ios N2 frame cap=0 step=13 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N2 frame cap=0 step=13 op=18 calls=1 mask=128 flags=1 page=1,0,0,0,4 drawer=3,0 feedback=1 o
ios N2 exit cap=1 exit=1 navigation passed=0 failed=1 unknown=0 wrong exit N2 exit cap=1 clean=0 retired=2 feedback=3
ios N1 frame cap=1 step=10 exit=1 navigation passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=1 step=10 op=17 calls=1 mask=128 flags=1 page=1,2,50,195,4 feedback=0 offset=1
ios Article back route=2 exit=1 navigation passed=0 failed=0 unknown=1 missing or incorrect ordinary back routes ['Article back route=0 starts=6 removed=1', 'Article back route=1 sta
```

## Android 编译产物的附加故障

从 `122a21e` 单独导出 scripts 和 platforms/android/app/src/main，每项还原后再改一处。保留原始 API 35 编译配置，执行 `bash scripts/check-android-owners.sh`。第一次准备副本时路径变量与 zsh 同名，未执行测试，更名后重新建副本取证。三项均通过编译后在目标检查退出 1。

|输入|检查器报告|
|---|---|
|CounterActivity 中 onPause 的 interrupt() 改回 end(false)|missing listeners [CounterActivity.onPause interrupt]|
|在 Host.playFeedback 重复实际的 performHapticFeedback 调用|CounterActivity$Host.playFeedback performHapticFeedback|
|ArticleDetail 预测接收者的 else super.onBackInvoked() 改成直接返回|missing listeners [ArticleDetail$PredictiveBack.onBackInvoked onBackInvoked]|

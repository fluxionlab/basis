# c3 独立抽查

## 逐帧负对照

将本圈 `bash scripts/ci.sh` 三个后端的详细测试输出分别截到各自的 `MoonBit discovery` 行之前。另取当次 `_build/hosts/article/{roundtrip,ios}.txt`。对每份原始输出执行五次 `python3 scripts/check-navigation.py <moon|c11|ios> <日志>` 取每条耗时中位。再从原始输出分别更改一次第一个半程的事务 1 为 2、首次开页偏移 0 为 1、无触觉退出的反馈 0 为 1。以下为计时、非零退出码与拒绝原因。最初按测试发现行切分时混入前一目标的判定器汇总，JS 被识别为多余行。按上述完整分段重取本次原始日志后重新核对全部五路。

```text
native ms/record [15.132, 15.274, 15.283, 15.27, 15.503] median 15.274
native 1 N1 passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=0 step=6 op=17 calls=1 mask=128 flags=1 page=1,2,50,195,4 feedback=0 offset=0, expected N1 frame cap=0 step=6 op=17 calls=1 mask=128 flags=1 page=1,1,50,195,4 feedback=0 offset=0
native 1 N1 passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=0 step=4 op=6 calls=1 mask=160 flags=1 page=1,0,0,0,4 feedback=0 offset=1, expected N1 frame cap=0 step=4 op=6 calls=1 mask=160 flags=1 page=1,0,0,0,4 feedback=0 offset=0
native 1 N1 passed=0 failed=1 unknown=0 wrong exit N1 exit cap=0 clean=1 retired=2 feedback=1
js ms/record [14.871, 15.916, 15.412, 14.8, 14.518] median 14.871
js 1 N1 passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=0 step=6 op=17 calls=1 mask=128 flags=1 page=1,2,50,195,4 feedback=0 offset=0, expected N1 frame cap=0 step=6 op=17 calls=1 mask=128 flags=1 page=1,1,50,195,4 feedback=0 offset=0
js 1 N1 passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=0 step=4 op=6 calls=1 mask=160 flags=1 page=1,0,0,0,4 feedback=0 offset=1, expected N1 frame cap=0 step=4 op=6 calls=1 mask=160 flags=1 page=1,0,0,0,4 feedback=0 offset=0
js 1 N1 passed=0 failed=1 unknown=0 wrong exit N1 exit cap=0 clean=1 retired=2 feedback=1
wasm-gc ms/record [15.394, 14.555, 14.675, 15.388, 15.617] median 15.388
wasm-gc 1 N1 passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=0 step=6 op=17 calls=1 mask=128 flags=1 page=1,2,50,195,4 feedback=0 offset=0, expected N1 frame cap=0 step=6 op=17 calls=1 mask=128 flags=1 page=1,1,50,195,4 feedback=0 offset=0
wasm-gc 1 N1 passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=0 step=4 op=6 calls=1 mask=160 flags=1 page=1,0,0,0,4 feedback=0 offset=1, expected N1 frame cap=0 step=4 op=6 calls=1 mask=160 flags=1 page=1,0,0,0,4 feedback=0 offset=0
wasm-gc 1 N1 passed=0 failed=1 unknown=0 wrong exit N1 exit cap=0 clean=1 retired=2 feedback=1
c11 ms/record [16.054, 15.234, 15.485, 16.373, 15.266] median 15.485
c11 1 N1 passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=0 step=6 op=17 calls=1 mask=128 flags=1 page=1,2,50,195,4 feedback=0 offset=0, expected N1 frame cap=0 step=6 op=17 calls=1 mask=128 flags=1 page=1,1,50,195,4 feedback=0 offset=0
c11 1 N1 passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=0 step=4 op=6 calls=1 mask=160 flags=1 page=1,0,0,0,4 feedback=0 offset=1, expected N1 frame cap=0 step=4 op=6 calls=1 mask=160 flags=1 page=1,0,0,0,4 feedback=0 offset=0
c11 1 N1 passed=0 failed=1 unknown=0 wrong exit N1 exit cap=0 clean=1 retired=2 feedback=1
ios ms/record [24.023, 23.629, 24.082, 25.085, 23.97] median 24.023
ios 1 N1 passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=0 step=6 op=17 calls=1 mask=128 flags=1 page=1,2,50,195,4 feedback=0 offset=0, expected N1 frame cap=0 step=6 op=17 calls=1 mask=128 flags=1 page=1,1,50,195,4 feedback=0 offset=0
ios 1 N1 passed=0 failed=1 unknown=0 wrong presentation N1 frame cap=0 step=4 op=6 calls=1 mask=160 flags=1 page=1,0,0,0,4 feedback=0 offset=1, expected N1 frame cap=0 step=4 op=6 calls=1 mask=160 flags=1 page=1,0,0,0,4 feedback=0 offset=0
ios 1 N1 passed=0 failed=1 unknown=0 wrong exit N1 exit cap=0 clean=1 retired=2 feedback=1
```

## 真实 UIKit 边界

仓内另从 `9dbb286` 归档 scripts、platforms/{ios,shared}、src/{button_native,app}。只为独立探针在 `platforms/ios/EditorTests.m` 的普通 ArticleTests/testArticle 中，紧邻 “Drop the ordinary root” 注释前插入下段。沿用本次干净检出产出的 article/button_native.c，按 test-ios.sh 的 article 配置只执行这一个 XCTest。此处未改产品代码。完整测试发现、全套入口及原始 N1 另由未改动的统一门禁执行。

```objc
    NSUInteger before = host.feedbackRequests;
    for (int i=0; i<2; ++i) {
        XCTAssertTrue([host.preview accessibilityActivate]);
        XCTAssertTrue([host flush]);
        [host.view layoutIfNeeded];
        ArticleDetail *p=host.detail;
        CGFloat w=p.bounds.size.width;
        XCTAssertGreaterThan(w, 0);
        XCTAssertEqualObjects(p.excerpt.text, @"行1·5好");
        for (int edge=-1; edge<=1; ++edge) {
            CGFloat x=w/2+edge;
            XCTAssertTrue([p routeEdge:UIGestureRecognizerStateBegan translation:CGPointZero]);
            XCTAssertTrue([p routeEdge:UIGestureRecognizerStateChanged translation:CGPointMake(w,0)]);
            XCTAssertTrue([host flush]);
            XCTAssertEqualWithAccuracy(p.sheet.frame.origin.x,w,0.001);
            XCTAssertTrue([[host.view hitTest:CGPointMake(10,220) withEvent:nil] isDescendantOfView:p]);
            XCTAssertTrue([p routeEdge:UIGestureRecognizerStateChanged translation:CGPointMake(x,0)]);
            XCTAssertTrue([host flush]);
            XCTAssertEqualWithAccuracy(p.sheet.frame.origin.x,x,0.001);
            XCTAssertTrue([p routeEdge:UIGestureRecognizerStateEnded translation:CGPointMake(x,0)]);
            XCTAssertFalse([p endBack:YES]);
            XCTAssertTrue([host flush]);
            if (edge<=0) {
                XCTAssertEqual(host.detail,p);
                XCTAssertEqualWithAccuracy(p.sheet.frame.origin.x,0,0.001);
                XCTAssertEqual(host.feedbackRequests,before);
            } else {
                XCTAssertNil(host.detail);
                XCTAssertNil(p.owner);
                XCTAssertNil(p.edge.view);
                XCTAssertFalse([p beginBack]);
                before+=host.hasHaptics;
                XCTAssertEqual(host.feedbackRequests,before);
            }
            XCTAssertTrue(first.isFirstResponder);
            XCTAssertEqualObjects(first.text, @"行1·5好");
            XCTAssertEqual(host.editors.subviews.firstObject, first);
            NSLog(@"N1 extra loop=%d edge=%d width=%.2f x=%.2f closes=%d page=%d",i,edge,w,x,[host stat:EDITOR_CLOSES],[host stat:EDITOR_PAGE]);
        }
    }
```

```text
XCTest on iOS Simulator 72082763-F9D0-4597-9569-6E702C6D3097
Passed XCTest passed 1 of 1
XCTest discovered [('ArticleTests/testArticle', 'Passed')]
N1 extra loop=0 edge=-1 width=402.00 x=200.00 closes=1 page=2
N1 extra loop=0 edge=0 width=402.00 x=201.00 closes=1 page=2
N1 extra loop=0 edge=1 width=402.00 x=202.00 closes=2 page=0
N1 extra loop=1 edge=-1 width=402.00 x=200.00 closes=2 page=3
N1 extra loop=1 edge=0 width=402.00 x=201.00 closes=2 page=3
N1 extra loop=1 edge=1 width=402.00 x=202.00 closes=3 page=0
```

普通入口已经完成过一次返回，故起始关闭数为 1。两次打开各自经历全宽、回拖、在半宽减一、半宽和半宽加一处释放。恰好半程回原位，超半程只关闭一次。核对了原文本与焦点、控件身份、露出的区域归属、重复终结和卸载后的回调。

## Android 注册调用点

本机无设备。按 [S2](run.md) 执行 Java 编译和发现，用 JDK 17 的 javap -p -c 核对本轮 `classes-4` 中的 ArticleDetail、SystemBack、PredictiveBack、CounterActivity 和 Host。普通入口编译产物含以下调用。

```text
     347: invokevirtual #166                // Method lab/fluxion/basis/ArticleDetail$SystemBack.register:()V
      19: invokevirtual #314                // Method lab/fluxion/basis/ArticleDetail$SystemBack.unregister:()V
      21: invokevirtual #328                // Method closePage:()Z
      12: invokeinterface #33,  3           // InterfaceMethod android/window/OnBackInvokedDispatcher.registerOnBackInvokedCallback:(ILandroid/window/OnBackInvokedCallback;)V
      17: invokeinterface #37,  2           // InterfaceMethod android/window/OnBackInvokedDispatcher.unregisterOnBackInvokedCallback:(Landroid/window/OnBackInvokedCallback;)V
      16: invokevirtual #44                 // Method lab/fluxion/basis/ArticleDetail.closePage:()Z
       6: invokevirtual #778                // Method android/widget/FrameLayout.performHapticFeedback:(I)Z
      18: invokevirtual #787                // Method playFeedback:()V
      13: invokevirtual #794                // Method lab/fluxion/basis/ArticleDetail.detach:(Llab/fluxion/basis/CounterActivity$Host;)V
      24: invokevirtual #103                // Method lab/fluxion/basis/ArticleDetail.closePage:()Z
      32: invokespecial #108                // Method android/app/Activity.onBackPressed:()V
```

在独立副本只删 ArticleDetail 构造器的 `system.register();` 一行，保留 register 方法和其中向分派器提交的代码，`bash scripts/check-android-owners.sh` 仍退出 0。该检查能验证监听的实现和接收对象，不能单独证明构造时调用。设备回放通过已创建对象直接调用回调，仍需区分系统实际接入。使用下方补查对当前类、变异类、当前类依次执行。变异类用 `javac -Werror -Xlint:deprecation -cp "$BASIS_JAVA_DEPS/api35.jar:$classes" -d "$alt" "$variant"` 编译，classes 指本轮普通 article 的 classes-4，variant 指变异后的 ArticleDetail.java。补查参数为类目录。

```python
import subprocess,sys
classes=sys.argv[1]
content=subprocess.check_output(['javap','-p','-c','-classpath',classes,'lab.fluxion.basis.ArticleDetail'],text=True)
ctor=content.split('  private static void background(')[0].split('  lab.fluxion.basis.ArticleDetail(')[1]
detach=content.split('  void detach(')[1].split('  private ')[0]
for region, method in [(ctor,'register'), (detach,'unregister')]:
    lines=[line for line in region.splitlines() if 'invokevirtual' in line and 'ArticleDetail$SystemBack.'+method+':()V' in line]
    if len(lines)!=1:
        sys.exit('Missing or duplicate call to '+method)
    print(lines[0])
```

```text
9dbb286 API 35 javac -Werror, article ROOT=4
     347: invokevirtual #166                // Method lab/fluxion/basis/ArticleDetail$SystemBack.register:()V
      19: invokevirtual #314                // Method lab/fluxion/basis/ArticleDetail$SystemBack.unregister:()V
Call site removed, method unchanged, owner checker exit=0
Missing or duplicate call to register
Independent check rejected missing registration.
Restore checkout class
     347: invokevirtual #166                // Method lab/fluxion/basis/ArticleDetail$SystemBack.register:()V
      19: invokevirtual #314                // Method lab/fluxion/basis/ArticleDetail$SystemBack.unregister:()V
```

当前普通入口确有调用，未漏掉现有注册。此变异作为后续评审线索，未据此退回。M-02 按原计划验证系统分派与常规返回分支。以上均不抵扣 Android 设备验证。

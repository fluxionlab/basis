# 第 5 圈独立检查

在仓内新克隆 `d49a927` 上复验。最后产品检查点 `24f10fe` 至克隆 HEAD 只有本任务文档和复验脚本。命令顺序与[本圈说明](run.md)相同，CI 输出为 `_build/n5-ci.log`。模拟器串行运行。各次实际结果见[独立输出](accept5-gates.txt)。

## 交错

[c4 探针运行方法](../cycle-4/accept4-probes.md#复跑方法)沿用普通图文应用，在 `_build/extra.m` 放下文代码，使用 `ArticleTests/testArticle`。详情在抽屉打开同批出现边缘开始和进度。抽屉拖到一半时改变停靠高度，再送详情的旧终结。旧终结不得关闭抽屉或改变本次事务。取消后关闭按钮必须可点，随后详情能再次通过边缘手势关闭。实际触摸接管和系统返回仍属 S2。本探针用控件命中和已注册的手势处理入口。

```objc
    CGFloat crossing[] = {0, 340, 224, 0};
    for (int variant = 0; variant < 3; ++variant) {
        [self dock:crossing[variant] host:host field:first];
        int removed = [host stat:EDITOR_PAGE_DISPOSALS];
        NSUInteger startFeedback = host.feedbackRequests;
        XCTAssertTrue([host.preview accessibilityActivate] && [host flush]);
        ArticleDetail *detail = host.detail;
        XCTAssertTrue([detail.openDrawer accessibilityActivate]);
        XCTAssertTrue([detail routeEdge:UIGestureRecognizerStateBegan translation:CGPointZero]);
        XCTAssertTrue([detail routeEdge:UIGestureRecognizerStateChanged translation:CGPointMake(180, 0)]);
        XCTAssertTrue([host flush]);
        [host.view layoutIfNeeded];
        ArticleDetail *drawer = host.drawer;
        XCTAssertNotNil(drawer);
        XCTAssertFalse(detail.edge.enabled);
        XCTAssertTrue([drawer routeDrag:UIGestureRecognizerStateBegan translation:CGPointZero] && [host flush]);
        XCTAssertTrue([drawer routeDrag:UIGestureRecognizerStateChanged translation:CGPointMake(0, 160)] && [host flush]);
        int tx = drawer.transaction;
        XCTAssertGreaterThan(tx, 0);
        [self dock:crossing[variant+1] host:host field:first];
        XCTAssertFalse([detail routeEdge:UIGestureRecognizerStateEnded translation:CGPointMake(400,0)]);
        XCTAssertTrue([host flush]);
        XCTAssertEqual(host.drawer, drawer);
        XCTAssertEqual(drawer.transaction, tx);
        XCTAssertEqualWithAccuracy(drawer.progress, 0.5, 0.001);
        XCTAssertTrue([drawer routeDrag:UIGestureRecognizerStateCancelled translation:CGPointZero] && [host flush]);
        [host.view layoutIfNeeded];
        XCTAssertEqual(host.drawer, drawer);
        XCTAssertEqualWithAccuracy(CGRectGetMaxY(drawer.sheet.frame), host.view.bounds.size.height-crossing[variant+1], 1);
        XCTAssertEqual(host.feedbackRequests, startFeedback);
        CGRect rect = [drawer.back convertRect:drawer.back.bounds toView:host.view];
        XCTAssertEqual([host.view hitTest:CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect)) withEvent:nil],drawer.back);
        XCTAssertTrue([drawer.back accessibilityActivate] && [host flush]);
        XCTAssertEqual(host.detail, detail);
        XCTAssertTrue(detail.edge.enabled);
        XCTAssertTrue([detail routeEdge:UIGestureRecognizerStateBegan translation:CGPointZero] && [host flush]);
        XCTAssertTrue([detail routeEdge:UIGestureRecognizerStateEnded translation:CGPointMake(400,0)] && [host flush]);
        XCTAssertNil(host.detail);
        XCTAssertEqual([host stat:EDITOR_PAGE_DISPOSALS], removed+2);
        XCTAssertEqual(host.feedbackRequests, startFeedback+(host.hasHaptics ? 2 : 0));
        XCTAssertEqualObjects(first.text, @"行1·5好");
        XCTAssertTrue(first.isFirstResponder);
        XCTAssertEqual(first.snapshot.start, 1);
        XCTAssertEqual(first.snapshot.end, 4);
        NSLog(@"N2 independent variant=%d keyboard=%.0f->%.0f detail=nil removed=2 tx=%d editor=1..4",variant,crossing[variant],crossing[variant+1],tx);
    }
```

## 非空选区

用 `git archive` 分别取 `29b21f5` 与当前检出的 `scripts platforms/ios platforms/shared src moon.mod moon.work README.mbt.md` 到两个独立目录。用同一套依赖以 `bash scripts/build-button-root.sh article` 为基线构建归档，当前路径用本次 CI 生成物。两边都从原始 `ArticleTests/testArticle` 开始，保留各自的启动、首行编辑和换肤，保留各自关根段，基线从 `[host close]` 开始，当前版从 `// Drop the ordinary root` 开始。在 `BASIS_BUILDS == 1` 断言与关根段之间改为以下输入。取本圈 `dock:host:field:` 方法和 `// A nonempty selection` 至 `[self coveredEdge:host]` 前的选区设置，随后运行下面的循环，与上节相同只执行该例。无人工插入视图。这里检验 UIKit 实际选区辅助视图参与窗口调整的情况，不依赖导航动作。

```objc
    for (NSNumber *height in @[@0, @340, @224, @0]) {
        [self dock:height.doubleValue host:host field:first];
        XCTAssertTrue(first.isFirstResponder);
        XCTAssertEqual(first.snapshot.start, 1);
        XCTAssertEqual(first.snapshot.end, 4);
        XCTAssertEqualObjects(first.text, @"行1·5好");
        XCTAssertTrue([host.view.accessibilityElements containsObject:first]);
        NSLog(@"N2 helper overlap=%.1f selected=1..4", [host editorKeyboardOverlap]);
    }
```

## 判别力

`bash regressions.sh` 分别恢复覆盖后手势未复位和抽屉忽略键盘。另在五路检查器输入中改变 `cap=1` 的 N2 观测记录，每次只改一处。表中下标从零开始，使用 `python3 scripts/check-navigation.py <moon|c11|ios> <变异日志>`，须退出 1 且报指定帧失败。五路共 20 项，每项单独对照未修改的输入。

|步|字段|变化|
|---|---|---|
|6|work[11]|取消时少一个活跃作用域|
|9|work[50]|多一次确认关闭|
|13|page[1]|系统取消后仍有活动事务|
|15|row[6]|返回列表时编辑版本多一|

# M-03 S2 续修 IN-C8-01

检查点 `71a40b1`。本机执行范围为 macOS arm64、三后端、C11 归档、iOS 模拟器、JDK 17/API 35 编译及桌面 JNI。没有 Android SDK、NDK、Gradle、adb 和设备。实际 Android Views、系统输入和返回、远端作业、读屏与物理触觉见 [Q-10 移交表](../../run.md#q-10-移交表)。

## 复现与根因

在 `bce64c1` 先执行 [c8 原始诊断](../cycle-8/accept8-dock.sh)。[四个结果](old.txt)与[独立反例](../cycle-8/accept8-probes.md)一致。已收到新的停靠高度，但原 [Host](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java) 只有列表或工具栏提交几何变化时才重新放置已存在的覆盖层。宽或高与相应边距同步变化时，有效列表仍为 390 × 270，零批次。导航单独提交也跳过那条路径。上圈的无批次检查只覆盖内存，Android 原键盘回放改变了列表框，未触发这条分支。

M-03 的修复条件是两层各自根据宿主已接受的窗口和系统边距定位，包括无列表批次和详情被遮盖时。窗口布局回调和 Insets 监听器都调用 `Host.resize`。在视口被接受后，宿主保存物理像素表示的左、上、右安全区和停靠高度，立即更新详情和抽屉。新建的层读取同一状态。无 Insets 时沿用零边距。拒绝的输入不覆盖已接受的值。[ArticleDetail.place](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/ArticleDetail.java) 读取这一份边距和实际窗高，不再从底页工具栏推导。抽屉参数有变化才重新设置布局，按已发布的进度更新位移。详情横移继续按自身当前宽度计算。没有新建编辑行、排版请求、补发批次或替换事务。

## 同类范围与排除依据

- 查阅[本任务台账](../../retro.md)和[图文适配台账](../../../adaptive-content/retro.md)。IN-C4-02 曾漏读键盘，IN-C6-04 与触摸期间的普通返回有关，图文列表的焦点校正只改变列表自身。本次触发条件是覆盖层已显示，宿主收到了尺寸，列表没有发布相应的批次。核对创建、换代后重建、顶层、被遮盖的详情、恢复下层和无覆盖层。关闭与断开会移除层，旧监听器由宿主身份和代数保护。只有抽屉使用底部停靠，详情不需要抽屉高度。
- [字节码检查](../../../../scripts/AndroidOwners.java)从两种构建中的注册点取得实际监听器目标，对照调用 `resize` 的方法。检查边距写者、两层首次放置与窗口更新的调用点、接收对象及放置时读取的宿主字段。恢复旧的底页调用、丢掉某一层或遗漏 Insets 通知应被拒绝。[故障注入](../../../../scripts/test-host-failures.sh)实际移除两层各自的更新与 Insets 通知并用相同入口检查。
- [桌面诊断](overlay.sh)在 JVM 上使用普通归档、JNI 与 Native.java，从相应版本取出 Activity 布局回调、宿主监听器、resize、导航发布、覆盖层位置、进度和尺寸回调。输入尺寸及 Insets，记录传给布局参数、内距和位移的值。调用由实际监听器和归档提交触发，零批次时不补调放置。录值对象不做 Android 测量、命中测试或系统派发。
- 四组输入分别为详情与抽屉的右边距变化、抽屉的 40 与 280 两档停靠高度。各组从原位置和目标位置分别开始，核对半程、变化、恢复、同时改变进度的单导航批次、取消与确认。交叉覆盖先改子视图尺寸或先到 Insets、只分派 Insets 或另发实际 Activity 布局回调，共 32 组。顶层及被覆盖的详情、无批次与仅导航一批的掩码、编辑码元「中🙂文」、焦点、选区、挂卸、反馈及退出持有分别断言。另查非法右边距被拒绝，以及实际列表批次下左 7、上 12、右 33 和底部安全区 24。键盘 24、25、90、0 覆盖等于安全区、刚超过、抽屉不足 320 和恢复。两个方向的外窗变化与仅 Insets 改变已覆盖。
- [修前、变异和还原](overlay.txt)使用相同输入。旧实现 32 组全部失配，丢失详情更新、丢失抽屉更新、抽屉高多两像素、停靠底距归零分别使 32、24、24、24 组失配，原实现修正后 32 组全部通过。旧版本的失败取自实际几何断言，未将编译错误计作检出。

|半程检查，逻辑单位|修前|修后|
|---|---|---|
|详情宽 430，右侧安全区 40|横移 215，右内距 16|横移 215，右内距 56|
|抽屉宽 430，右侧安全区 40|抽屉与下层右内距均 16|两层右内距均 56|
|抽屉窗高 320，停靠 40|高 290，底距 0，位移 145|高 270，底距 40，位移 135|
|抽屉窗高 560，停靠 280|高 290，底距 0，位移 145|高 270，底距 280，位移 135|

[Android Views 自动测试](../../../../platforms/android/app/src/articleTest/java/lab/fluxion/basis/NavigationTest.java)增加 `overlayGeometry`，用同一普通入口和四组尺寸的双向过程检查实际布局、取消后按钮触摸、再次拖动、逐层退出和编辑控件身份。N1–N4 也改为从 Insets 监听器送入固定尺寸。新用例进入[编译发现](java-discovery.txt)和设备门禁，真实运行命令见[单项追验](../../run.md#单独核对-android-覆盖层)。[UIKit 对照](UIKit.txt)用相同窗口和停靠输入核对实际关闭命中。[内存](geometry.txt)仍用同一回归对照 `d3be052` 及本次源码。C11 普通归档承载协议与实际提交，不实现 Android 视图布局。Android 设备缺项单列。

## 串行复跑

先按[干净检出](../../run.md#从干净检出复跑)完成依赖、[接口](interfaces.txt)和一次[统一门禁](gates.txt)，保留完整 Git 历史及 `_build/navigation-ci.log`。等统一门禁成功退出后按顺序执行以下命令。故障注入包含嵌套 XCTest，切勿与其它模拟器任务重叠。桌面 JNI 依赖与 [c6](../cycle-6/run.md#复跑)一致。

```bash
set -e
c=docs/interactive-navigation/evidence/cycle-4
d=docs/interactive-navigation/evidence/cycle-6
e=docs/interactive-navigation/evidence/cycle-7
f=docs/interactive-navigation/evidence/cycle-8
g=docs/interactive-navigation/evidence/cycle-9
python3 "$f/audit.py" _build/navigation-ci.log
python3 "$g/frames.py"
bash "$g/overlay.sh"
python3 "$f/mutations.py"
python3 "$e/mutations.py"
python3 "$f/repeat.py"
bash "$f/geometry.sh"
bash "$f/jni-n4.sh"
bash "$e/transactions.sh"
bash "$e/jni-n3.sh"
bash "$e/stale.sh"
bash "$c/callbacks.sh"
bash "$c/jni-smoke.sh"
bash "$c/probes.sh" jni
bash "$d/java-check.sh"
bash "$d/dispatch.sh"
bash "$f/accept8-handover.sh"
bash "$f/accept8-UIKit.sh"
bash "$c/probes.sh" focus
bash "$d/retained.sh"
bash "$d/regressions.sh"
bash "$g/reports.sh"
```

## 交验索引

[统一门禁](gates.txt)于 14:49:24–15:03:10 一次运行，退出 0，零警告。MoonBit 三后端各 100 项，iOS 29 + 3 + 9 + 9 项 XCTest，285 个故障注入均被拒。K1/K2 五路汇总为 1460/0/0。每路共同记录 280 条，内存三后端及 C11 各有 15 条额外换代交错。[五轮计时](audit.txt)按 native、js、wasm-gc、C11、iOS 排列，每条中位数为 2.207、2.129、2.129、2.148、2.244 毫秒，包含协议发现，不含编译和宿主回放。[历史对照](frames.txt)另查 C11 与 UIKit 各 280 条共同记录，包含各自的工作量，未见变化。

|里程碑与风险|复核证据|
|---|---|
|普通根与 R-01|[门禁](gates.txt)检查真实 article 入口、导出、事件、命令和测试发现。A2、A5、A6 每路为 19、17、75 条。原生产品归档保留 9 项导出，6 项回调|
|M-01 与 R-02|N1 开页、交互返回的确认和取消、空闲与退出。三后端及 C11 各 43 条，UIKit 28 条。实际手势和注册检查与[原始记录](frames.txt)对照|
|M-02 与 R-03|N2 各 36 条。核对[覆盖与迟到回调](callbacks.txt)、[常规和预测返回接管](dispatch.txt)、[桌面 JNI](jni-smoke.txt)及[错误抽屉号](jni-mutation.txt)。另看[读屏焦点变异](focus-mutation.txt)、[已覆盖的手势与两档键盘](retained.txt)和[能力、识别器、阈值与方向反例](regressions.txt)|
|M-03 与 R-04|N3 各 60 条。[三后端各 32 组提交交错](transactions.txt)、[归档 12 组与额外记录扰动](repeat.txt)、[桌面 JNI](jni-n3.txt)、[旧序号](stale.txt)及[24 组扰动](mutations.txt)核对输入、确认与反馈|
|M-03 与 R-05|N4 各 156 条，含无后续帧关根和换代。[桌面 JNI 五条路径](jni-n4.txt)均零会话、零持有，[三后端各 48 组连续换代](handover.txt)和 [50 个扰动](recovery-mutations.txt)另查旧代、持有、编辑身份、恢复与增量。IN-C8-01 的几何对照见上表|

[附加命令时间](serial.txt)记录统一门禁结束后串行运行的顺序。预期失败的变异保留了退出码或目标断言。另用 [JDK 编译出的测试方法](reports.sh)构造报告，缺少或重复 `overlayGeometry` 的[合成 XML](reports.txt)都必须失败，完整列出的方法才通过。该检查只验证报告判定逻辑。

# 第三阶段 · 图表、白板与关根

在同一交付版本核对[移交项](handoff.md)、[按钮](buttons.md)、[编辑与图文导航](article.md)后再判定设备阶段。未取得前两阶段设备证据时，下面的工程复验和模拟器实测只能报告各自范围。命令从仓库根执行。一次只让一个进程使用同一设备或模拟器，完整门禁包含嵌套安装，须等待外层命令退出。

## 回放及设备操作

按[画布样例](../embedded-canvas/run.md)安装普通 canvas。自动回放使用[同一份冻结输入](../../src/app/canvas_wbtest.mbt)和[画布检查器](../../scripts/check-canvas.py)。Linux 和 macOS（指定 BASIS_IOS=required）保存同一次交付的门禁日志，在 macOS 端用下列命令复核。原生测试输出可能含设备标识，只提交脚本筛出的轨迹。Android 设备作业执行相同源码下的强制门禁，随后再独立检查设备轨迹。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
# Linux
bash scripts/ci.sh > _build/linux.log 2>&1
# macOS，Linux 日志放入 _build/linux.log。只核对本机时省去最后一个参数
BASIS_IOS=required bash scripts/ci.sh > _build/mac.log 2>&1
python3 -u docs/device-acceptance/reference/stage-three.py _build/chart-records _build/mac.log _build/linux.log
python3 docs/device-acceptance/reference/qualify-canvas.py _build/chart-records
# macOS 具备本地 JDK 17、API 35 和编译依赖时另验
bash docs/device-acceptance/reference/canvas-jni.sh
# Android 指定环境，分别连接 API 35 模拟器和获准的 arm64-v8a 真机
BASIS_ANDROID=required bash scripts/ci.sh
dir=_build/hosts/canvas
python3 scripts/check-canvas.py android "$dir/android-run.txt" "$dir/roundtrip.txt"
```

先核对三后端各 214 条共同记录、106 条边界，C11 另有 90 条边界。核对 XCTest 五项和 Android ChartTest 六项的发现、执行与实际加载。比较每个输入返回时的消费、捕获与父级保护，每一帧的可见状态、代数、几何、提交次数和损伤，并按同平台同尺度全量重绘比较整块像素。按[记录定义](../embedded-canvas/reference/replay.md)追查不一致的第一行。只比较面积不能验证像素内容。

|路径|自动回放及额外设备操作|
|---|---|
|E1 图表|普通页将 P 向下再向上拖，Q 与页面不动。空白处拖动只能滚动页面，返回后标记不漂。11 帧中拒收不推进可见基准，下一帧恢复。核实静止不提交、迟到输入不再命中|
|E2 白板|底图、红块和蓝块按次序添加，移动并分开半透明交叠区，撤销至全透明，静止后重新添加。13 帧含倍率翻倍和单块背板丢失。两块均按当前尺度复核。Android 另核 ChartLoss 12 次正常、丢失及恢复后的抬起和取消|
|E3 仲裁和辅助操作|双指同时拖 P、Q，分别先松 P、先松 Q，保留手指可继续拖。尝试越界、父级抢占、系统取消。按住两个点时回放局部卸载，旧回调失效，监听、捕获和退役回到仅有白板的基线。开启 VoiceOver 或 TalkBack，依次访问 P、Q、白板操作区、可用图元、原生工具和标签。减小 P 至 64，Q 保持 80，添加红块并向右移到 (48,48)，删除后焦点回操作区，旧元素不可再激活。用触摸达到相同结果。32 帧、38 次输入和 6 次关根的合成回放与实际系统动作分列|
|E4 共享与恢复|图表和原生标签的「甲」共用一份段落。换绑、拒收、重试、删除标签、卸载画布后仍须等旧绘制结束才能回收。按回放缩窄仅剩图中文字的页面，原生标签不复活。检查换代、拒后关根、尺度变化和背板恢复。单独在设备上做旋转和前后台切换，按住退出，再反复挂载。22 帧及两条换池记录中，三次带捕获和在途绘制关根均须无需下一帧就能结束，最后一次绘制归还后池空|

[图表](../../src/app/canvas.mbt)与[白板](../../src/app/board.mbt)分别检查路由和场景的严格诊断。[根退出](../../src/app/app.mbt)还核对布局、运行时、调度、活动作用域和父级登记。核实平台画布、背板、工具栏、标签、文字池、图持有和绘制持有，Android 加查 JNI 会话。平台重连、换池和局部卸载可由测试驱动，真实系统触摸、旋转和实际播报另作记录。设备缺失时按[平台移交](handoff.md)保留未验项。

## 采集往返拖动

使用已授权测试目标，固定竖屏、显示宽度至少 256 个逻辑单位、默认字体、主题、刷新策略、电源与负载条件。设备类别、签名、匿名代号和失败重采见[按钮步骤](buttons.md#采集独立页面)。iOS 使用 Release，模拟器只启动一部 iPhone，真机须准备应用和测试目标的签名并通过环境变量选择已授权目标。Android 使用 debug 和独立的 .benchmark 应用，一次仅连接一台。不得把签名内容或设备标识写入结果。

[UIKit 页面](../../platforms/ios/CanvasBenchmark.h)和 [Views 页面](../../platforms/android/app/src/benchmark/java/lab/fluxion/basis/CanvasBenchmark.java)各自持有原生滚动页、256 × 160 的居中图表、两条竖线、两个标记、「甲」字、工具栏、空白板和标签。对照整块重画图表，独立处理 P 的触摸，不读取 Basis 输出。工具栏、白板编辑、Q 拖动和完整辅助功能只在普通样例复验。Basis 运行普通 canvas 根和原宿主的持久背板路径。

从 P 中心 (64,80) 开始，向下拖到 128 并松开，再从新中心返回 80 并松开。Q 保持 80，滚动偏移保持 0。iOS 用 XCUITest，按住 80 毫秒，每秒 160 点，终点保持 120 毫秒。Android 以实测图表尺寸及位置换算像素，每次 adb input swipe 用时 600 毫秒。Android 松手事件不再移动标记，最后一次 MOVE 和物理像素取整允许与目标差最多 2 个逻辑单位，保留实际读数。不得在采集中穿插人工触摸。

```bash
mkdir -p _build/results
python3 scripts/button-benchmark.py collect ios simulator A1 _build/results/canvas-sim.jsonl --scene canvas
python3 scripts/button-benchmark.py collect ios device B1 _build/results/canvas-ios.jsonl --scene canvas
python3 scripts/button-benchmark.py collect android simulator C1 _build/results/canvas-emulator.jsonl --scene canvas
python3 scripts/button-benchmark.py collect android device D1 _build/results/canvas-android.jsonl --scene canvas
# 按实际采集目标、文件名和采集提交替换
python3 scripts/button-benchmark.py check ios simulator A1 _build/results/canvas-sim.jsonl --scene canvas --revision "$(git rev-parse HEAD)"
```

## 如何读数

[共用字段](buttons.md#读原始记录)定义进程冷启、帧预算、内存、释放端点和重复顺序。各变体两次预热、十次交错冷启、同进程连续十次挂卸分开看。十个正式样本的 p50、p95、p99 取升序第 5、10、10 项。时间单位为微秒。测量边界如下。

|字段|画布观测|
|---|---|
|chart、start、turn、end、q、ups、scroll|画布左上角及宽高，iOS 点、Android 像素。首个可操作显示回调及每次松开并处理待提交帧后读 P、Q 和页面偏移。Basis 读已发布语义元素，对照读原生绘图时的标记位置|
|outbound_moves、return_moves、outbound_us、return_us|去、回各自的移动回调数和按下到松开后被显示回调观察到的时间。含手势时间，间隔不含等待下一次拖动的空闲段|
|queue_us、update_us、paint_us、input_us|首次 MOVE 到第一次图表更新开始、更新返回、后续显示回调。Basis 量 flush，对照量 drawRect 或 onDraw。iOS 从原生事件处理函数计时，Android 从 Activity 派发计时。输入总时长等于前三段之和，允许 2 微秒取整差。未覆盖触摸硬件、合成和屏幕显示|
|draws、layouts、measures、paragraphs|只计图表。Basis 计背板发布，对照计整块绘制回调，两侧各自计原生布局和尺寸测量。iOS 固定框可无测量回调。Basis 另计共享文字测量|
|stats、batches|仅 Basis。按 [basis.h](../../platforms/shared/basis.h) 与 [canvas.h](../../platforms/shared/canvas.h) 顺序保存结束时 38 项统计和每次 flush 后的累计指令、字节与提交。初始两表面及标签共 3 条、1,176 字节。P 变化时 1 条、568 或 600 字节，取决于损伤区数量。每帧允许无提交或一次提交。两次按下和抬起加移动数即同步路由次数，另有初始启用文字的输入。卸载前指针、捕获、退役和调度归零|
|refs、heap、release_rss|卸载约 333 毫秒后复查控制器、图表、白板和标签弱引用或 Android 容器剩余子项。另在拆卸时断言池和会话不再持有。连续组逐轮读堆和引用，持续增长须调查。释放区间只采两个 RSS 端点，进程高水位和释放端点峰值分列|

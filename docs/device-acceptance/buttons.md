# 第一阶段 · 计数按钮

从仓库根运行。自动化只能用已授权的测试目标。每次留一台设备，锁定方向、字号、显示模式、刷新率设置和电源状态。记录设备型号、系统版本、刷新率设定、构建及是否模拟，设备栏用 A1 等临时代号。不要在报告中写设备唯一标识、签名、身份材料或服务内容。各端各用一个新文件，保留失败记录，条件变化后重采整组。磁盘上的原生测试包可能含目标详情，交付时仅取规定行。

## 先复验功能

按[前项移交](handoff.md)准备依赖并在对应环境运行完整门禁。两根使用同一个[输入表](../../src/app/journey_wbtest.mbt)。普通顺序为首挂、空闲、点击、空闲、变色、同帧连点两次。counter 依次显示 0、0、1、1、1、3，pairs 为 10、10、12、12、12、16。检查视图存续、空闲不提交、变色不求解、连点单次提交。恢复轨迹另覆盖拒绝、重试、换池、旋转、共享、迟到动作和最后一次排空。每根还要核验重复挂卸、关闭后无新输入和无下一帧销毁。

```bash
export PATH="$HOME/.moon/bin:$PATH"
for sample in counter pairs; do
  root=1
  if test "$sample" = pairs; then root=2; fi
  dir="_build/hosts/$sample"
  python3 scripts/check-frame-coverage.py "$dir/roundtrip.txt" "$root" || exit 1
  # macOS 完整作业
  python3 scripts/check-platform-replay.py "$dir/roundtrip.txt" "$dir/ios.txt" "$root" || exit 1
  # Android 完整作业改用下面一行
  # python3 scripts/check-platform-replay.py --android "$dir/roundtrip.txt" "$dir/android.txt" "$root" || exit 1
done
```

逐根应报告 journey 6 行、recovery 39 行、FR03 4 行，失败和未知均为 0。实际字体影响几何，按同平台控件边缘和绘制断言核验。没有 Android SDK 时，按[本地类库说明](../credential-entry/run.md)准备 JDK、API 35 和测试依赖，另准备 AndroidX Test monitor 1.7.2 的 classes.jar 为 `monitor-1.7.2.jar`。运行 `bash scripts/check-button-java.sh` 编译普通控件、设备用例和基准，核对六个设备方法。macOS 完整作业后运行 `bash docs/device-acceptance/reference/desktop.sh`，用两份当次归档复核真实 JNI 回调、代数及关闭，另跑 4 个 JUnit。桌面测量为确定性字宽，不能证明手机字体、Views、Gradle、NDK 或设备运行。

## 采集独立页面

采集前确认当前提交是要验证的版本，源码、构建脚本与宿主无未提交差异。iOS 用 [Release 基准](../../platforms/ios/ButtonBenchmark.h)，单独编译的 [XCUITest](../../platforms/ios/WindowGestureTests.m) 在可点击的系统 Increment 按钮上执行 tap。Android 用 [debug 基准 Activity](../../platforms/android/app/src/benchmark/java/lab/fluxion/basis/ButtonBenchmark.java) 和单独的 `.benchmark` 应用，驱动程序每次启动后按控件实测中心执行一次 adb input tap。原生对照各自持有整型状态、系统按钮及 36 点或 dp 文字，按钮 160 × 56，垂直居中。只在 Basis 变体创建实际业务根。每次从 0 点击一次，要求文字 1 已重新绘制，随后卸载。iOS 同进程组另点测试界面的 Repeat 重新挂载，计时排除该操作。不要在采集中穿插人工输入。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
mkdir -p _build/results
# macOS，启动且只保留一个可用 iPhone 模拟器
python3 scripts/button-benchmark.py collect ios simulator A1 _build/results/sim.jsonl
python3 scripts/button-benchmark.py check ios simulator A1 _build/results/sim.jsonl --revision "$(git rev-parse HEAD)"
# iOS 已配对真机，签名和目标变量预先配置
python3 scripts/button-benchmark.py collect ios device B1 _build/results/ios.jsonl
python3 scripts/button-benchmark.py check ios device B1 _build/results/ios.jsonl --revision "$(git rev-parse HEAD)"
# Android API 35，先模拟器，再在授权 arm64-v8a 真机运行
python3 scripts/button-benchmark.py collect android simulator C1 _build/results/emulator.jsonl
python3 scripts/button-benchmark.py collect android device D1 _build/results/android.jsonl
python3 scripts/button-benchmark.py check android device D1 _build/results/android.jsonl --revision "$(git rev-parse HEAD)"
```

iOS 真机须具备应用和 UI 测试目标的有效开发签名，按[签名步骤](../native-button-app/run.md#ios-真机签名)预先准备已签名的构建配置。设备选择通过进程环境 `BASIS_BENCH_DEVICE` 传入，勿写入脚本、日志或仓库。模拟器时取消该变量。脚本先用原 runner 生成两个 SDK 版本并执行按钮 XCTest，再按所选目标启动专用 UI 测试。iOS 会覆盖测试目标中的同标识样例。Android 需要 [SDK、NDK、JDK 与 Gradle](../native-button-app/run.md#android)，仅连接一台授权设备，先核对实体或模拟环境。采集程序按包名停止并重启测试 APK。设备、许可、签名或系统反馈缺失时保留缺口。

## 读原始记录

每个文件应有 44 行。index −1、0 为两次预热，1–10 为正式进程冷启，奇数 Basis 先，偶数原生先，11 为每变体单进程连续十次挂卸。round 从 1 起计，只有各进程第一轮含启动时间。原始文件绑定提交、匿名设备、系统、显示尺寸与比例、刷新率、构建、场景及操作。缺项、重复、未知、异条件或不一致的统计向量应失败。检查命令传采集时的完整提交号。样本分位数为升序第 ceil(p × 10) 项，p95、p99 都落在最大值。不得将该小样本外推至其他版本或环境。

|原始字段|范围和单位|
|---|---|
|cold_us、ready_us|iOS 由 XCUITest 调用 launch 前的 systemUptime 到应用 main 及初次可交互显示回调，含启动工具开销。Android 从 Process.getStartElapsedRealtime 到 Activity.onCreate 及初次可交互帧回调。各自单调时钟，微秒。冷启指新进程，系统缓存可保留。两端不可横比|
|mount_us、queue_us、update_us、paint_us、input_us|挂载开始至初次绘制后可操作的帧回调。输入从 iOS 控件 action 或 Android ACTION_UP 起，分别量到更新开始、状态写入或 flush 返回、观察到绘制计数增长与文字变化的下一显示回调。后三段之和为输入时延，允许 2 微秒取整差。Android 用 elapsedRealtimeNanos，iOS 用 systemUptime。未测屏幕光学延迟|
|frames、hz|只取挂载和输入活动窗口内连续 CADisplayLink 或 Choreographer 回调间隔及对应预算，每项为两个微秒值。前者用上一 targetTimestamp 与 timestamp 之差，后者按当时 Display 刷新率取倒数。间隔超过 1.5 倍预算计一次至少错过一个刷新机会，分母为观测间隔数。不是 GPU 或合成器帧统计。iOS hz 记最大刷新率，Android 记首帧显示刷新率。变刷新硬件另记系统模式，无法固定同条件时不能形成设备结论|
|measures、layouts、draws、paragraphs|只计数字标签。iOS Basis 为 CoreText 塑形调用，UIKit 为 sizeThatFits，两者都计布局及绘制回调。Android 为 onMeasure、onLayout、onDraw，Basis 另记段落测量。两种测量口径不能互换|
|stats|仅 Basis，顺序取自 [BASIS_STAT_COUNT](../../platforms/shared/basis.h)，含输入、两类订阅、缓存、变化框、指令、字节、提交、持有与调度。单击含首帧累计 4 条、256 字节、2 次提交。纯原生无桥，系统按钮自行仲裁，均无额外同步请求|
|release_us、release_rss、peak_rss|同步拆卸耗时及两端点驻留字节，复算峰值取端点最大值，可能漏掉区间内瞬时峰值。peak_rss 为进程至观测点的驻留高水位。iOS task_info 和 getrusage，Android /proc/self/status 的 VmRSS 和 VmHWM。重复组高水位不重置|
|heap、java_heap、refs|卸载约 333 毫秒后读 iOS malloc_zone_statistics 在用字节或 Android Debug 原生堆分配字节，Android 另记 ART 已用堆。iOS 检查控制器、标签和按钮弱引用。Android 检查剩余子视图及 Basis 关闭时的 JNI 会话、任务、资源池、控件持有，不强制 GC。堆含系统与测试开销，趋势要与逐轮持有一起判读。若持续增长，先调查再给结论|

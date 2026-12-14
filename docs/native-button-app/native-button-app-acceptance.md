# 原生计数按钮验收记录

## 未闭合缺陷

c3 最终结论为已完成。工程闭合 3/3，M-03 S3 已完成，R-04 按本机工程口径退休。未发现阻塞缺陷或未闭合验证缺口。未取得 Android 执行或双端真机证据，不据此宣布阶段或项目验收。

## 根因与范围

在仓内独立克隆 03a46a5（产品 65e2eac），以原仓三个只读依赖执行全部本机适用门禁。记录见 [accept3.txt](evidence/cycle-3/accept3.txt)。逐项核对上轮预期，无方法偏离或编号取舍。

1. 命中。Android 样例从同一份入口 C 和四个运行时单元构建。核对 Manifest、Gradle、CMake、Activity、JNI、两组各两个测试和生成的 Journey 六行。UI 回调通过实际 Button、Choreographer 和 JNI 接入同一协调器，采纳 StaticLayout 的绘制有颜色和旧数字对照。测试包括取消、入队即退出、拒绝不替换、跨代事件及重复释放。Clang 严格编译与 ABI 检查通过，两根另在 Darwin 链接，均有 5 个 Java 入口、3 个回调和单一初始化符号。缺 SDK、NDK、有效 JDK、Gradle、adb，未运行 Java 编译、NDK、Android 单测、设备测试或 APK 安装。桌面检查不抵扣这些缺项。
2. 命中。原两系统矩阵保留，Android 另设 API 35 x86_64 模拟器作业，固定 JDK、SDK、NDK、Gradle、CMake，检查两 ABI 与测试发现。10 项隔离故障全部失败，含缺 runner、退出 42、断链、漏归档、零 MoonBit、JNI 冲突、两种空 Android 报告、缺 SDK、零 XCTest。额外使用合成报告验证两种 Android 测试判定器均拒绝未运行、跳过、重复、套件报错与缺项，仅证明解析路径。
3. 命中。三包接口核对无差异，三后端各 11/11，分派、两根 release、严格 C11、iOS arm64 模拟器和设备目标构建通过。两份 UIKit XCTest 各 1/1，按安装说明独立安装并启动 pairs 后终止。逐行对照 C11 与 UIKit 的六行输入得到 0→1→3 和 10→12→16，各 16 项计数一致，另一个变化框指标按本端字体分别验证。两端各根均构建一次、4 批 6 条 416 字节。换色无额外测量与布局，每根 C 拒绝 14 个事件及 35 个帧，1000 次挂卸退出清洁。核对内存同源回放、UTF-16 与借用、失效基准及无下一帧销毁。旧数字和漏释放负例见 cycle-2/stale-draw.txt 与 leak.txt，相关代码在 c3 未变。

## 下一步要达成的结果

本项无后续实现步。按 [run.md](run.md) 移交 Linux、远程平台作业、Android 双 ABI 构建和安装、两套测试、双端授权真机及性能追验。未对远程 CI 作通过判定，CI 固定 SHA 在本机上游对象库中不可直接解析，本圈执行用实际检出，版本见独立日志。

## 门禁

正常树无应红项。干净克隆执行 `bash scripts/update-mbti.sh` 和 `bash scripts/ci.sh` 均退出 0，后者耗时 104.39 秒。保留上述负例失败和三后端、双根 C11 与 UIKit 门禁通过。Android 完整环境执行 `BASIS_ANDROID=required bash scripts/ci.sh`，每根预期两个 BoundsTest 及两个 CounterTest 全过。

## 工作者提案

c3 · M-03 S3 · 检查点 `65e2eac`。活动墙钟约 15 分钟，提报待审。按设计 §6 提案工程闭合组数 3/3，待独立复验 R-04。以下证据均在 `evidence/cycle-3/`。

1. **Android 工程及分级检查**。Android Views 使用共享 C11 入口和同一生成 C。UI 线程借用 JNI 环境与接收者，调用后清掉，字符串按 UTF-16 长度双向复制。StaticLayout 测量、采纳绘制、树退役和展示持有分开。两个单测和两个设备测试分别覆盖物理边缘与无效框、实际按钮与绘制、拒绝与重复退出。使用 journey_wbtest 相同六行，测试同时检查错误数字与颜色。见 environment.txt 的实际平台和生成声明，ci.txt 的 Clang C11 编译、5 个原生方法及 3 个回调核对，portable-link.txt 的两根桌面额外链接。无本机 Android SDK/NDK、有效 JDK、Gradle、adb。编译用的 JNI 声明子集只查类型，未表示 NDK 函数表、Java 编译、动态库或设备执行。
2. **平台作业及故障**。保留原矩阵，增加 API 35 x86_64 模拟器作业。双根分别用 javac -h、Gradle 和 CMake 编译打包两 ABI，核对符号、单运行时和两个套件的实际发现结果。Android 清单解析合成对照见 android-checks.txt，漏项、重复、跳过、失败、未知均拒绝。复现 MoonBit 空套件退出 0 见 zero-before.txt。三后端统一按 --outline 和结果核对，检查现有两包测试数下界。XCTest 原有结果判定保留，新增在隔离副本删除唯一测试的对照。ci.txt 末尾共 10 个故障命中，含同样的 MoonBit 空过滤经顶层退出 1、缺 runner、C11 真断链、真实 release 漏产物、JNI 类型冲突、Android 两套件空报告、缺 SDK、零 XCTest 和退出码 42 逐级传播。合成报告仅供资格化，未替代 Android 测试。
3. **本机契约与移交**。interfaces.txt 核对三份接口无变动、三后端每套 11 项。ci.txt 中 `bash scripts/ci.sh` 用时约 96 秒、退出 0。每根各一次构建业务实例，4 批、6 条、416 字节，换色不求解或重排，末两次点击仅一批。两份 C11 各 14 个事件和 35 个帧拒绝，1000 次挂卸干净。iOS 16.0 设备和模拟器目标 arm64、SDK 27.2，XCTest 每根各 1/1 无跳过或运行时警告，见 ios-results.txt。另按安装指南独立启动 pairs，初次安装发现测试结束后模拟器已关闭，补入 bootstatus -b 后同一应用安装、启动、终止通过，见 ios-install.txt。循环 2 的旧数字及未释放负例仍见 cycle-2/stale-draw.txt 与 leak.txt。
4. **下一步**。建议在干净克隆独立核对三组和最终契约，预计 5–10 分钟。README 链接 run.md，列出替换、安装及 Q-10 命令和预期。Linux、远程 CI、Android 两 ABI 与单测、设备测试、双端真机和性能均未在本机执行。不主张阶段或项目验收。未提复评、换量或向主 agent 提问。

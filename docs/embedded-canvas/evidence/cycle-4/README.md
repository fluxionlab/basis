# M-02 S1 双画布和损伤验证

产品检查点 `41f807b`。在[普通应用](../../run.md)选择 canvas，按 [E1 和 E2](../../reference/replay.md) 操作。每段各从新挂载开始，段内不重置基准。产品入口、渲染和编解码一起交验。M-02 下一步的双指、辅助操作及 M-03 的共享段落和换代交错尚未交验。

## 复验

按项目约定在本仓 `_build/` 下新建干净克隆，令三个依赖目录变量指向原仓绝对路径。若检查点尚不含本目录，令 e 指向原仓的本目录。macOS 上依次执行以下命令，模拟器串行使用。所有脚本预期返回 0，负例脚本分别要求出现目标断言。JDK 和 API 35 的预编译依赖可用时，设 BASIS_JAVA_DEPS 为原仓 `_build/android-source-check`。

```bash
export PATH="$HOME/.moon/bin:$PATH"
source_repo="$PWD"
e="$source_repo/docs/embedded-canvas/evidence/cycle-4"
export DELTA_DIR=$(cd .deps/delta && pwd -P)
export LOCUS_DIR=$(cd .deps/locus && pwd -P)
export LAYOUT_DIR=$(cd .deps/layout && pwd -P)
export BASIS_JAVA_DEPS="$source_repo/_build/android-source-check"
mkdir -p _build
dest=$(mktemp -d "$source_repo/_build/verify.XXXXXX")
git clone --no-local "$source_repo" "$dest"
cd "$dest"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh
bash "$e/prior.sh"
bash "$e/qualify.sh"
bash "$e/measure.sh"
bash docs/embedded-canvas/evidence/cycle-3/compile-android.sh
bash "$e/coverage.sh"
bash "$e/desktop-jni.sh"
bash "$e/qualify-jni.sh"
bash "$e/qualify-ios.sh" board
bash "$e/qualify-ios.sh" prior
```

环境和命令结果见 [版本及依赖](environment.txt)、[生成接口](mbti.txt)、[统一门禁](gates.txt)、[注册与成本](coverage.txt)。可选业务根及上游操作和输入枚举由生成接口及 Clang 声明派生。检查最终归档及 iOS 可执行文件、JNI 头和 Java 类。画布原有触摸输入之外，白板新增灰底、红块、蓝块、撤销及丢失背板五个操作，指针和坐标均传 0。形状沿用平移、实色填充和出栈三种指令，颜色含非不透明 RGBA。未支持的 14 个绘制操作、越界编码、损坏的第二个记录、无效标签及过期输入均拒绝。平台的编译发现与运行报告按用例逐项核对。Android 本地只有编译发现。

## 逐帧对照

[Memory](memory.txt) 使用结构化渲染，并逐帧做编码和解码往返。[C11](roundtrip.txt) 经普通入口的真实归档直接使用 wire 渲染。二者逐字节核对独立参考，C11 只在验证实际宿主代数后，将回放记录的代数归一到 1。共 23 条 E1 和 40 条 E2。成本表中的五次独立进程运行包含启动和输出，判定器单行耗时仅含检查过程。

每次首挂保留两个独立背板和两个场景。图表在内容坐标 (32,48)，白板在 (32,304)，两者大小均为 256×160。白板固定保留三个工具节点，隐藏节点不参与绘制和命中。撤销清除对应的可见形状，重新添加从初始位置开始。节点合计为 6，图表 7 个监听，布局 3 个节点，16 个活跃作用域。无文本持有、退役或在途绘制。退出前各宿主主动结束触摸，根关闭路径检查两个路由、两张场景的严格清洁及调度、布局和运行时的清洁。另有[双画布同时捕获后拒收](../../../../src/app/canvas_boundary_wbtest.mbt)，验证同号指针分属两块画布、禁止误删被捕获项、旧展示可命中、一次重试同时恢复两块画布及持有捕获直接关闭。

E2 的 frame 行按帧号、提交次数、确认基准、测量次数、31 个应用计数、单块像素量记录。计数对应 basis.h 和 canvas.h。图表与白板的节点、指针、捕获、监听与图文持有合计。触摸调用计数单列，操作也推进应用的输入序号。命令计数以每个非空画布记录为单位。13 帧有 12 次提交，14 条画布记录共 5856 字节。第 0、6 帧各一批双画布，其余只提交有损伤的白板，第 11 帧无批次。输入共 14 次，含 6 个触摸回调。第 6 帧尺度翻倍触发第二次布局求解，其它白板操作无需布局。图表标记始终在 80。

| 帧 | 白板绘制和独立预期 |
|---|---|
| 0–3 | 从透明到灰底、红块、蓝块。半透明红蓝通道使用 8 位透明度 128。重叠处蓝在上 |
| 4 | 红块从 40 移至 48，脏区合成 (40,48,56,48)。保持指令不变，把同一脏区再拆成两个宽 48、相交 40 的矩形，使用同一原生绘制路径和独立背板验证并集 |
| 5 | 蓝块从 64 移到 176，两个 48×48 的分离损伤。旧蓝处恢复底色和红色，跨界底图只写脏区 |
| 6–7 | 尺度翻倍后双画布全绘。接着实际丢弃白板背板，下一批只恢复白板 |
| 8–10 | 依次移除蓝、红、灰。最后一帧只有 (8,16,240,128) 的损伤，完全没有指令，仍清除并呈现 |
| 11–12 | 静止跳过，随后重加初始红块。其余像素透明 |

[iOS](ios.txt) 在 3 倍和 6 倍像素尺度上比较两块画布的 25,067,520 个实际像素，另将相交裁剪副本与同一冷绘比较。输入通过 UIControl 及 UIResponder 返回后取样，E1 还执行普通系统触摸和滚动。平台记录另附图表和白板各自的呈现次数、两画布原生测量和布局合计、填充数及各损伤矩形。原生计数读取画布的测量和布局回调，不含页面或原生按钮。白板清空后另查实际样点透明度，独立绘制颜色和顺序来自固定旅程。

## 回归、失效与修正

- [早期复跑](prior-red.txt)把 c2 像素参考从固定 256×160 更新为按物理边缘冷绘后，发现尺度 64 的 JS 失败。[最小复现](size-red.txt) 是以 65536×65536、尺度 64 挂载并提交。每个 16384×10240 背板若平铺到单一数组，会触发 JS 数组长度异常。图表、白板、重建和重新分配统一由 MemorySurface 分行存储，只在物理边缘和旧行变化处创建新行。相同旧行在裁剪与填充条件不变时才共享，修改时复制，保留完整分辨率。原生双端仍按独立位图绘制，C11 回放只为固定的 1 倍及 2 倍分配像素，极端尺寸使用真实批次的几何检查。[同一最小测试](size-green.txt)三后端通过。比较 [4 倍首次挂载前](measure-before.txt)与[修正后](measure-after.txt)各五次，macOS 测试进程峰值由约 48 MB 降至约 2.2 MB。该值只针对本机调试进程。历史测量不作设备数据。
- [回归](prior.txt)保留 c1、c2 输入，按双画布批次读取图表记录，使用按物理边缘计算的独立像素参考。上一行与当前行的期望带完全相同且实际数组对象相同才复用其逐像素比较结果。三后端各 14 组组合输入及 154 次移动，C11 另有 308 次回调。旧 K1 变体在取消强制重绘后仍会丢第 5 帧，但新控制器的无提交路径不再必然使第 8 帧命中断言失败。[原变体](qualifier-before.txt)已被独立记录检查拒绝，现要求第 5 帧旧展示与 22/23 条记录缺失同时被观察。正常路径仍要求完整 23 条和恢复后的命中。其余旧变体保持原断言。
- [Memory 与 C11 实现负例](negative.txt)分别在第 10 帧漏清、第 2 帧重复混合、第 4 帧相交区漏写或重复混合时失败。恢复源码后按 E1、E2 全量比对。另见 [iOS 白板实现负例](negative-ios.txt)、[iOS 图表回归](prior-ios.txt)。统一门禁还会移除清空帧、损伤、平台回调或用例，要求目标检查失败。
- [Android 编译](android.txt)后，使用 [macOS 桌面 JVM](desktop-jni.txt) 以 2.625 和 5.25 两种密度检查所有传输字段和按画布区分的空更新。E1 和 E2 各自关闭后会话为零。[符号位、抑制位或双损伤数组丢失](negative-jni.txt)必须触发断言。此路径没有运行 Android Views。

## 模拟器复验

首轮工作副本 CI 的故障注入会再启动 iOS，恰与单独的[白板负例初跑](qualifier-ios-before.txt)同时占用同一模拟器。[运行日志](simulator-retry.txt)中两个构建目录先后启动相同 bundle。宿主请求终止前一个进程，另一个针对 window 的 UI 测试读到了 chartPage，嵌套 CI 未到预期的 C11 链接错误。两次中断均不计通过。后续在模拟器上串行验证各组，复验时请等待整个 CI 退出再运行外部平台探针。

相交区原有红色像素可能恰与冷绘预期相同。为避免跳过该区仍显示正确旧色，[独立探针](qualify-ios.sh)在两块损伤的交集内预填 4×4 绿色。改用奇偶裁剪时会漏写，目标全图断言在帧 4 失败。恢复并集裁剪后保留相同预填，三项 iOS 画布测试通过。该预填只在临时副本进行。

## Q-10 待验

- 本机缺 Android SDK、NDK、Gradle 和设备。Linux 专用作业按[固定工具链](../../../../.github/workflows/ci.yml)连接 API 35 模拟器后执行 `BASIS_ANDROID=required bash scripts/ci.sh`。要求两种目标 ABI 的 .so、普通 APK、单元测试和设备测试均成功，ChartTest 的 gestures、journey 和 board 各一次，实测 MotionEvent、Bitmap 像素、损伤、原生滚动和退出。缺项应令作业失败。
- Linux 普通作业运行 `bash scripts/ci.sh`，验证 C11 真实归档和同构回放。两端真机按[运行说明](../../run.md)操作图表和白板，记录系统、设备、负载、构建和反复退出资源。Android 设备、Linux 及双端真机均未计为本轮实测。

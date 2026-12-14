# M-03 S2 拒收恢复、换池和三次无帧退出

实现检查点 `c137f39`。延续 [E4 a 共享段落](../cycle-7/README.md) 和 [c8 边界](../cycle-8/README.md)。本步新增 [E4 b、c 回放](../../reference/replay.md#e4)和门禁，不改变产品入口、接口或协议。[普通页面操作](../../run.md)与自动回放共用 canvas 根。多指和滚动在普通入口及回放均可操作，拒收、换池、背板丢失和控制绘制完成时机由测试触发。

## 复验顺序

在原仓根运行，使用本轮含证据的检查点和保留历史的干净克隆。三个依赖严格只读。下列分项脚本用于本机 macOS 分级，依赖 Xcode、iOS 模拟器、已有的仓内 JDK 17 和 API 35 编译依赖。完整历史用于复现旧代码的反例。脚本均应退出 0，故障脚本须先命中指定断言再通过还原检查。

```bash
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
source_repo=$PWD
export DELTA_DIR=$(cd .deps/delta && pwd -P)
export LAYOUT_DIR=$(cd .deps/layout && pwd -P)
export LOCUS_DIR=$(cd .deps/locus && pwd -P)
export BASIS_JAVA_DEPS="$source_repo/_build/android-source-check"
mkdir -p _build
dest=$(mktemp -d "$source_repo/_build/verify-c9.XXXXXX")
git clone --local "$source_repo" "$dest"
cd "$dest"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
e=docs/embedded-canvas/evidence/cycle-9
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/test-native-host-gate.sh
bash scripts/ci.sh
bash "$e/checks.sh" independent
bash "$e/checks.sh" native
bash "$e/checks.sh" simulator
bash "$e/compare.sh"
```

[分项脚本](checks.sh)按前置条件分组。independent 只需源码和本机编译工具，native 读取本轮归档、JVM 类、iOS 两个目标及测试日志，simulator 在私有副本运行 UIKit 负例与还原，只在模拟器空闲时运行。每项日志写在 `_build/e4-checks`。最后的[旧行逐字对照](compare.sh)使用本机同一个模拟器和字体网格，不作为其它设备的像素参考。不同设备按 `scripts/check-canvas.py` 由实测框和当前密度推算像素数。

## E4 b 连续帧与持有

[输入表](../../../../src/app/canvas_wbtest.mbt)与[生成器](../../../../scripts/canvas-journey.py)同步提供给 [C11](../../../../platforms/shared/canvas_caption_test.h)、[UIKit](../../../../platforms/ios/ChartTests.m) 和 [Android](../../../../platforms/android/app/src/canvasTest/java/lab/fluxion/basis/ChartTest.java)。[判定器](../../../../scripts/check-canvas.py)独立按冻结序列核对每行和所有提交字节。内存直接走结构帧并检查编码解码，归档走 wire。归档在确认包头与段落池代属于当前会话后才把池代转为 1 或 2 以便逐字比较。表中计数为该帧增量，基准为该帧后真实宿主的确认序号。A 是甲，B 是乙。

| 帧 | 逻辑与展示 | 图表与白板损伤 | 基准 | 指令 / 字节 |
|---:|---|---|---:|---:|
| 0 | A1 同时在树、图和标签 | 两块全绘 | 1 | 3 / 1176 |
| 1 | 启动 A1 绘制，拒收 B2。树与图转为 B2，展示与在途仍用 A1，候选清空 | 字形框 112,16,32,32 被拒 | 1 | 2 / 480 |
| 2 | 静止恢复，B2 展示，A1 仅由在途持有 | 两块全绘 | 2 | 3 / 1176 |
| 3 | 完成绘制，首次回收 A1 | 两块跳过 | 2 | 0 / 0 |
| 4 | 页宽 352，两个框左缘从 32 变为 48，B2 未重测 | 两块全绘 | 3 | 2 / 1176 |
| 5 | 密度加倍，B3 取代 B2，后者回收 | 两块全绘 | 4 | 3 / 1176 |
| 6 | 白板背板丢失，B3 保持 | 仅白板全绘 | 5 | 1 / 200 |
| 7 | 旧池最后的 B3 释放，新池从 B1 开始，旧控件退出 | 两块全绘 | 1 | 3 / 1176 |
| 8 | 旧代 D7 返回 −1，序号、路由和展示不变 | 两块跳过 | 1 | 0 / 0 |
| 9 | 新代 D7、M7、U7 返回 7、7、1，P 到 64，Q 仍在 80 | 仅图表 52,52,24,40 | 2 | 1 / 568 |
| 10 | 静止，保持 B1，随后关根回收 | 两块跳过 | 2 | 0 / 0 |

运行 0 的 `input` 记录运行号、帧、输入、指针、同步响应、活动指针与捕获。−6 表示旧代 Down。UIKit 在当前 UIView 的局部坐标以同一个触点对象送入三个 responder，核对回调中的原生身份和父级状态。Android 测试经页面分派 MotionEvent。运行 0 的 `state` 后依次为运行号、帧、提交数、展示 ID、图认领与退役、测量与退役、最终回收和 38 项 [App 计数](../../../../src/app/app.mbt)。移动端再加本帧像素、累计原生控件测量与排版。资源计数在换池后从头计，App 累计量保留。11 帧中 6 次接纳的业务输入、3 次路由、5 次布局求解、6 次缓存命中、14 次访问、11 个变化框、18 条指令、7128 字节。指令和字节计入被拒候选。没有响应式文本或颜色订阅执行。图表和白板的外观以手绘的冷态参考逐像素核对，另查标记颜色和字形。UIKit 使用本机 3 倍与 6 倍网格、sRGB 和相同的 CTLine，标签绝对框为 (16,488,32,32)。内存与 C11 使用 1 倍和 2 倍网格，按各自独立的行掩码或字形几何核验。此处的白板丢失是实际丢弃该块背板，另一块仍在展示。

## E4 c 与退出顺序

运行 1–3 各只有两帧。首次确认共用 A1 的标签与图后，开始绘制并按下 P，第二帧保留一指和捕获，没有第二次提交。关根时 Memory 检查该标记实际收到 Cancel、Leave 各一次，活动指针、捕获、监听、场景节点、退役、树、调度和作用域计数归零。归档通过同一个 App.dispose 检查严格诊断，销毁后实例、代数和迟到触摸无效。UIKit 在关闭前后检查原生滚动、触点、背板、调度和展示，关根后仍有一个被绘制持有的实物。结束绘制后每轮回到零。此段没有下一次 tick。

额外[退出切断测试](recovery.sh)从拒收至恢复、尺寸与尺度变化、背板丢失前后取 6 个时点，分别直接关根或换代后再关根。指针 0、31 交换 P 和 Q，同时让白板捕获与 P 同号的指针，保留两个未结束的 A 绘制。换代时旧输入失效，在新代再次捕获三指。关根前后的 Cancel 与 Leave 计数只统计监听标记的路由，另独立检查两块的触点表、场景与路由严格诊断和新旧池的最终释放。[三后端各 24 组、48 个读者](cycle-9-recovery.txt)，按反序结束，重复结束无效。

## 计数与覆盖

- 同一 [Memory](memory.txt) 和 [C11](roundtrip.txt) 各 214 行，与旧版共同的 169 行逐行一致。新增 11 份包、17 帧、13 条即时输入和 4 次退出。[UIKit](ios.txt) 共 165 行，增加 34 行，不重复输出原始包。原有 131 行与[归档的 90 条边界记录](bounds.txt)保持一致，见[逐行复核](compare.txt)。每路 E4 共 22 帧，另查两种拒收池边界。内存与 C11 各比较 3,194,880 个像素，模拟器比较 28,753,920 个像素。此处像素数只计两个局部画布的每帧一次对照。
- [K1/K2 来源与耗时](cycle-9-coverage.txt)列出生成接口的 17 种绘制类型、应用支持的四种编码、7 种路由事件及归类、16 种外部输入、六个可选入口和实物符号、Objective-C 选择器、API 35 动作常量和 Java 字节码。五次进程耗时中位除以 214 行，Memory 每行 0.50961 ms，C11 每行 0.300738 ms。各项判定器另外计时。重用已发现的共享段落测试，缺少新表、遗漏执行、错行或重复输出会在输入检查、回放或记录比对失败。
- [Android 编译](cycle-3-compile-android.txt)使用仓内 JDK 17 和 API 35，实编生产类、六个测试、21 个 JNI 方法及 7 个回调。另在 [E4 b、c 的桌面 JVM](cycle-9-jni.txt) 用真实库执行 `-Xcheck:jni`，核对完整的帧几何、损伤、字形位置、标签与树图持有、输入响应和换代，四次关闭后会话数均为零。沿用 [E4 a 的 JVM 测试](cycle-7-jni.txt)和[传输负例](cycle-7-negative-jni.txt)。均未计为设备测试。
- [E1–3 与普通入口](cycle-7-ordinary.txt)及[旧驱动与负例](cycle-7-prior.txt)覆盖普通页面保持共享 A 时的 10 个交互、清除与重复混合、背板丢失后的终结和触点复用、动作识别及注册，另查[边缘](cycle-5-edge.txt)、[同号触点](cycle-6-ownership.txt)、[多个幸存指针](cycle-6-accept6-chain.txt)、[Android 回调](cycle-6-accept6-android.txt)、[路由变体](cycle-6-qualify.txt)、[语义负例](cycle-6-negative-android.txt)和[注册变体](cycle-6-registrations.txt)。旧驱动中的 XML 与转换日志只检查判定器能否拒绝缺项。
- M-03 五张卡片继续按 c7/c8 脚本复测。EC-C7-01 用[原 35 组](cycle-7-accept7-grid.txt)、[归档的旧错与还原](cycle-8-archive.txt)、[98 组缩放与仅图持有路径](cycle-8-paths.txt)。EC-C7-02 用[预览句柄](cycle-7-accept7-preview.txt)、[异常测量的故障与还原](cycle-8-negative.txt)。另有两类[独立交错](cycle-8-accept8.txt)。EC-C7-03、04、05 用[记录错误、回调与早退变体](cycle-7-negative.txt)、[C11 负例](cycle-7-negative-native.txt)、[39 组网格](cycle-7-geometry.txt)与[双绘制](cycle-7-chain.txt)复验。[UIKit 负例](cycle-7-negative-ios.txt)分别命中字形区为空、过早回收，还原后重新发现 5 项并核对 E4。

## R-06 负例与开发中断

[源码故障与还原](cycle-9-negative.txt)使用临时副本，避免写入生产文件。省略带标签的恢复在拒收后的首次静止失败。将新代首次拖动改为全绘不会改变正确像素，但独立检查能检出第 9 帧错误包。允许旧代按下得到 7 而非 −1。关闭时跳过标记取消导致 Cancel 为零。关闭时直接释放在途段落导致检索 A 的 Map 失败，脚本要求特定回放、函数及 Map 访问同时出现。全部还原后重新比对 57 条 E4 记录。

- 首次注入跳过恢复时，[旧池边界断言先失败](boundary-first.txt)，还未抵达新增旅程。第二次临时跳过旧池边界时，新旅程已命中，后一个全绘变体却因[记录缺行](omitted-pools.txt)失败。这两次脚本退出 1，均未计作完整资格证明。最终只在第一个变体的副本隔离旧入口，全绘变体及还原均用完整记录。
- 新 C11 夹具开发中，首次为旧驱动误清了持久背板，原有字形逐像素断言失败。限制为恢复旅程检测物理尺度变化。其后把换代后的旧主机字段清零当作失效条件，实查 `basis_replace` 后改为经旧实例和新实例分别试发旧事件。旧实例已从会话中摘除，旧代在新实例上也不能命中。UIKit 测试初版的局部变量 id 与 Objective-C 类型重名，编译退出 65，更名后以正常分派重跑。以上均为开发期夹具失误，没有改变产品语义、错误容忍或权威测试。

## Q-10 待验

1. 本机无 Android SDK、NDK、Gradle、adb 或可运行设备。按[专用作业](../../../../.github/workflows/ci.yml)使用 JDK 17、Gradle 8.9、API 35、Build Tools 35.0.0、NDK 27.2.12479018 和 CMake 3.22.1，连接 API 35 模拟器执行 `BASIS_ANDROID=required bash scripts/ci.sh`。查两个 ABI 的库、APK、主机单测及实际设备六个 ChartTest 方法。逐项核对 E1–4、12 组背板丢失终结、真实 Bitmap 与同机冷绘、父级接管、语义顺序、静止恢复和三次无帧退出。标签与图表应共用同一 StaticLayout，换代后旧事件无效，最后一个在途结束才清空旧池。设备上另按 c8 缩窄已移除原生标签的页面，确认图中文字仍在，标签没有复活。
2. Linux 在普通作业执行 `bash scripts/ci.sh`。核对三后端、六个入口、C11、ABI、214 行回放和故障传播。macOS 的归档与链接没有验证 Linux。
3. 签名真机按[普通应用](../../run.md)重放多指、父级接管、图元增删、背板重建、反复挂载与退出。开启 VoiceOver 和 TalkBack，核对按序读到 P、Q、白板操作区、已加图元、原生标签，增减、移动和删除达到触摸等价结果，删除后焦点仍可操作，旧元素不能重新激活。记录实际设备、系统、刷新率、构建、输入、堆与平台引用趋势。真实读屏、设备行为和性能均未在本机实测。

## 统一门禁与环境

[工具链、只读依赖与分派](setup.txt)和[统一门禁摘录](gates.txt)。本机 macOS arm64、Xcode 27.2、iPhone 18 Pro 模拟器，未安装系统 JDK，仓内 JDK 17 用于编译及 JVM 回放。执行 `bash scripts/update-mbti.sh` 后逐包检查，无接口差异。执行 `bash scripts/ci.sh` 退出 0，零警告，三后端各 119 项，iOS 五组共 55 项，331 个故障被检出。摘录保留每项注入结果至前 350 字符。正式回放以[分项退出码](checks.txt)和本目录各脚本的实际记录核对。源码副本与 CI 并行，依赖真实构建的检查在本轮对应产物就绪后执行，模拟器测试串行。开发中的两次脚本失败保留在上节，调整后整个 independent 组已重新运行。本轮无付费资源，未改上游。

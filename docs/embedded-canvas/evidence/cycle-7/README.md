# M-03 S1 共享段落与最后一次释放

[普通页面](../../run.md)和 [E4 a](../../reference/replay.md#e4) 使用同一个 canvas 根、测量池、排版树、画布图和提交回调。产品检查点 `3da9b0b`，补充网格修复和回归 `d8fcdfa`。本圈只交验 E4 a 和与 R-05 有关的回收边界。E4 b、c 的完整时序及 R-06 留在 S2。

## 复验顺序

依照 [c4 克隆准备](../cycle-4/README.md#复验)在原仓 `_build/` 下新建保留历史的干净克隆。令 DELTA_DIR、LAYOUT_DIR、LOCUS_DIR、BASIS_JAVA_DEPS 指向原仓四个绝对目录，TMPDIR 指向克隆内的 `_build/tmp`。在克隆根执行以下命令，要求各脚本退出 0。模拟器只供一个命令使用。若只检出产品检查点，令 e 指向原仓的本目录。

```bash
export PATH="$HOME/.moon/bin:$PATH"
e="$PWD/docs/embedded-canvas/evidence/cycle-7"
prev=docs/embedded-canvas/evidence/cycle-6
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/test-native-host-gate.sh
bash scripts/ci.sh
bash docs/embedded-canvas/evidence/cycle-3/compile-android.sh
bash "$e/coverage.sh"
bash "$e/jni.sh"
bash "$e/negative-jni.sh"
bash "$prev/accept6-android.sh"
bash "$prev/accept6-chain.sh"
bash "$e/geometry.sh"
bash "$e/chain.sh"
bash "$e/ordinary.sh"
bash "$e/negative-native.sh"
bash "$e/negative.sh"
bash "$prev/ownership.sh"
bash "$prev/registrations.sh"
bash "$prev/qualify.sh"
bash "$prev/negative-android.sh"
bash docs/embedded-canvas/evidence/cycle-5/edge.sh
bash "$e/prior.sh"
bash "$e/negative-ios.sh"
```

[版本、依赖、生成接口及分派](setup.txt)和[分项退出码](checks.txt)。`App::flush`、`App::reconnect`、`App::dispose` 各增加可选的 canvas_lease。注册段落时必须传入当前池的回调，换池时传出发池的回调。三处遗漏均在改变状态前拒绝。无段落入口仍可省略。C11 的 BasisCallbacks 追加同一函数，所有宿主与归档一起重编。带符号 ID 只在本池解释，正值认领图持有，负值来自该图的实际排空。视图树的测量退役另用已有 release。一次持有不因一帧有多个引用而重复认领。

## 每帧的实物和信号

在两端普通入口首次 tick 前发送 Caption。自动测试中 E1–3 选择原有不带标签的初态以保留字节和像素回归，E4 选择普通入口的带标签初态。相同的[输入和错误位置表](../../../../src/app/canvas_wbtest.mbt)经 [生成器](../../../../scripts/canvas-journey.py)提供给归档和两端。帧 1 先换绑，再以同一字号测量预览「乙」，执行图 A→B→A，中间不排空。B 的临时测量持有先解除，排空只收到 B。帧 1 与 2 间，以旧 65540 发送 Switch 返回 −1，随后以 131076 移除标签。帧 2 持续使用图中同一实物 A。

| 帧 | 该池的 A 在帧后由谁持有 | 图累计认领 / 退役 | 测量 / 测量退役 / 最后回收 | 本帧宿主指令 / 字节 | 背板变化 |
|---:|---|---:|---:|---:|---|
| 0 | 树、标签展示、图 | 1 / 0 | 1 / 0 / 0 | 3 / 1176 | 两块全绘，图中 (112,16,32,32) 显示甲 |
| 1 | 树、标签展示、图 | 2 / 1 | 2 / 1 / 1 | 2 / 480 | 仅字形框，释放的是 B |
| 2 | 图、在途 | 2 / 1 | 2 / 2 / 1 | 1 / 80 | 无，原生标签退出 |
| 3 | 在途 | 2 / 2 | 2 / 2 / 1 | 2 / 32 | 卸载图表，白板保留 |
| 4 | 无 | 2 / 2 | 2 / 2 / 2 | 0 / 0 | 无，结束在途，重复结束无效 |

[Memory](memory.txt)、[C11](roundtrip.txt)、[UIKit](ios.txt) 的帧号后依次为原生标签 ID、图认领和退役、测量和测量退役、最终回收、38 个 [App 统计](../../../../src/app/app.mbt)，移动端再附实际像素数、原生测量和排版累计值。计数口径见[既有统计](../cycle-6/README.md)。最后三项以当帧仍挂载的对象为集合，退出后集合变小。文字塑形读测量回调，UIKit 无 Android 式 View 测量。布局求解累计 1、2、2、2、2。帧 0 首次提交 4 个框，之后只变绑定或删除，累计变化框仍为 4。没有指针补丁或订阅执行。帧 3、4 余 7 个作用域、2 个布局节点、3 个场景节点，无监听、指针和捕获。关根执行严格诊断和持有收尾。

标签按页面未扣滚动的布局框 (16,488,32,32) 展示，图中文字为最后一个平移后的黑色 DrawTextRun。页面和图中都采用该池排版树采纳的 ID。内存和 C11 用固定字形位图从实物读行，另按独立的像素条件逐点比较。UIKit 用相同的 CTLine 分别绘制原生标签与图表，独立冷绘图表全图并另查字形区深色像素。标签逐帧核对绘制回调和对象身份。释放后检查弱引用失效。Android 用同一 StaticLayout，测试含标签位图对照、图表冷绘和池引用断言，设备结果待补。五帧内存及 C11 各对照 327,680 像素，UIKit 在 3 倍尺度对照 2,949,120 像素。

拒收分支独立挂载。A 已进入在途，B 被纳入树和图，提交拒收，候选清空，展示仍为 A，平台保持两个实物。分支 0 不再给帧，直接关根。分支 1 重试展示 B，换到新宿主，乙在新池重新从 ID 1 编号，与旧池 ID 1 的甲实物不同。两分支都先回收旧池 B，结束旧绘制后才回收 A。新池只回收 1 个实物。桌面 [JNI](jni.txt) 还从拒收直接换池，核对两套回调与零会话。该探针没有 Android View。

## 登记与故障注入

- [检查器](../../../../scripts/check-canvas.py)自 locus 接口和 wire 常量取 17 个绘制类型，允许 1、2、9、16。16 仅接受固定字形框、唯一末尾黑色文本、无额外基线和装饰的 136 字节记录。旧 80 字节矩形被换成 16 仍应拒绝。v3 外层 bit 17 表示新增的 48 字节记录，含标签代数、图 ID、标签 ID 或 0、池代和四个逻辑坐标。C11 在打印前验证两处池代，再统一显示为 1。E4 a 的 4 个包按独立几何、操作和字节常量构造。Memory 与 C11 各 12 行，UIKit 8 行。K2 查 7 个指针类型及 16 个外部输入，包括 13–16 四种业务动作。进入和离开由路由合成，触摸入口没有 Wheel。
- [覆盖与成本](coverage.txt)列有实际产物的 ABI、iOS 两构建符号、API 35 动作常量、触摸分支、语义回调及 Java 字节码签名。Memory 和 C11 各执行 5 次，每次核对 E1–4 共 169 行，取进程中位毫秒除以行数。各检查器另列按行判定成本。Android 实编 [6 个测试、21 个方法及 7 个回调](compile-android.txt)。[JNI 移错 ID 或漏图退役](negative-jni.txt)均在传输检查断言失败。
- [三后端边界](negative.txt)先在真实源码副本移除最后使用保护、漏图释放、错写 ID、漏绘、接收旧代、漏查非活动字段和逐入口漏回调。提前回收使检查找不到第 3 帧的 A，触发原生 Map 取值中止，其余均为断言失败。[归档负例](negative-native.txt)对早退、漏退、漏绘、误收非活动装饰字段、丢失段落实物逐个核对中止位置。还原后重新编译并比对。另见 [UIKit 负例](negative-ios.txt)。只给两条既有断言加可辨识说明，变体的应用测试应分别报告字形区为空与帧 3 持有计数过早归零，还原后按原 runner 发现 5 项。[第一次的附加判定](ios-fixture.txt)在临时副本内缺少 .deps/locus。两条目标负例和还原后 5 项发现已有记录，该次脚本整体退出 1，未计通过。附加判定改由原仓根读取同一版协议，再整组复跑。
- [两次在途绘制](chain.txt)在首帧前或已有画布后开启，分别从六个位置停止给帧并关根，最后一个在途完成前不得收回 A。无回调、旧绑定、错误参数与接替池不能支持图持有时必须保持有效业务状态。[带标签的交互](ordinary.txt)在同一 A 上对照 10 次输入后的图表和白板，含拖动、白板叠加和清空、调整标记，各后端逐点核对 819,200 像素。
- 保留 E1–3 的 [同号触点与换绑](ownership.txt)、[32 种残余捕获](accept6-chain.txt)、[Android 多指终结](accept6-android.txt)、[注册](registrations.txt)、[路由反例](qualify.txt)、[辅助动作反例](negative-android.txt)、[逐像素边界](edge.txt)、[背板丢失与重叠负例](prior.txt)。prior.sh 在上轮临时适配的基础上补入新回调、新测试和日志行。XML 及转换 UIKit 日志只验证 Android 判定器会拒绝漏发现、缺换池和旧标签，未计作设备证据。

## 开发反例与范围

任务基线 b883f56 没有本画布。以下反例均针对本步新实现。仅最后一组已进入产品检查点 3da9b0b。自查取自 [FR-03](../../../frame-recovery/retro.md)、[WL-C5-01](../../../windowed-list/retro.md) 和 [EC-C1-02](../../retro.md) 的共同边缘与小视口输入，另从新协议的入口、字段和持有者反推断言。

1. [偏移 1016](record-red.txt)的无效颜色位被结构解码后丢弃。Memory 现检查按同一帧重编码逐字节相等。C11 直接查记录长度、形状、颜色及非活动字段。按结构段和外层记录列出的 19 个偏移在两路均以初始 1176 字节实包翻一位。还原漏查变体见 [negative.txt](negative.txt) 和 [negative-native.txt](negative-native.txt)。
2. [未传回调](missing-red.txt)时首个提交尝试仍改变持有。按当前池、离任池、关根三个释放边界分别测试。未开启标签的调用没有图认领，仍可用原接口。测试同时检查拒收移除标签、拒收卸载图表和仅余图时换池。触摸、绘制流和白板均不自行释放测量结果。
3. [0.002 倍首帧](geometry-red.txt)中标签两条边会舍入至同一像素。独立于文本测量结果，标签至少占一个物理像素，在窄于一个像素的逻辑宽度上按视口边缘裁限，仍由布局统一对齐。图和白板已按同类规则处理。仅图持有时换尺度也需重新采纳文字。
4. [换池时使用旧网格](replace-red.txt)可在 3da9b0b 重放。先以 320×480、比例 1 挂载，再用新池按 0.25×480、比例 2 接替。旧版先更新样式，再替换标签节点时从尚未发布的 App 尺寸重建，提交的标签越过页面右边缘。原检查分开验证了新挂载、同池改尺寸和同尺寸换池，均不触发组合。修复将每次挂接的目标样式显式传入。[新旧回归](negative.txt)使用原提交的三份源码配新用例，分别检查原生标签仍在和仅图持有两种状态。[三后端](replace-green.txt)按 13 个尺寸逐个验证新池身份、旧池在途与拒绝时旧池可继续使用。[归档](geometry.txt)共 39 组，对照无标签基线的挂载、改尺寸、换池各 13 个结果。30 组接纳后可再次提交，9 组拒绝的视口连自身都无法形成正像素面积，无须分配新池。

## Q-10 待验

1. 本机缺 SDK、NDK、Gradle、adb 和 Android 运行设备。依照[专用作业](../../../../.github/workflows/ci.yml)固定工具链运行 `BASIS_ANDROID=required bash scripts/ci.sh`，含两个目标 ABI、APK、主机测试及 API 35 模拟器。检查 ChartTest 的 gestures、journey、board、surfaceLoss、interaction、sharedParagraph 都实际执行一次，设备日志出现 E4 的 5 帧、1 次关根和 2 种池边界。标签和画布使用同一 StaticLayout，图表每次重绘与同机冷绘一致，移除标签、拒收和换池后持有符合表格，最后在途结束后池为空。设备触摸、系统滚动、真实 Bitmap、调度和辅助树仍按 [c6](../cycle-6/README.md#q-10-待验)逐项追验。
2. Linux 运行 `bash scripts/ci.sh`，检查同构后端、六根 C11 归档、ABI、19 项段落错误位置和释放顺序。macOS 上的构建不计 Linux 实测。
3. 按[普通应用说明](../../run.md)在签名 iOS 和 Android 真机上核对实际滚动、多指、图表文字、白板下方原生标签、后台与退出后资源。使用 VoiceOver 和 TalkBack 核对 P、Q、白板及形状的朗读、可达顺序和等价操作，标签可单独朗读甲，不拦截两指拖动。移除旧控件后不得再次激活，复验焦点位置。留存设备、系统、版本、操作和内存记录。上述实测均未用桌面替身或模拟报告抵扣。

## 统一门禁与复核

[首次门禁摘录](initial.txt)对应早期产品，未覆盖新增加的网格组合。补充回归与修复后的[完整门禁摘录](gates.txt)保留三后端发现、ABI、平台发现、统一判定及 322 个故障的实际结果。为控制体积，单条故障只保留前 350 字符。三后端各 117 项，iOS 五组 29、3、9、9、5 项，零警告，退出 0。两次运行的 Memory 和 C11 各 169 行、UIKit 131 行、尺寸与输入边界 55 行分别逐行一致。本次五轮全回放中位耗时按行折算为 Memory 0.473479 ms、C11 0.264395 ms。

# M-01 S2 · A2 复跑与计数

本步产品检查点 `b264666`，位于 `codex/basis-integration`。环境为 macOS arm64、Moon 0.1.20261207、moonc 1.0.0-rc2+ca74ebe6d、Xcode 27.2、iPhone 18 Pro 模拟器 iOS 27.2。上游 delta `77b41bb`、layout `c36d709`、locus `bb7d918` 只读。先执行 `bash scripts/update-mbti.sh`，接口仅 app 增加 `document`、`Column::document_toolbar`、`App::dismiss_toolbar` 和九个 EditorEvent 分支。随后执行 `bash scripts/ci.sh`，摘录见 [gates.txt](gates.txt)，工作目录日志在 `_build/a2-final.log`。

CI 日志末尾为第 113 个预设故障被拒和最终成功行，脚本在 `set -euo pipefail` 下以这条 echo 结束，故脚本退出码据此推断为 0。脚本结束后另存退出码的外层 zsh 使用其只读变量 `status`，外层命令返回 1。见 [最小复现与末行对照](collector.txt)。未用外层状态推断某个门禁通过。验收者在干净克隆中请直接记录 `bash scripts/ci.sh` 的返回值。

## 样本、人口与观察

- [同源输入](../../../../src/app/adaptive_wbtest.mbt) 的 a2 由 `scripts/editor-journey.py` 生成 C、XCTest、Android 输入表。模式 6 调用公开 `document`，它在 A1 的 `adaptive` 根上添加工具区。真实按钮动作在 MoonBit 中累计，并调用组件传入的闭包。A2 的业务预期到动作次数为止。示例不另开预览页。模式 5 仍跑 A1。业务 129 通过常规方法移走工具区、清空同一 RxList。普通独立安装入口和富文本、图片分别按 S7、S3–6 计划。
- 工具区所在页由同一 LayoutEngine 求解。外层纵向 Flex 的子项是工具区和滚动列，横向 Flex 标题吸收宽差，按钮内的绝对定位前景与按钮重合。单一 `Toolbar` 命令在同一 editor 下行批次传递 5 个边缘和展示标志。拒收不推进显示状态，重试不重新求解。上层布局、标题、按钮、指示和三个属性订阅由同一子作用域持有。该作用域退出时保留滚动列父级。除 A2 外独立覆盖七个密度、纵横屏非整数边距、键盘与焦点可见，见 [toolbar_wbtest.mbt](../../../../src/app/toolbar_wbtest.mbt)。
- `scripts/protocol_types.py` 以 Moon 编译器和 Clang AST 对照事件与命令。E1 使用全挂载子集，W1 增补 Scroll 与 Window，A2 覆盖九个工具区事件的有效与非法来源、字段和载荷，检查每个当前命令的成功与损坏帧。A2 的事件位图为 8176，命令位图为 62。未识别类型、错码、遗漏和额外记录均失败。沿用完整导出、JNI、Moon 发现、XCTest 符号及 Android XML 检查。UIKit 应用镜像与 Android 应用 DEX 注册检查增加标题与按钮，逐帧核实实际子视图、有效输入目标与不独立命中或读屏的前景。
- 内存与 C11 观测已确认的工具区标志、共边和屏内行。内存每帧另起完整编辑树冷解，C11 核对各行与业务快照。原生端额外读取标题和按钮文本、系统编辑文字、角色与可见性、顺序、颜色、真实框和触控目标。UIKit 查询显式 accessibilityElements、accessibilityLabel 和 traits，Android 查询控件类型、文本、importantForAccessibility 及 traversalAfter。此处没有操作实际 VoiceOver、TalkBack。UIKit 逐次调用 UIControl 事件，实测命中与无障碍激活。前后台经当前窗口 scene 的通知入口，深浅色先按序列受控投递，再单独改 UIKit trait 验证系统订阅与调度。Android 在 Activity 中接入 onPause、onResume、onConfigurationChanged，设备回放注入 MotionEvent、配置和同一生命周期输入。
- `work` 为累计输入序号、文本绑定、标题颜色绑定、背景绑定、按压绑定、求解、布局缓存命中、visited_nodes、确认变化框、提交命令与字节、Clear 数，随后是活跃作用域、效果、边、布局节点、待调度和排队事件。工具区几何变化计标题、预览与前景三个框。`native` 是原生测量、排版、编辑输入长度同步裁定。UIKit 统计尺寸查询与 layoutSubviews，Android 统计 onMeasure 和 onLayout，在 A1 的编辑测量基础上加入标题与按钮。内存、C11 此列为 0、应用的编辑列与行框数、0。输入每次最多一个提交尝试，按压与取消同帧只发布最终状态，不跨帧借用。局部卸载后确认仅留空列及其根订阅，无行、手势、队列或未确认展示。根关闭无下一帧，核对运行时、布局、调度和平台解绑。该组未创建场景、指针路由、塑形池条目或异步任务。

## 自查与反例

- [UIKit 红例](ios-red.txt) 来自真实模拟器。首次检查发现默认文本框 accessibilityValue 为空，且只通过控制器监听系统样式，无法及时观察视图自身样式。改为在系统编辑框当前内容上动态提供标签，按视图 trait 注册并在帧边界复核，首次确认、换代和局部摘除同时处理注册。测试从读取默认 value 改为直接断言所需的 label，另核对真实文本、首尾复用顺序和未展示行排除。系统样式用同一 XCTest 验证。另发现 UIButton 的标题换色会触发一次布局，累计从 47 到 48。移走按钮主题标题色写入，改用深浅色共同的高对比按钮。同一零布局断言在步骤 10–13 全部保持 47。
- [换代红例](reconnect-red.txt) 在测试首个实现时，将已完成的按下、释放和未完成的按下排在同一批，换代时过滤旧事件导致动作丢失。在现有唯一消费顺序里处理已完成动作，新宿主确认前结束旧手势。另验后台期间忽略触发、取消后迟到释放和重复释放、局部摘除被拒时旧控件事件不能再写业务、换代前后台恢复及无下一帧根销毁。[相同回归和全序列](moon.txt) 通过 `moon test --target native ./src/app/adaptive_wbtest.mbt ./src/app/toolbar_wbtest.mbt -v` 取得。上述问题均在新能力开发中发现，任务前没有文档工具区或相关事件。既有独立按钮采用另一协议，原有帧和复用测试仍由 G 全跑。
- A2 新增六个 CI 故障。另在仓根执行 `bash docs/adaptive-content/evidence/cycle-2/qualify.sh`，对实际 C11 和 UIKit 日志各改六处，包括控件顺序、重复提交、失焦后动作、纯色额外排版、注册和错误路径缺项。每次仅改一个观测，复原后复测两端，详见 [脚本](qualify.sh) 和 [结果](qualify.txt)。未知 A9 现在按未知组拒绝，故本步检查该理由，历史 S1 脚本对应断言预期的文案已变化。以 `python3 scripts/check-adaptive.py` 分别传入 moon、c11、ios 和对应日志，含类型发现，每档五次取中位，见 [timing.txt](timing.txt)。

## 环境分级与 Q-10

- 本机缺 Android SDK、NDK、Gradle、adb 和 Android 设备。用仓内已有 JDK 17 与 API 35 依赖执行 `bash docs/adaptive-content/evidence/cycle-2/jni.sh`，编译主源码、editorTest 与 JUnit，4 个单测。真实 javac 头、实际导出库、桌面 JNI 的 `-Xcheck:jni` 经 A1 和 A2 各 32 轮，A2 共 576 tick、480 确认，关闭后会话归零。见 [脚本](jni.sh) 与 [java.txt](java.txt)。桌面测试未实例化 Android Views。
- 在 SDK 35、NDK 27.2.12479018、JDK 17、Gradle 8.9 及 API 35 设备上以 `BASIS_ANDROID=required bash scripts/ci.sh` 执行专用作业。要求两种 ABI、设备加载、EditorTest.registration、WindowTest.adaptiveWindow 和 WindowTest.documentToolbar 在 XML 各一次，通过全部既有测试。K1 A1 与 A2 须分别为 12/0/0 和 19/0/0。Linux 与远程固定组合按 .github/workflows/ci.yml 复跑。
- 真机另在同一文档上用真实后台切换、系统深浅色、物理按压及 VoiceOver、TalkBack 验证可操作性与首尾滚动后的阅读焦点、编辑输入和退出，不将模拟器通知回放当作真机实测。

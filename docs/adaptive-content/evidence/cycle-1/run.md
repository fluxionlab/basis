# M-01 S1 · A1 复跑

在 codex/basis-integration 上运行。环境与基线见 [d0](../d0/base.txt)，未改动上游。执行 `bash scripts/update-mbti.sh` 后核对 app 和 button_native 的接口，再运行 `bash scripts/ci.sh`。输出摘录在 [gates.txt](gates.txt)。全量输出在工作目录 `_build/a1-final.log`。测试入口由 `scripts/test-moon.sh` 和 `scripts/test-native-hosts.sh` 调用。

## 来源与同类

- Q-04 的 WL-03 指向窗口首行进入系统状态栏。检索 docs/*/retro.md 后回看 windowed-list/retro.md 与其 cycle-13 记录。按应用接缝检索编辑根的安装、重连、尺寸刷新、折叠输入、拒收、原生滚动容器和局部卸载。普通按钮不安装编辑列，沿用原有尺寸 API。非窗口编辑列同样使用新边距入口，没有滚动修正。窗口列保留原本的主动滚出焦点行行为，环境改变时才以当前聚焦的真实行边缘决定露出方向。
- [ios-red.txt](ios-red.txt) 用旧宿主和新 testWindowSafeArea 复现首行起点 0、UIKit 安全区顶 62。此前一次夹具未触发外观回调，没有挂载，不计作复现。修正后，同一 UIKit 测试以实际系统值和额外 12 点变化核对窗口与首行位置。
- 系统键盘前后窗口尺寸可完全相同。只在 viewDidLayoutSubviews 采样的初版未被受控尺寸序列检出，追加实际 UIInputView 后复现 [keyboard-red.txt](keyboard-red.txt)，键盘顶已到 650，窗口底仍为 840。保留同一回归，系统通知调度下一帧读取局部 keyboardLayoutGuide，实际结果见 gates.txt 的 Docked keyboard 行。退出解绑观察者、滚动代理和定时帧。此项实测自定义输入视图的停靠和收起，系统候选词及浮动键盘未由此证明。
- [a1 输入](../../../../src/app/adaptive_wbtest.mbt) 经 editor-journey.py 生成 C 与 Java 表。真实可替换 `@app.adaptive` 使用 RxList、@layout、既有视图确认及系统编辑。回放模式 5 选择该根，action 16 清空其业务行。零边距、纵横屏、重叠、底部比键盘大、单纯原点变化、同批聚焦、向上露出焦点、非法数字和零像素可用区另有测试。保留旧编辑轨迹，控制注册按 XCTest 应用镜像与 Android DEX 的既有 registration 测试核对。平台代码没有新的编辑控件子类、事件或线格式。新增 resize 导出、Java native 与 JNI 实现由 check-button-abi.py、check-jni.py 和 Clang 核对。
- 原生回放走真实控件选择、插入、布局及清理。受控 2 倍密度的 A1 以同样的 390×844 和 844×390 边界切换，UIKit 另测上述未覆写系统环境的安装与变化。Android 受控回放走 WindowInsets 派发，Activity 本身检查实际系统栏位置。旋转采用窗口尺寸回调，Android 为同一 Activity 保留常规旋转期间的宿主，其余需要重建的配置沿用换代路径。

## 读数

每行的 rect 为已生效的窗口框，offset 为实际滚动偏移，rows 为物化首 key 和数量（含预取）。focus 为已插入“好”且保持选区的 key，0 表示尚未编辑或已卸载。base 为确认序号，calls 是该帧提交尝试数。拒绝帧的树工作可前移，显示与基准不动。按全量 32 行和可用范围独立枚举可见项与相邻预取，按线格式计算字节数。内存额外每帧冷建完整布局树，逐行比较实际物化框与内容尺寸。

work 按顺序为累计原生输入快照、文本订阅执行、求解、缓存命中、未命中（visited_nodes）、已应用框、下行命令、字节、Clear 补丁，随后为活跃作用域、效果、边、节点、待调度数、排队事件。A1 只有一次 Clear，无移动或其它业务写入。环境用同步尺寸入口，逐帧输入见冻结样本。native 是累计原生测量、排版和即时输入仲裁。UIKit 记录 intrinsicContentSize、sizeThatFits、layoutSubviews 和输入长度裁定。Android 记录 onMeasure、onLayout 和 InputConnection 长度裁定。内存与 C11 的第二项为宿主应用的框数，二者没有平台排版。无只读段落、场景图、路由或异步任务。局部排空后保留空列、根订阅和宿主，核对所有行退出、父作用域为空、节点与调度。根无下一帧 close 核对运行时和布局 clean、控件解绑和平台资源释放。

## 环境分级与 Q-10

本机没有 Android SDK、adb 或连接设备。使用仓内 _build/android-source-check 已有 JDK 17、API 35 和 AndroidX 依赖，javac -Werror -Xlint:deprecation 编译 main、editorTest 和 test、生成 JNI 头，JUnitCore 运行 BoundsTest，另以 JDK 实际生成的 JNI 头编译动态库，启用 -Xcheck:jni 回放 A1 32 次和错代、NaN、关闭后回调，352 个 tick 后会话归零。见 [jni.sh](jni.sh) 和 [java.txt](java.txt)。另由 CI 执行便携 Clang C/JNI 与符号检查。以上不计 Android 设备实测。

- Linux 和远程固定依赖组合须在 .github/workflows/ci.yml 相应作业运行 `bash scripts/ci.sh`，所有适用项零警告，三后端、C11 各有 A1 的 11 帧及退出。
- 配置 SDK 35、NDK 27.2.12479018、JDK 17、Gradle 8.9 和 API 35 设备后运行 `BASIS_ANDROID=required bash scripts/ci.sh`。核对双 ABI、设备加载、WindowTest.adaptiveWindow 和 EditorTest.registration 在结果 XML 一次通过、实际控件与滚动位置、每帧工作、退出清理和 K1 A1 android 的 12/0/0。
- 实机旋转、真实系统输入法及真机性能须按架构指南 §7.2 分端重验。用同一 key 编辑到末尾，真实唤出键盘、旋转并收起，确认视口只避让一次，当前行、焦点、选区和已编辑内容保持，关闭后引用回到基线。本文不宣称整项或真机验收。

## 判定器复核

[内存输出](moon.txt) 来自 `moon test --target native ./src/app/adaptive_wbtest.mbt -v`。读取 `_build/hosts/editor/roundtrip.txt` 与 `_build/hosts/editor/ios.txt` 时分别调用 `python3 scripts/check-adaptive.py c11`、`python3 scripts/check-adaptive.py ios` 并在末尾传入相应路径。内存选用 `moon`。三种输入每档五次，计入编译器和 Clang 类型发现，见 [timing.txt](timing.txt)。在 G 的四条新增故障外，[qualify.sh](qualify.sh) 额外改变实际系统键盘坐标、注册测试、焦点、原生计数、确认序号、组名、提交次数和绑定执行数。八项均以指定错误被拒，恢复后重跑原始输出，见 [qualify.txt](qualify.txt)。

复现时先用未改宿主加上 testWindowSafeArea 的初始安全区断言。校正 UIKit 夹具生命周期后才取红例。早期 C 回放把 fixture 置于首次 open 前，访问尚未初始化的 MoonBit 全局表导致崩溃。按已发布初始化规则将该回放移到已有普通 open 之后，最终 C11 和桌面 JNI 入口均以首次 open 初始化。两项夹具错误均未作为产品缺陷或通过证据。

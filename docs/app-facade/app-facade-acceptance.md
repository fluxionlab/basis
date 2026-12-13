# 应用入口验收记录

## 未闭合缺陷

第 4 圈 **已完成**。在 8bfa0d0 的独立干净检出按[复跑步骤](evidence/cycle-4/README.md#复跑)核验 M-01 P1。未闭合交付路径缺陷组数 1 → 0。以下三张卡片保留发现时的事实与原阻塞判断，[本圈独立实测](evidence/cycle-4/accept-run.txt)确认均已闭合。

### AF-C3-01　已闭合　切换样例时启动旧标识下的应用

在 fd3a8dd 的新克隆按指南安装 counter，只修改应用目标的 Bundle ID，用共享 scheme 重新构建，再执行 `bash scripts/test-ios.sh --install windowed`。命令退出 0，新安装的产品包含 `_applyEditors`，启动的进程却属于原来的 `lab.fluxion.basis`，显示[计数器 0](evidence/cycle-3/accept-id-launch.png)。同一工程用生效的标识从 scheme 启动则显示[Row 1 至 Row 16](evidence/cycle-3/accept-id-actual.png)。在模拟器中只用新建临时标识，未使用签名身份或真实设备。基线 4d8d9a9 按当时发布的列表安装命令同样重现标识不一致。核心目标 2、编号 2–3 和 K2 均要求实际启动所选业务，故本项阻塞。

### AF-C1-01　已闭合　Android 单独运行导航测试缺编译输入

[覆盖层命令](../interactive-navigation/run.md#单独核对-android-覆盖层)和它同页指定的[系统分支命令](../interactive-navigation/evidence/cycle-6/run.md#门禁与分级移交)在普通 article 构建后直接运行设备测试。两条路径都要先编译 [articleTest](../../platforms/android/app/build.gradle) 全部源文件。[NavigationTest.java](../../platforms/android/app/src/articleTest/java/lab/fluxion/basis/NavigationTest.java#L4) 静态导入 NavigationJourney。[构建脚本](../../scripts/build-android.sh#L31) 仅在 test 模式产生该类。本机用两版脚本原样截取生成段，在空目录以 build 模式执行，JDK 17 和 API 35 编译相同主源集和测试源集。be75d50 缺类，退出 1，28 个错误。基线 4d8d9a9 退出 0，发现 4 项。此为源码编译反例，未执行 Gradle 或设备。

### AF-C1-02　已闭合　iOS 列表按签名步骤重建后接入按钮宿主

[窗口列表真机步骤](../windowed-list/run.md#q-10-追验)引用[打开工程运行 Basis scheme 的指引](../native-button-app/run.md#ios)。同一份 windowed 设备库，脚本生成的应用包含 `_applyEditors`，按指引使用默认 scheme 重建只有 `_apply`。两种未签名设备构建都退出 0。对照模拟器按脚本可见 [Row 1 至 Row 16](evidence/cycle-1/accept-window-script.png)，默认 scheme 启动成功但[页面为空](evidence/cycle-1/accept-window-scheme.png)。基线 4d8d9a9 干净克隆按原脚本重新构建设备版，重现相同回调差异。在本次明确要求核查的指引范围内。没有使用真机或签名身份。

## 根因与范围

以下两项为修复前的逃逸与同类核查。

- AF-C1-01，配置接线·scripts，逃逸 A。普通应用和回放隔离时遗漏了从普通构建进入独立设备测试的路径。[原生 runner](../../scripts/test-native-hosts.sh#L51) 在运行 article 前自行生成输入，设备作业又走 test，无法发现直接使用文档命令缺失的依赖。按 Gradle 源集核对 androidTest、editorTest、articleTest、canvasTest 及其真实导入。普通 APK 本身不需要这些类。十份指南中仅 article 有普通构建后单独启动 Gradle 设备测试的指引，方法过滤和整类过滤均会先编译同一源集。
- AF-C1-02，跨边界丢字段·跨模块，逃逸 A。[安装脚本](../../scripts/test-ios.sh#L34) 的选根参数只传给当前 xcodebuild 调用。[工程](../../platforms/ios/Basis.xcodeproj/project.pbxproj) 后续运行沿用选定的库，[控制器](../../platforms/ios/Counter.m#L1159) 默认走按钮提交，无法接收编辑或画布帧。全量对照六根，counter 和 pairs 共用按钮宿主，editor 和 windowed 要求编辑宿主，article 另需图片加载分支，canvas 要求画布宿主。明确引用签名操作的窗口列表已实证失败，其余同类覆盖限于实际承诺的构建入口。脚本安装和 XCTest 每次都传选根配置，未覆盖再次打开工程的路径。
- 两项均为交付指引或接线的实现缺陷。[结构检查](reference/guides.py) 在 be75d50 报告 10/10，检查测试方法存在和脚本选根集合，却未核对独立命令序列之间所需的生成物和重新构建时的有效配置。K2 对这两组真实成员有漏判。查历史 FR-01、AC-C3-01 等，分别涉及 README 发现和 JNI 故障被前序编译遮蔽，未发现本次两条因果链已修后复发。d0 的 AF-D0-01 所指普通 editor 混用回放在本次安装中已排除。


### 第 3 圈复查

- AF-C1-01，61e7567 等已闭合。[独立复验](evidence/cycle-3/accept-run.txt)先在 be75d50 以两条指引分别复现缺类，再在本次检出从空目录编译这两条路径，都发现 articleTest 四项，分别选中 overlayGeometry 和 ordinaryBack。单独删掉第二条准备步骤，第一条仍通过，第二条报 28 错。四个设备源集各自编译并发现 6、4、6、27 项。普通构建无需生成回放，现行两条测试和统一门禁共用同一份生成入口。
- AF-C1-02，61e7567 等已闭合。旧 windowed 重建错误由实际二进制对照拒绝。当前六个根的设备、模拟器构建与重开工程后的回调逐个一致，article 另有图片分支。默认标识下所有首屏正确。普通 editor 另以 C11 验证编辑与关闭。安装与回放对所选库和头的约定成立。
- AF-C3-01，多副本漂移·跨模块，逃逸 B。工程[应用标识](../../platforms/ios/Basis.xcodeproj/project.pbxproj#L72)是指引要求用户选择的值。[安装脚本](../../scripts/test-ios.sh#L239)启动时独立写死默认值。六根共用这一处，七个安装入口均受影响。历史反例是同一个程序链接了错误回调。本次两个程序的回调都正确，启动的是另一份程序。历史检索未见这一因果链修后复发。Android 使用独立的固定 applicationId，该指引未让用户修改它。测试 bundle 不作为独立应用启动。
- 逃逸证明见[两标识对照](evidence/cycle-3/accept-id.txt)。正常资格检查、完整安装和 CI 均只用默认标识。改变配置后 guides.py 仍为 10/10，rebuild.py 能按实际标识启动正确产品，但原脚本已返回旧业务的 PID。将当时 windowed 真实记录放回同轮报告，reports.py 退出 1，判断为 scheme 不符。现有用例未实际走完这次配置转换。验收辅助脚本中另有[固定终止标识](reference/install.sh#L19)和[固定输出预期](reference/reports.py)，需一起核对。两份历史档案只作旧检查点的证据。

### 第 4 圈复查

- AF-C3-01，4d741c9 消除独立写死的启动标识。旧版 fd3a8dd 按同一操作仍被识别为安装和启动标识不同。当前脚本从即将安装的应用清单读取标识。原应用保留时，列表进程 82247 属于新应用，[首屏为 Row 1 至 Row 16](evidence/cycle-4/accept-switched.png)。卸掉临时应用后从首次安装开始，两种标识各六个根、每根分别经脚本和共享 scheme 启动，逐次核对二进制、PID、首屏、终止及回执，均一致。临时标识均已清理。普通安装入口仍只有一处实际启动。XCTest 目标和 Android 不使用这条标识选择路径。历史记录未发现同因复发。
- 另用 Xcode 展开的产品名作为标识后缀，令同用 _apply 的[计数器](evidence/cycle-4/accept-live-counter.png)与[双数计数器](evidence/cycle-4/accept-live-pairs.png)在不同标识下同时存活。只把第二份回执的 PID 改成第一份仍活跃的 5110，[检查器](reference/launch.py)明确拒绝。原始 PID 5470 通过，按其标识终止后 PID 5110 仍存活。随后终止旧进程并移除两个临时安装。这个变体可区分同一类回调下的两份实际程序。
- AF-C1-01、02 未退化。be75d50 两条过滤路径均因缺少 NavigationJourney 编译失败，旧列表重建选到 _apply 也被拒绝。当前两个独立路径分别从空目录编译，均发现 articleTest 四项且过滤目标正确。按工程源集另核对 androidTest、articleTest、canvasTest、editorTest 各 6、4、6、27 项。双 SDK 重建回调逐根与 C11 宿主一致，article 的图片分支和资源正确。完整过程见[独立摘录](evidence/cycle-4/accept-run.txt)。

## 下一步要达成的结果

M-01 P1 已完成，R-02 至 R-04 退休。接受工作者的核销和终验提案，无下一圈。按[分级交接](evidence/cycle-4/README.md#本机门禁与未跑项)及[逐项命令与预期](evidence/cycle-1/README.md#q-10-追验)移交 Q-10。未跑远端固定提交及 Linux、完整 Android SDK/NDK、Gradle、双 ABI 安装与设备交互、双端授权真机、真实身份服务和性能实测。iOS 设备只做未签名链接。Android 本轮只有 Clang/JNI 及本机 JDK 17、API 35 依赖可执行的检查。工程验收限于本机口径。

## 门禁

三项预期均命中。无当前应红项，保留[本圈全量命令](evidence/cycle-4/README.md#复跑)及旧版反例和故障注入。无方法偏离或编号取舍。

1. 标识切换命中。旧路径先红，修复后首次安装、保留旧应用换标识和切根均成功。24 张脚本及重建首屏、跨标识切换与独立同回调变体见本圈复查。
2. 同类范围命中。三包九个目标组合符合预期，重生成接口无差异。两端各七处普通安装指引对应六个根。十份文档含 166 个链接、38 个代码块，追溯到实际调用和独立操作。17 个外部目标逐项对照，两条首次下载中断，用同 URL 压缩传输复查均成功。图文和导航按单独文件命令在三后端复验。普通归档均唯一初始化、无回放符号。普通 editor 独立 C11 编辑与释放通过，CI 中 editor replay 分开核对。
3. K1、K2、G 命中。三目标直接运行各 9 项且均含 README 两例。保留 version()，两种内置计数六步符合预期，空闲不提交，换色不重算布局。调用者自定义根为 20、20、25、35，构建一次、测量和提交各三次、退役三次。06:00:06–06:16:40 的 `BASIS_IOS=required bash scripts/ci.sh` 退出 0，零警告，三后端各 121 项、六套 C11、57 项 XCTest。两组按钮各恢复 39 条，挂卸 1,000 次。固定编辑、图文 A1–A6、导航 N1–N4、画布 E1–E4、离线认证、各层计数和无下一帧退出均通过。额外矩阵每后端 405 组零裁切。336 项故障注入与 25 项交付负控均拒绝，复原后两个报告通过。检出和三上游无改动。见[实测](evidence/cycle-4/accept-run.txt)。

## 工作者提案

M-01 P1 c4 返修，实耗约 29 分钟，交待审。4d741c9 修复模拟器启动和四份使用说明。b6703b0 增加实际进程、安装程序、首屏及清理检查。a589a12 收录[复跑步骤与证据](evidence/cycle-4/README.md)。建议未闭合交付路径缺陷组数由 1 记为 0，依据如下。

1. AF-C3-01 [切换对照](evidence/cycle-4/identity.txt)在 0d5a8b1 安装了新标识的 windowed 却启动原标识的[计数器](evidence/cycle-4/old.png)，标识断言失败。在 4d741c9 执行同一序列，实际 PID 对应新容器，显示[窗口列表](evidence/cycle-4/fixed.png)。脚本从本次安装包读取生效标识。独立检查在 fd3a8dd 拒绝旧启动路径，在本轮通过。保留原应用，先换标识后换根，再清除临时应用从首次安装重跑。
2. [同类范围与排除](evidence/cycle-4/README.md#同类覆盖)覆盖两端各七处普通指引。六根均在[默认](evidence/cycle-4/install.txt)和[变更后](evidence/cycle-4/alternate-install.txt)两种标识下验证脚本与重建，共逐张核对 24 次首屏。每次先核实该进程的可执行文件和安装程序，截图后确认终止，再开始下一次重建。两份交接报告均可由摘录重算。测试包及 Android 不走用户更改 iOS 应用标识的路径。[两组原反例](evidence/cycle-4/negative.txt)仍被拒，[两条单独测试与四个设备源集](evidence/cycle-4/paths.txt)编译和发现通过，两种 SDK 重建后回调正确。
3. [版本及接口](evidence/cycle-4/base.txt)与[完整门禁](evidence/cycle-4/gates.txt)通过，三后端各 121 项、57 项 XCTest，零警告。[独立替换](evidence/cycle-4/custom.txt)、[25 项交付负控](evidence/cycle-4/qualify.txt)、336 项故障注入与额外矩阵符合预期。未跑平台、真机和服务见[分级移交](evidence/cycle-4/README.md#本机门禁与未跑项)。

建议 c4 独立验收用 22–32 分钟，在干净克隆按[复跑步骤](evidence/cycle-4/README.md#复跑)重取标识切换与同类结果、缺陷组数和 K1、K2、G，核查 R-02 至 R-04。未见新决定反证或换量依据，不提请复评。本步未向主 agent 提问。

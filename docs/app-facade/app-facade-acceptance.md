# 应用入口验收记录

## 未闭合缺陷

第 3 圈 **不接受**。M-01 P1 保持开放。AF-C1-01、02 原因均已排除。按[签名指引](../native-button-app/run.md#ios-真机签名)更换 Bundle ID，再按该段的切换要求安装另一个样例，会启动旧应用。当前有 1 组阻塞，详见[实测与复现](evidence/cycle-3/accept-id.txt)。

### AF-C3-01　切换样例时启动旧标识下的应用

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


### 本轮复查

- AF-C1-01，61e7567 等已闭合。[独立复验](evidence/cycle-3/accept-run.txt)先在 be75d50 以两条指引分别复现缺类，再在本次检出从空目录编译这两条路径，都发现 articleTest 四项，分别选中 overlayGeometry 和 ordinaryBack。单独删掉第二条准备步骤，第一条仍通过，第二条报 28 错。四个设备源集各自编译并发现 6、4、6、27 项。普通构建无需生成回放，现行两条测试和统一门禁共用同一份生成入口。
- AF-C1-02，61e7567 等已闭合。旧 windowed 重建错误由实际二进制对照拒绝。当前六个根的设备、模拟器构建与重开工程后的回调逐个一致，article 另有图片分支。默认标识下所有首屏正确。普通 editor 另以 C11 验证编辑与关闭。安装与回放对所选库和头的约定成立。
- AF-C3-01，多副本漂移·跨模块，逃逸 B。工程[应用标识](../../platforms/ios/Basis.xcodeproj/project.pbxproj#L72)是指引要求用户选择的值。[安装脚本](../../scripts/test-ios.sh#L239)启动时独立写死默认值。六根共用这一处，七个安装入口均受影响。历史反例是同一个程序链接了错误回调。本次两个程序的回调都正确，启动的是另一份程序。历史检索未见这一因果链修后复发。Android 使用独立的固定 applicationId，该指引未让用户修改它。测试 bundle 不作为独立应用启动。
- 逃逸证明见[两标识对照](evidence/cycle-3/accept-id.txt)。正常资格检查、完整安装和 CI 均只用默认标识。改变配置后 guides.py 仍为 10/10，rebuild.py 能按实际标识启动正确产品，但原脚本已返回旧业务的 PID。将本次 windowed 真实记录放回同轮报告，reports.py 退出 1，判断为 scheme 不符。现有用例未实际走完这次配置转换。验收辅助脚本中另有[固定终止标识](reference/install.sh#L19)和[固定输出预期](reference/reports.py)，需一起核对。两份历史档案只作旧检查点的证据。

## 下一步要达成的结果

M-01 P1 返修，预计工作者 25–40 分钟，独立验收 22–32 分钟。两组原缺陷已修复，新问题局限在可重现的一条安装路径，保留现行契约和量，预计 1 → 0。三条预期如下。

1. 以现行签名和切换步骤为准，首次安装、保留旧应用后换根、更换应用标识后再安装，各次成功均须启动本次所选样例。有效安装标识、启动进程、业务首屏和交接记录相符。默认配置及指引允许的另一标识都要有证据。当前反例须能先红后绿。
2. 核对实际工程、所有共用安装入口与所引步骤、对应验证和清理路径。安装与启动的身份取自同一权威，不能由旧应用、硬编码的另一份标识或后续独立的 scheme 启动替代。已闭合的两项和原有同类全体不退化。
3. K1、K2、G 本机适用门禁零警告通过，缺失环境仍按 [Q-10](evidence/cycle-3/README.md#本机门禁与未跑项)逐项移交。无需实际签名即可在模拟器核查此次标识错配。

## 门禁

[标识切换](evidence/cycle-3/accept-id.txt)当前应红，完成应绿。[本轮完整复跑](evidence/cycle-3/README.md#复跑)和[独立实测](evidence/cycle-3/accept-run.txt)不得退化。c3 上轮预期逐项核对如下。

1. 未命中。原两组修复命中。签名指引可达的继续切换路径仍会启动旧应用。
2. 未命中。原反例均遭拒，三包九格、十份指南、166 个链接和 38 个代码块、两端各七处安装命令、六根默认配置与两个过滤目标通过。未覆盖实际应用标识的变化，见 AF-C3-01。
3. 门禁命中。独立克隆重生成接口无差异，三个目标直接执行各 9 项，均含 README 两例。业务替换 20、20、25、35，构建一次，三次提交与测量，三次退役。05:01:26–05:18:01 完整 `BASIS_IOS=required bash scripts/ci.sh` 退出 0，零警告。三后端各 121 项，六套 C11、57 项 XCTest、图文 A1–A6、导航 N1–N4、画布 E1–E4、离线认证、Android C/JNI 与本机 Java 编译通过。336 项故障注入及 21 项交付负控符合预期。三后端额外矩阵各 405 组，零裁切。未跑 Linux、远端固定提交、完整 Android 作业与设备、授权真机和服务。无方法偏离或编号取舍。

## 工作者提案

M-01 P1 c3 返修，实耗约 27 分钟，交待审。61e7567 修复输入和选根，a85422a、4620281 补独立路径检查，52002c7 收录[复跑命令与证据](evidence/cycle-3/README.md)。建议本圈未闭合交付路径缺陷组数由 2 记为 0，以下按两组反例和全部同类复核。

1. AF-C1-01 在 [8d41878 及旧版独立命令](evidence/cycle-3/negative.txt)缺 NavigationJourney，按类和按方法运行前都编译失败。当前两段指引分别先构建普通 article、显式准备设备测试输入，再选择测试。统一门禁和独立路径复用同一生成脚本，普通安装不需要夹具。[两次独立编译及四个源集](evidence/cycle-3/paths.txt)按工程声明派生，每次使用空目录，两个过滤目标实际发现。其它根无文档声明的独立过滤命令，仍逐源集编译核查。没有计作真实设备测试。
2. AF-C1-02 [旧默认 scheme](evidence/cycle-3/negative.txt)编入按钮回调。现在每个 SDK 的库与选根头共同交付，Xcode 和脚本使用同一配置。[全部六根](evidence/cycle-3/install.txt)各自普通安装成功，重开工程后设备与模拟器程序的回调也符合 C11 调用者，图文另有图片分支。逐张核对首屏，[窗口列表](evidence/cycle-3/windowed.png)可见 Row 1 至 Row 16。普通签名操作不使用 replay 库。两端各七处安装命令归并为六个业务根，历史检查点和现行操作的范围见[同类说明](evidence/cycle-3/README.md#两个反例)。
3. [接口及目标](evidence/cycle-3/base.txt)与[完整门禁](evidence/cycle-3/gates.txt)在干净检出通过，三后端各 121 项，XCTest 57 项，零警告。[报告](evidence/cycle-3/reports.txt)、[独立业务替换](evidence/cycle-3/custom.txt)、[21 项交付负控](evidence/cycle-3/qualify.txt)和 336 项故障注入符合预期。旧路径的资格化独立复跑，检查器自身初版不识别脚本的未加引号变量，修正后已重新执行。平台与服务缺项见 [Q-10 移交](evidence/cycle-3/README.md#本机门禁与未跑项)。

建议 c3 验收用 22–32 分钟，从干净克隆按[本轮步骤](evidence/cycle-3/README.md#复跑)独立验证两组反例和全体同类，复取组数、K1、K2、G 与 R-02 至 R-04 结果。未发现新的决定反证或进度缺口，不提请复评或换量。本步未向主 agent 提问。

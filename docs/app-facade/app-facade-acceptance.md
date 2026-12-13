# 应用入口验收记录

## 未闭合缺陷

第 1 圈 **提请复评**。M-01 P1 恢复开放，两个阻塞项均涉及核心目标 2、编号 2 和 3。README 进度 3/3，仍有两组使用指引无法在干净检出按所述方式复现。按「何时复评」转独立评审。[独立复验](evidence/cycle-1/accept-run.txt)和[反例、命令与输出](evidence/cycle-1/accept-paths.txt)均取自 be75d50。

### AF-C1-01　Android 单独运行导航测试缺编译输入

[覆盖层命令](../interactive-navigation/run.md#单独核对-android-覆盖层)和它同页指定的[系统分支命令](../interactive-navigation/evidence/cycle-6/run.md#门禁与分级移交)在普通 article 构建后直接运行设备测试。两条路径都要先编译 [articleTest](../../platforms/android/app/build.gradle) 全部源文件。[NavigationTest.java](../../platforms/android/app/src/articleTest/java/lab/fluxion/basis/NavigationTest.java#L4) 静态导入 NavigationJourney。[构建脚本](../../scripts/build-android.sh#L31) 仅在 test 模式产生该类。本机用两版脚本原样截取生成段，在空目录以 build 模式执行，JDK 17 和 API 35 编译相同主源集和测试源集。be75d50 缺类，退出 1，28 个错误。基线 4d8d9a9 退出 0，发现 4 项。此为源码编译反例，未执行 Gradle 或设备。

### AF-C1-02　iOS 列表按签名步骤重建后接入按钮宿主

[窗口列表真机步骤](../windowed-list/run.md#q-10-追验)引用[打开工程运行 Basis scheme 的指引](../native-button-app/run.md#ios)。同一份 windowed 设备库，脚本生成的应用包含 `_applyEditors`，按指引使用默认 scheme 重建只有 `_apply`。两种未签名设备构建都退出 0。对照模拟器按脚本可见 [Row 1 至 Row 16](evidence/cycle-1/accept-window-script.png)，默认 scheme 启动成功但[页面为空](evidence/cycle-1/accept-window-scheme.png)。基线 4d8d9a9 干净克隆按原脚本重新构建设备版，重现相同回调差异。在本次明确要求核查的指引范围内。没有使用真机或签名身份。

## 根因与范围

- AF-C1-01，配置接线·scripts，逃逸 A。普通应用和回放隔离时遗漏了从普通构建进入独立设备测试的路径。[原生 runner](../../scripts/test-native-hosts.sh#L51) 在运行 article 前自行生成输入，设备作业又走 test，无法发现直接使用文档命令缺失的依赖。按 Gradle 源集核对 androidTest、editorTest、articleTest、canvasTest 及其真实导入。普通 APK 本身不需要这些类。十份指南中仅 article 有普通构建后单独启动 Gradle 设备测试的指引，方法过滤和整类过滤均会先编译同一源集。
- AF-C1-02，跨边界丢字段·跨模块，逃逸 A。[安装脚本](../../scripts/test-ios.sh#L34) 的选根参数只传给当前 xcodebuild 调用。[工程](../../platforms/ios/Basis.xcodeproj/project.pbxproj) 后续运行沿用选定的库，[控制器](../../platforms/ios/Counter.m#L1159) 默认走按钮提交，无法接收编辑或画布帧。全量对照六根，counter 和 pairs 共用按钮宿主，editor 和 windowed 要求编辑宿主，article 另需图片加载分支，canvas 要求画布宿主。明确引用签名操作的窗口列表已实证失败，其余同类覆盖限于实际承诺的构建入口。脚本安装和 XCTest 每次都传选根配置，未覆盖再次打开工程的路径。
- 两项均为交付指引或接线的实现缺陷。[结构检查](reference/guides.py) 在当前树报告 10/10，检查测试方法存在和脚本选根集合，却未核对独立命令序列之间所需的生成物和重新构建时的有效配置。K2 对这两组真实成员有漏判。查历史 FR-01、AC-C3-01 等，分别涉及 README 发现和 JNI 故障被前序编译遮蔽，未发现本次两条因果链已修后复发。d0 的 AF-D0-01 所指普通 editor 混用回放在本次安装中已排除。

## 下一步要达成的结果

c2 独立复评结论为继续。M-01 P1 保持开放。按 [K2](app-facade.md#k2-无凭据运行和交付一致性) 修复两组缺陷及其同类，预计工作者 30–45 分钟，c3 独立验收 22–32 分钟。以相同根因的全部位置均通过为闭合条件，未闭合组数预期从 2 降至 0。下列三项逐项判定。

1. 从无旧产物的检出按每条独立指引提供的前置条件执行，普通应用不依赖回放夹具，独立测试具备完整编译输入。Android 覆盖层与系统返回两条路径均能编译对应源集并发现指定方法。签名指引中再次构建时业务库与实际宿主回调一致，窗口列表首帧有行。
2. K2 按实际交付命令、使用路径中引用的步骤及真实工程源集、选根和回调核对所需产物及有效配置，未知即失败。相同业务根跨步骤的选择和前置条件可追溯到统一依据。现有两项反例在修前均被拒，修后完整人口通过。普通安装、回放、无凭据运行和本机分级均保留。
3. 原 K1、K2、G 全部适用项目零警告通过。缺失平台按[Q-10 追验](evidence/cycle-1/README.md#q-10-追验)保留真实设备、授权服务、Android 作业、Linux 及远端固定提交的核验，两个已知错误须在本项闭合。

## 门禁

[反例](evidence/cycle-1/accept-paths.txt)当前应红，完成时应绿。保留[公开复跑步骤](evidence/cycle-1/README.md#复跑命令)、接口重生成与全量差异检查、三目标真实 README 发现、六根普通安装及独立业务替换、回放与完整 `BASIS_IOS=required bash scripts/ci.sh`。未验证项不得抵扣。

1. 预期一命中。干净检出按 README 跑三后端，均 9/9，版本与业务名称均在实跑清单。公开自定义根在独立包接 C11，20、20、25、35，构建一次，提交三次，测量和回收各三次。计数与双数根的六行分别为 0、0、1、1、1、3 和 10、10、12、12、12、16。核对空闲、换色、拒收、交错、换代和收尾，每根恢复 39 条、FR03 4 条、C11 挂卸 1000 次。
2. 预期二未命中。三包九格及三份接口一致。六个普通根的归档均为单初始化、无夹具，模拟器安装、启动和首屏分别核实。editor 回放多一个导出。十份指引 163 个链接、37 个代码块，外链 17 个目标逐页对照。交付指引两组阻塞如上，结构与报告检查均未拒绝。普通安装与全量 CI 通过不能证明两条独立操作成立。
3. 预期三命中。04:08:59–04:25:50 完整门禁退出 0，无警告，三后端各 121 项。六套 C11，XCTest 31、3、9、9、5 项，图文 A1–A6、导航 N1–N4、画布 E1–E4、认证离线回放、Android C/JNI 及本机 Java 编译通过。门禁故障注入 336 项和交付负控 17 项按预期拒绝。接口无漂移，克隆和上游干净。未跑平台见上。未发现需另处理的方法偏离或编号取舍。

## 工作者提案

M-01 P1 c3 返修，实耗约 27 分钟，交待审。61e7567 修复输入和选根，a85422a、4620281 补独立路径检查，52002c7 收录[复跑命令与证据](evidence/cycle-3/README.md)。建议本圈未闭合交付路径缺陷组数由 2 记为 0，以下按两组反例和全部同类复核。

1. AF-C1-01 在 [8d41878 及旧版独立命令](evidence/cycle-3/negative.txt)缺 NavigationJourney，按类和按方法运行前都编译失败。当前两段指引分别先构建普通 article、显式准备设备测试输入，再选择测试。统一门禁和独立路径复用同一生成脚本，普通安装不需要夹具。[两次独立编译及四个源集](evidence/cycle-3/paths.txt)按工程声明派生，每次使用空目录，两个过滤目标实际发现。其它根无文档声明的独立过滤命令，仍逐源集编译核查。没有计作真实设备测试。
2. AF-C1-02 [旧默认 scheme](evidence/cycle-3/negative.txt)编入按钮回调。现在每个 SDK 的库与选根头共同交付，Xcode 和脚本使用同一配置。[全部六根](evidence/cycle-3/install.txt)各自普通安装成功，重开工程后设备与模拟器程序的回调也符合 C11 调用者，图文另有图片分支。逐张核对首屏，[窗口列表](evidence/cycle-3/windowed.png)可见 Row 1 至 Row 16。普通签名操作不使用 replay 库。两端各七处安装命令归并为六个业务根，历史检查点和现行操作的范围见[同类说明](evidence/cycle-3/README.md#两个反例)。
3. [接口及目标](evidence/cycle-3/base.txt)与[完整门禁](evidence/cycle-3/gates.txt)在干净检出通过，三后端各 121 项，XCTest 57 项，零警告。[报告](evidence/cycle-3/reports.txt)、[独立业务替换](evidence/cycle-3/custom.txt)、[21 项交付负控](evidence/cycle-3/qualify.txt)和 336 项故障注入符合预期。旧路径的资格化独立复跑，检查器自身初版不识别脚本的未加引号变量，修正后已重新执行。平台与服务缺项见 [Q-10 移交](evidence/cycle-3/README.md#本机门禁与未跑项)。

建议 c3 验收用 22–32 分钟，从干净克隆按[本轮步骤](evidence/cycle-3/README.md#复跑)独立验证两组反例和全体同类，复取组数、K1、K2、G 与 R-02 至 R-04 结果。未发现新的决定反证或进度缺口，不提请复评或换量。本步未向主 agent 提问。

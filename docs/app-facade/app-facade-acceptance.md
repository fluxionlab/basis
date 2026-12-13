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

M-01 P1，约 31 分钟。210dc90 先贯通公开业务和普通按钮安装，2c9be07 分开六根普通安装与回放并同步指南，c4aa547 修正干净检出下载路径、Android 指引和链接，9c1c107 收录[复验命令与证据](evidence/cycle-1/README.md)。现有公开接口已能从独立业务包调用，无需调整导出 ABI。复用了宿主轨迹和故障门禁，实际投入低于原估。

1. K1 的进度量由[旧版仅发现版本](evidence/cycle-1/before.txt)的 0/3 到[三个后端直接执行](evidence/cycle-1/direct.txt)的 3/3。每个后端均出现版本和业务两个测试。固定宿主换根、同一业务换宿主见[按钮切片](evidence/cycle-1/button.txt)、[交叉核对](evidence/cycle-1/reports.txt)和[自定义业务调用](evidence/cycle-1/callers.txt)。独立业务的显示值为 20、20、25、35，构建一次，提交和回收各三次，退出已排空。
2. K2 的量外清单含三包九格、三份生成接口、六根普通安装、回放变体、十份指引与别名。逐项结果见[索引](evidence/cycle-1/README.md#本轮实测索引)。针对旧版漏测、普通 editor 走回放、实际用例数漂移，同查全部后端、两端选根与安装脚本及所有现行交付指南。[负控](evidence/cycle-1/qualify.txt)重放旧版并注入错根、缺收据、旧计数等 17 个反例，逐项被拒，恢复后六根和十份指南均无失败或未知。历史交接、流程记录、上游内部及未注册的业务组合按设计排除。可选认证片段只做编译、配置结构和离线分支核验。
3. G 的[首次下载故障](evidence/cycle-1/network.txt)由同镜像复现，改取 AOSP 同一版本并保持摘要校验，另起无缓存克隆验证。[门禁](evidence/cycle-1/gates.txt)在 macOS 上以 iOS 必跑模式通过，三目标各 121 项，模拟器 57 项，零警告。接口重生成无差异。[故障传播](evidence/cycle-1/faults.txt)与反例已自查。本机未覆盖远端固定上游、Linux、Android 完整构建与设备、双端真机和真实服务，逐项命令及预期见 [Q-10 追验](evidence/cycle-1/README.md#q-10-追验)。

建议独立验收 c1 用 20–35 分钟复取进度、核对量外人口与适用门禁，按 K1、K2、G 判定 M-01 及 R-02 至 R-04。无剩余已知量外缺口需要重定进度，无决策反证，不提请复评或换量。本步未向主 agent 提问。

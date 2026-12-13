# M-01 P1 工程验证

产品检查点 7122121。复现入口见[接入步骤](../../run.md)。本机按开发环境分级核对，未操作真实账号、外部服务或域名。

## 本机与入口

- macOS arm64，moonc 1.0.0-rc2+ca74ebe6d、moon 0.1.20261207、Node 26.13.0、Apple Clang 21、Xcode 27.2 (27B52)，iPhone 18 Pro 27.2 模拟器。JDK 17.0.21.1、Android API 35 声明，Google Maven 的 AndroidX Credentials 1.5.0、annotation 1.3.0 按[脚本摘要](../../../../scripts/credential-classpath.sh)校验。
- `bash scripts/ensure-deps.sh`、`moon version --all`、`bash scripts/update-mbti.sh`、`git diff --exit-code -- '*.mbti'`、`bash scripts/test-native-host-gate.sh` 均退出 0，无新增接口。delta 77b41bb、layout c36d709、locus bb7d918 的上游工作树均干净，接口和 L2 接缝 §2–3 沿用 d0 的释放、代际和 UTF-16 约定。认证没有新增 MoonBit 协议或原生导出。
- 从接入文档逐字取出两个调用例。Objective-C 用 `xcrun --sdk` 分别对 iphoneos、iphonesimulator 执行 `clang -Werror -fsyntax-only -fobjc-arc`，目标分别为 arm64-apple-ios16.0 及其 simulator 变体，头路径同 d0。Java 用 `javac -Werror -Xlint:deprecation` 一起编译 ROOT=3、全部生产源与 SignIn.java，类路径为 API 35 和上述两个依赖。均退出 0。三个配置 JSON 及 XML 片段解析通过，应用标识、包含的域与 RP 相符。没有执行网络登录。

## 共同输入与平台观测

[内存参考](../../../../scripts/passkey-journey.py)对 25 个固定路径给出逐步期望，输入同源生成 Objective-C 和 Java 记录。测试服务与选择器仅存在于 XCTest 和 editorTest 源集。平台接缝前后仍用 SDK 类型，测试读取真实请求的 RP 与挑战，并核对验证请求号与实际送达的断言。只有服务确认产生成功。iOS 和 Android 分别使用 NSUUID 和 UUID 区分交换，接收器按独立请求和阶段消费。主队列上直接同步注入动作和回调，断言无待调度帧后观察。同步服务路径在方法返回前完成相应阶段，旧成功路径明确暂扣两次回复。

- 用 `python3 scripts/passkey-journey.py check docs/credential-entry/evidence/cycle-1/ios.txt` 重算[模拟器逐步记录](ios.txt)，退出 0，共 86/0/0。缺域、身份、服务、包名错配与缺测试账号见路径 0–3、15，全部调用数为零。重复、同步、挑战错误、取消、不可用、一般错误、损坏断言、拒绝、服务故障见 4–13。V 路径 14 在两次验证均提交后收到过期确认，计数停在 222101C，再拒绝才变为 222100CE。16–24 是三阶段乘主动取消、立即关闭和交接，迟到回复不改变计数。
- 每条轨迹单独挂载 A、空 B、C，第一批提交恰一次。宿主存续期间，每个认证动作后比较全部 34 个普通编辑器计数，包括输入、订阅、缓存命中与未命中、几何、指令、字节、提交和队列。另读原生宿主提交与测量、控件测量与布局、同步仲裁、框写入与值更新。各自增量为零，控件实例、顺序、框、值、版本和焦点不变。关闭或交接直接检查旧宿主释放，交接后的新宿主独立检查首批。无下一帧关根通过既有原生清理判定，覆盖作用域、布局、平台池、待调度工作和字段注销。未创建画布或路由。
- 每步分别核对服务与系统次数、活跃请求和业务结果。XCTest 还保留旧 delegate 重投，检查退役后 delegate 和 presentationContextProvider 已清除，逐条排空自动释放池后弱引用为空。Android 的 SDK 回调与服务回调弱持有请求，关闭/交接清空宿主请求，设备回放读取实际 CancellationSignal。Android 本机仅运行引用门禁和真实源码编译。
- CE-D0-02 的 iOS 错误区分以实际 SDK 为限。路径 9 注入 NotHandled，Android 对应 NoCredentialException。Apple SDK 没有独立登录无凭据码，不能把本次结果解释为真机上无凭据时必然返回 NotHandled。配置层无法确认可用测试身份时直接返回不可用。

## 反例

1. 仓内隔离副本将 Passkey.m 的 `[accepted isEqual:@YES]` 改为 `accepted != nil`。相同编辑器模拟器构建仅运行 `-only-testing:BasisTests/PasskeyTests/testLogin`，xcodebuild 退出 65。xcresult 中 path 12 step 3 实际 111000S，预期 111000E。还原后同一用例退出 0、1/1。完整 CI 中还注入了旧确认误投、缺步骤和未知枚举。
2. 在 7122121 归档的仓内副本中将 Passkey.start 的弱捕获改为直接取 this，`bash scripts/check-android-owners.sh` 退出 1，命中 Passkey.start captures。加入 BUSY 枚举使 `python3 scripts/passkey-journey.py ios` 退出 1，命中 Unknown Passkey results。移走 PasskeyTest.java 后 `python3 scripts/check-android-results.py editorTest reports` 退出 1，命中 missing editor test PasskeyTest.login。正向三个宿主配置均无所有权违规，真实绑定和 editorTest 26 个方法均编译发现。

## G 全量门禁

2026-12-14 00:58:03–01:14:28，仓库根运行 `bash scripts/ci.sh`，退出 0，16 分 25 秒，无编译警告。见[脱敏摘录](gates.txt)，本机原始输出位于 `_build/credential-entry/p1/ci.log`。三个后端各 119/119，六套 C11 归档分别核对 7 回调和 11（编辑器回放）或 10 个导出。JNI 21 方法、7 回调。编辑器 93 条与交接 7 条均通过，iOS editor、article、counter、pairs、canvas 依次为 30、3、9、9、5 项通过。设备与模拟器二进制均保留 AuthenticationServices、请求构造、展示和取消入口。隔离检出 334 项故障注入按预期被拒绝。两份 AndroidX Credentials 1.5.0 AAR 元数据均要求 compileSdk 至少 35、minSdk 至少 21，工程配置分别为 35、30。

## 未跑项

缺 Android SDK、NDK、Gradle、adb 与设备，没有执行安装、Android 单测、设备回放和 Android 真实选择器。另缺双方关联域、签名测试身份与授权隔离服务，未执行真实 iOS 选择器、双端注册凭据的端到端验证、真机堆趋势、Linux 和远程 CI。按[Q-10 追验](../../run.md#q-10-追验)的环境、命令及预期移交。此处仅陈述本机工程证据。

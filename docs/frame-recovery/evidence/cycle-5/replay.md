# M-03 步 4 复跑与平台移交

检查点 `a467710`，本步开始于 `bf732e4`。工具链、依赖及本机缺项见 [tools.txt](tools.txt)，本仓全部接口再生成后无差异，见 [interfaces.txt](interfaces.txt)。仓库根复跑命令如下。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh
```

[ci.txt](ci.txt) 记录完整命令输出、用时和退出码。两根使用相同业务入口、同一批 `src/app/journey_wbtest.mbt` 字面量。脚本生成 C/Objective-C 和 Java 测试输入。S1 的 path 10 表示空闲重试，11 表示额外一次 Press。S2–5 用原编号。每根 10 + 6 + 7 + 9 + 7 行。Q-01 的 6 行基础旅程及首帧回调另验。S1–5 记录中的 `stats` 按 `platforms/shared/basis.h` 的 17 项顺序。平台使用实际字体，变化框数可因数字宽度不同而异。通过物理边缘、控件顺序与无故障实例、原生绘制像素核验，其他 16 项、段落测量、树退役与宿主释放逐行比对已由 K2 核验的同根归档。标签的布局、绘制和 Android 测量来自回调。系统 Button 仲裁外的额外同步仲裁为 0。

S2 由平台测试子类在真实标签替换段落后、颜色与坐标写入前中断。两次回滚，提交期事件复制、序号与基准分别查验。S3 互换 320×480 和 480×320 视口，Android 取相应物理边缘。新池两次从 1 开始，旧绘制归还不得碰新池。S4 的旧目标、隐藏、删除和被拒候选均不能占用新序号。S5 同一段落由标签与按钮标题展示，另登记两份延迟绘制使用。根关闭后依次归还，释放总数 2→2→3。平台的 freed 指退出最后一份受管持有。UIKit 另核对弱引用清零。Android 检查强引用表清空，未据此推断 ART 的 GC 时间。真实画布与背板按队列留 Q-07。

## 复现与判定器自查

- [red.txt](red.txt) 与 [green.txt](green.txt) 是首个真实切片。旧调度仅在收到新输入时请求显示刷新。用 `CounterTests/testScheduledRecovery` 在分发前替换段落 ID 为 INT32_MAX，真实 apply 拒绝，已显示的文字与确认号不变，但 `scheduled` 为假。旧版仅加可覆写 apply 入口和 XCTest 子类所需可见性。修后同一断言与无输入自动恢复通过。首次链接时 Objective-C 类默认私有，未进入测试，调整为仅公开 CounterController 类后核验。
- [tag-red.txt](tag-red.txt) 是扩到 S4 时的实测反例。无触摸时主动 cancelTracking 仍产生额外 Cancel，首行 inputs 实为 2、应为 1。先卸载旧目标并仅取消实际跟踪，重新核对两端新旧槽、失效代数、隐藏、销毁、重挂和首帧来源。最终 XCTest 的 testTopology 和 testReattach 及对应轨迹见 ci.txt。早期直接调用 viewDidAppear 的夹具已改为使用成对外观转换。一次中间试跑中计数恢复但附加视图未自动绘制，等待显示刷新与绘制的组合断言超时。现在等待实际自动确认后对其图层 displayIfNeeded 并独立比像素，原窗口 Q-01 仍等待实际自动绘制。
- [probes.txt](probes.txt) 由两组模拟器实跑日志生成。按文件中每条 sed 表达式分别变异，执行 `python3 scripts/check-platform-replay.py _build/hosts/counter/roundtrip.txt <变异日志> 1`，第二根换为 pairs 和 2。漏行、提前释放、额外输入、零绘制和重复行均退出 1。还原各通过 39 行。初版脚本括号错误未计为命中。
- N-01 的设备用例保留非法 ID 连续两次拒收，在每次循环解除故障，核对旧展示、候选、恢复与关闭，共 10 次。Android 此机只执行 Clang C/JNI 语法、9 方法与 3 回调的签名及符号检查。真实设备/系统执行见下述移交。

## Q-10 待实测

1. Linux 按 CI 固定三上游提交执行 `bash scripts/ci.sh`，三后端各 28 项、两归档各 14 个坏事件、60 个坏帧、1000 次清理、K1/K2、FR-02 及门禁反例均须通过。远端 CI 未触发。
2. macOS 作业执行 `BASIS_IOS=required bash scripts/ci.sh`，两份 arm64 设备链接，iOS 17+ 模拟器每根 8 个 XCTest、39 行恢复轨迹。本站实跑仅为本机 arm64 交叉链接与 iOS 27.2 模拟器，不含签名真机、系统强制断连或进程死亡。
3. 本机缺 Android SDK、NDK、可用 JDK、Gradle、adb 和设备。专用作业使用 Temurin 17.0.12+7、Gradle 8.9、SDK 35、build-tools 35.0.0、NDK 27.2.12479018、CMake 3.22.1，API 35 x86_64 模拟器执行 `BASIS_ANDROID=required bash scripts/ci.sh`。逐根核对 APK 的两个 ABI、真实加载 libbasis.so、2 项 BoundsTest、5 项 CounterTest、Activity 重建、39 行恢复轨迹、清理与失效回调，另在 arm64-v8a 设备复验。
4. 参照 [按钮运行说明](../../../native-button-app/run.md) 与 [架构指南 §7.2](../../../mobile-architecture-overview.md)，在已授权的两端真机重复挂卸、按压、旋转、重连与迟到绘制，记录系统、刷新率、负载、运行次数、延迟、内存、平台引用和原生基线。未采集真机性能或作阶段验收。

# 运行原生计数按钮

从仓库根执行。使用与 [CI](../../.github/workflows/ci.yml) 相同的 MoonBit 工具链（moonc 1.0.0-rc2+ca74ebe6d，位于 `$HOME/.moon`）、Node 22 或更高版本、Python 3、Clang、Git。将匹配提交的 delta、layout、locus 检出放在同级目录，或用 `DELTA_DIR`、`LAYOUT_DIR`、`LOCUS_DIR` 指向各自的绝对路径。

```bash
bash scripts/ci.sh
```

这条命令在 Linux 和 macOS 上检查三后端、接口、两份 release 归档及严格 C11 往返，并验证故障能传回顶层。macOS 还需要完整 Xcode、可用的 iOS 17+ iPhone 模拟器和设备 SDK，运行两份 UIKit XCTest 及设备目标链接。缺少 Android 环境时仍执行 Clang 的 JNI 签名和符号检查。该检查使用只含类型的头文件，无法验证 NDK 函数表或 Views。具备 Android 环境时，使用下文的必测开关。

## 替换业务根

[业务函数](../../src/app/counter.mbt) 通过 `column()..text(...)..button(...)` 描述只读文字和系统按钮。在 [最终入口](../../src/button_native/entry.mbt) 的 `@app.mount(@app.counter, ...)` 处换成 `@app.pairs` 即可切换。构建脚本接受 `counter` 或 `pairs` 参数，后者在仓内临时副本执行这一行替换。复跑两份样例时保留默认入口，不要同时手改。

| 根 | 开始 | 按一次 | 再按两次 |
| --- | ---: | ---: | ---: |
| counter | 0 | 1 | 3 |
| pairs | 10 | 12 | 16 |

两端启动后点击 **Increment**。自动测试还在两次交互间检查空闲和只换颜色，末两次点击在同一帧处理。共用输入在 [journey_wbtest.mbt](../../src/app/journey_wbtest.mbt)。UI 只传事件，计数和布局来自同一份 MoonBit 应用。手动开发新根时保留签名和单行计数场景，按自己的输入更新测试预期。同一 UI 线程可以交错运行多个宿主。拒帧后下一次显示刷新自动重试。场景暂时断开或 Activity 因配置变化重建时，保留 MoonBit 业务实例，用新代数重新挂接控件并重测。丢失整个进程时没有持久化保证。

## 恢复回放

完整门禁把同源记录编入内存、C11、XCTest 和 Android 设备测试。每个业务根在可用平台运行 S1 两种拒绝重试、S2 局部中断与双实例、S3 旋转换池、S4 换绑隐藏与删除、S5 共享与延迟归还。单个平台每根应报告 `Platform recovery` 通过 39 行，另有首帧来源检查与 4 组拒绝后标题回放。零宽或小于一个物理像素的段落保留原测量与句柄，交给布局的标签最小尺寸为一个物理像素。每行核对确认、输入、工作量与持有，对实际平台字体单独验证几何和绘制。所有帧与事件在所属 UI 线程串行处理。树退役时保留展示和绘制引用，宿主关闭后仍须把已登记的在途绘制逐次归还。

## iOS

示例选用 `counter`。改为 `pairs` 时将第二个脚本的末尾参数同步改为 `2`（代表预期列）。先完成构建和模拟器测试。将下文的设备变量设为脚本在 `XCTest on iOS Simulator` 后打印的 UDID。测试结束可能自动关闭模拟器，安装前用 `bootstatus -b` 启动并等待。

```bash
bash scripts/ensure-deps.sh
bash scripts/build-button-root.sh counter
bash scripts/test-ios.sh "$PWD/_build/hosts/counter/button_native.c" 1
app="$PWD/_build/hosts/DerivedData/Build/Products/Release-iphonesimulator/Basis.app"
device="<测试模拟器的 UDID>"
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app"
xcrun simctl launch "$device" lab.fluxion.basis
```

设备与模拟器分别编译所选根生成的 C、`runtime.c`、`env.c`、`utf.c`、`backtrace.c`、C11 桥和函数表桩。设备目标为 arm64、最低 iOS 16.0。两端产物在下一次构建时替换，完整 CI 最后构建 pairs。脚本产出的设备版未签名。需要安装到授权真机时，在上述步骤后打开 `platforms/ios/Basis.xcodeproj`，选择 Basis 应用目标及自己的签名团队和可用 Bundle ID，选择已配对设备，运行 Basis scheme。签名和真机运行需要用户自己的设备与授权。

## Android

使用 JDK 17（CI 固定 Temurin 17.0.12+7）、Gradle 8.9、Android Gradle Plugin 8.7.3。设置 `ANDROID_HOME` 并将 SDK 命令行工具和 Gradle 加入 PATH。在已经配置好 SDK、平台工具和已接受许可的环境中准备以下版本。Gradle 首次构建需要访问 Google 和 Maven Central。

```bash
sdkmanager 'platforms;android-35' 'build-tools;35.0.0' 'ndk;27.2.12479018' 'cmake;3.22.1'
bash scripts/build-android.sh counter
"$ANDROID_HOME/platform-tools/adb" install -r _build/hosts/counter/android/outputs/apk/debug/app-debug.apk
"$ANDROID_HOME/platform-tools/adb" shell am start -n lab.fluxion.basis/.CounterActivity
```

把构建参数和 APK 路径中的 `counter` 一起换成 `pairs` 可安装另一根。APK 针对 API 35、最低 API 30，含 arm64-v8a 和 x86_64 两份 `libbasis.so`。CMake 使用同一生成 C 和四个运行时单元按 ABI 重编，JNI 声明由 `javac -h` 生成。连接一台兼容设备或启动一台模拟器（CI 使用 API 35、Google APIs、x86_64）后运行必测命令。

```bash
BASIS_ANDROID=required bash scripts/ci.sh
```

每个按钮根应看到三个 BoundsTest 用例和六个 CounterTest 用例通过。[编辑器](../keyed-editor/run.md) 使用相同的物理边缘检查和独立的设备测试。前者检查物理边缘与无效批次，后者从安装的应用加载动态库，驱动 Button，检查采纳的 StaticLayout、实际绘制、身份、计数、拒帧与退出。缺少工具、设备、任一 ABI 或测试报告将导致作业失败。标准输出记录两根 C11 与可用平台轨迹。Android 的 `nativeMeasures` 和 `layouts` 为计数标签的真实回调次数，`measures` 为段落测量次数。按钮按压由系统仲裁，额外同步仲裁次数为零。

## Q-10 追验清单

- Linux 在 CI 固定的三个上游提交上执行 `bash scripts/ci.sh`，预期各后端至少 30 项通过，两根 C11 各拒绝 14 个错误事件、60 个错误帧并完成 1000 次挂卸，隔离故障均被拦截。
- Android 按上述版本、安装命令和必测命令复跑。保留两个 ABI 的符号、Gradle 单测与设备报告以及两组可见结果。在 arm64-v8a 设备上补查同一轨迹，避免只看交叉链接。
- 在已授权的 iOS 和 Android 设备按上述步骤核对点击前后数字与释放。记录设备、系统、刷新率、模式、运行次数与原生基线，按[指南第 7.2 节](../mobile-architecture-overview.md)补真机延迟、帧、内存和退出指标。模拟器、桌面 Clang 及交叉链接结果不能代替真机数据。

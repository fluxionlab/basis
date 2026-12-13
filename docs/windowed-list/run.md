# 运行窗口化编辑列表

[万人列表示例](../../src/app/windowed.mbt)显示 Row 1 到 Row 10000。上下滚动并松手应继续滑行。编辑第 2 行，保持焦点滚到它离屏，再返回检查文字和光标。换到另一行，远离并再次返回，原来的编辑值仍应跟随业务 key。编辑宿主已接入[安全区与键盘避让](../adaptive-content/run.md)。首行应在系统栏下方，弹出键盘后焦点行应可见。

## 选择业务根

[构建脚本](../../scripts/build-button-root.sh)在隔离副本里把 [同一入口](../../src/button_native/entry.mbt)的 `@app.counter` 换为 `@app.windowed`。普通版本只链接一个应用归档，使用既有编辑回调。小表仍可选 `editor`。两种根分别使用 `Column::windowed_editors` 和 `Column::editors`。只有 `editor replay` 版本包含 `basis_editor_fixture` 和受控输入。

接入自己的业务根时，沿用示例的函数签名，用所属运行时创建 `RxList[EditorItem]`，将列表和按 key 返回逻辑宽高的函数交给 [windowed_editors](../../src/app/editor_window.mbt)。自定义入口可直接将 `@app.mount` 的第一个参数换为该函数，原生端选择编辑宿主。默认示例的断言以其原始数据为准。

- key 是唯一正整数。文本、选区和组合范围使用 UTF-16 单元，文本上限为 256 个单元。存续 key 保留输入状态和版本。离屏且未聚焦的行解绑，重入时分配新 tag。删除会结束该 key 的旧状态。
- 提供有限正宽高。两轴各取所给值和一个物理像素对应的逻辑尺寸中较大者，累计后按共同边缘对齐。密度变化时从原值重新计算。用 `RxList::set` 再次供应该行以刷新尺寸，移动保留最近供应的尺寸。
- 稳定帧只挂与视口相交的行、上下预取行及保留的焦点行，按 key 去重。默认每侧预取 1 行，可传 `prefetch`。合计须在 64 个活跃控件内。行框为未滚动父坐标，系统滚动组件负责屏幕平移。发生内容变化时保留首见 key 和行内位置，更新的系统滚动优先。

## 构建与启动

在仓库根按 [CI](../../.github/workflows/ci.yml) 准备 MoonBit 和三个上游检出。[工具链和平台版本](../native-button-app/run.md)与计数按钮相同。下列安装命令仅用于授权测试设备，应用 ID 与已有样例相同。

### iOS

在配备 Xcode 和可用 iOS 17+ iPhone 模拟器的 macOS 上执行。脚本为设备和模拟器构建普通样例，打印模拟器的 UDID。完整回放另见下一节。其它根会替换同一产物，安装前须选回 `windowed`。

```bash
bash scripts/ensure-deps.sh
bash scripts/build-button-root.sh windowed
bash scripts/test-ios.sh "$PWD/_build/hosts/windowed/button_native.c" windowed
device="<脚本打印的模拟器 UDID>"
app="$PWD/_build/hosts/DerivedData/Build/Products/Release-iphonesimulator/Basis.app"
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app"
xcrun simctl launch --terminate-running-process "$device" lab.fluxion.basis
```

### Android

使用 JDK 17、Gradle 8.9、SDK 35、Build Tools 35.0.0、NDK 27.2.12479018 和 CMake 3.22.1。设置 `ANDROID_HOME`，连接设备后执行。

```bash
bash scripts/build-android.sh windowed
adb="$ANDROID_HOME/platform-tools/adb"
"$adb" install -r _build/hosts/windowed/android/outputs/apk/debug/app-debug.apk
"$adb" shell am start -n lab.fluxion.basis/.CounterActivity
```

## 从干净检出验证

如需复用本机上游，在已有检出的仓库根执行以下步骤。独立目录放在当前仓库的 `_build` 下。CI 直接使用作业中的固定检出。不要并发执行共享模拟器的作业。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
mkdir -p _build
checkout=$(mktemp -d "$PWD/_build/windowed-clean.XXXXXX")
git clone --local "$PWD" "$checkout"
cd "$checkout"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code
```

按环境选取对应作业。通过须退出 0、无警告、无缺项，末尾有 `All basis CI gates passed`。本次本机观测和故障注入记录见[核对表](evidence/cycle-13/README.md)。

| 作业 | 命令 | 检查内容 |
| --- | --- | --- |
| Linux 或本机基础门禁 | `bash scripts/ci.sh` | 三后端按发现清单执行，检查接口、C11 五个根、真实归档、JNI 声明与符号、失败传播、上游干净。macOS 还自动运行 iOS |
| macOS | `BASIS_IOS=required bash scripts/ci.sh` | 设备链接、模拟器 XCTest 及普通样例构建。检查实际 UITextField、UIScrollView、焦点、组合、bounds.origin、复用、惯性与回收 |
| Android | `BASIS_ANDROID=required bash scripts/ci.sh` | API 35 x86_64 模拟器，两个 ABI 的动态库，普通样例 APK，JUnit 与设备测试，实际 EditText、ScrollView、输入连接、精确测量、布局请求与遍历。测试作业中的 editor 覆盖小表和窗口 |

[共同轨迹](../../src/app/editor_wbtest.mbt)生成 C 与 Java 输入。按[独立预期](../../scripts/check-editor-coverage.py)核对 32、1,000 和 10,000 行。每档密度共 342 帧及 27 次退出，另核对 15 次边缘判交和 70 组提交时序。小表另建全量布局逐框比对。完整门禁保留按钮和小表轨迹。输出在 `_build/hosts/editor/{roundtrip,ios,android}.txt` 中，按所在平台生成。普通根另见 `_build/hosts/windowed/roundtrip.txt`。

固定 320 × 120、2 倍密度和每侧预取一行时，W1 在两种大规模下均为 5 行、8 个布局节点峰值，均投影 28 行次。W3 组合输入离屏时峰值分别为 6 行和 10 个节点，含保留行、根与空隔。初装索引和影响后缀的结构更新按实际遍历量单列。上述数字只针对规定轨迹。

## Q-10 追验

本次已跑 macOS、iOS 模拟器和 iPhoneOS 未签名构建，另跑可移植 Clang/JNI、桌面 JNI 和 JUnit。缺 Linux、完整 Android 工具链和设备、双端真机。按上述对应命令在指定 CI 环境重跑并保存日志。

1. Linux 复查真实归档、三后端和故障传播。Android 专用作业必须用当次 Gradle 报告、APK、`.so` 符号和设备输出。预期单测 4 项、按钮设备测试每根 6 项、编辑设备测试 13 项。窗口应覆盖 2、3 倍共 684 帧及 54 次退出，另有实际密度的 56 次边界检查。核实普通滑动不写回偏移、控件换代、尺寸变化行实际请求并重新测量布局、无关行无额外测量。缺任何工具、产物或测试均须查明后重跑。
2. 在已授权的 iOS 和 Android 真机上分别安装普通根，Android 另在 arm64-v8a 设备执行专用作业。iOS 按[签名步骤](../native-button-app/run.md#ios)使用对应的应用构建。在测试根按 W3 两分支、W4 拒帧与重连重放，配合真实中文输入法核对候选、光标和焦点。普通样例直接滚动和编辑，批量结构变更由测试根驱动。
3. 按[指南第 7.2 节](../mobile-architecture-overview.md#72-逐阶段提供运行证据)在相同设备、刷新率、构建模式和数据量下对照系统原生页面，记录延迟分布、长帧、指令与字节、排版、峰值内存、反复挂卸后堆与平台引用和无下一帧退出。保留未验证项直到有对应平台的实测。

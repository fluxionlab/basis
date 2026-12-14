# 更换 Bundle ID 后实际启动的样例

## 先红后绿

按[签名和切换步骤](../../../native-button-app/run.md#ios-真机签名)在干净克隆安装 counter。保留这份应用，在[工程](../../../../platforms/ios/Basis.xcodeproj/project.pbxproj)中只更改应用目标的 Bundle ID。用共享 scheme 生成并安装新标识的 counter，再执行 `bash scripts/test-ios.sh --install windowed`。读取这次命令输出的标识与 PID，用 `ps -p "$pid" -o comm=` 取得程序路径。截图后对照两个标识各自的 `xcrun simctl get_app_container "$device" "$id" app` 和 `nm -j` 结果，终止进程，比较安装产品与启动记录的标识。两次都只在授权模拟器使用临时标识。

- 0d5a8b1 的命令退出 0，标识比较退出 1。[PID 46066](identity.txt) 在原标识的容器里运行，带按钮回调 `_apply`，首屏为[计数器 0](old.png)。新容器装的是带 `_applyEditors` 的窗口列表。
- 4d741c9 的命令和比较均退出 0。PID 47369 在新容器里运行，首屏为[Row 1 至 Row 16](fixed.png)。[安装脚本](../../../../scripts/test-ios.sh)从交给模拟器安装的那份应用的 Info.plist 读取 CFBundleIdentifier，再用它启动。
- [相同操作的回归检查](../../reference/identity.sh)另在 fd3a8dd 触发预期的启动标识不符，在 b6703b0 验证[旧标识](alternate-initial.png)、[首次安装新标识](alternate-first.png)和[新标识换根](alternate-switched.png)。再移除这份临时应用，确认未安装后从第一条普通安装命令开始覆盖六根。退出时移除临时应用并核对原标识仍已安装。两次检查的记录都在[切换日志](identity.txt)。

## 同类覆盖

[全部普通入口](paths.txt)来自 README、十份指南及所引用的操作段，结合业务根注册和两端工程检查。两端各七条安装指引，图文和导航共用 article。六个 iOS 根都使用相同的脚本安装路径。应用目标的有效配置决定安装标识。XCTest 和 UI 测试包由测试工具运行，Android 使用独立的固定 applicationId。凭据示例中的占位配置按[对应域名和身份](../../../credential-entry/run.md)填入，不参与离线启动。工程之外的旧验收档案只描述各自的历史运行。未查到此前修复并复发的相同标识错配。

[进程检查](../../reference/launch.py)在脚本启动后独立解析产品清单，对照启动记录、模拟器安装清单和可执行文件内容。等待 3 秒后核对 PID 的实际程序与安装程序为同一文件，截图，按有效标识终止并确认该 PID 退出。此后才在另一份 DerivedData 下按[共享 scheme](../../reference/rebuild.py)重建，在设备及模拟器 SDK 复查回调与资源，在模拟器重新安装启动并做同样检查。每组的脚本与重建各有单独的进程记录和首屏，按下表逐张对照。设备目标只做未签名链接。

| 根与首屏 | [默认脚本](install.txt) | [默认重建](reports.txt) | [更改后脚本](alternate-install.txt) | [更改后重建](alternate-reports.txt) |
| --- | --- | --- | --- | --- |
| counter，0 | [安装](default-counter-script.png) | [重建](default-counter.png) | [安装](alternate-counter-script.png) | [重建](alternate-counter.png) |
| pairs，10 | [安装](default-pairs-script.png) | [重建](default-pairs.png) | [安装](alternate-pairs-script.png) | [重建](alternate-pairs.png) |
| editor，A、空行、C | [安装](default-editor-script.png) | [重建](default-editor.png) | [安装](alternate-editor-script.png) | [重建](alternate-editor.png) |
| article，标题、预览、图片和行列表 | [安装](default-article-script.png) | [重建](default-article.png) | [安装](alternate-article-script.png) | [重建](alternate-article.png) |
| windowed，Row 1 至 Row 16 | [安装](default-windowed-script.png) | [重建](default-windowed.png) | [安装](alternate-windowed-script.png) | [重建](alternate-windowed.png) |
| canvas，双滑块和白板 | [安装](default-canvas-script.png) | [重建](default-canvas.png) | [安装](alternate-canvas-script.png) | [重建](alternate-canvas.png) |

[两条旧路径](negative.txt)仍能拒绝未生成 NavigationJourney 的两条独立命令和误接按钮回调的 windowed 默认重建。修后各独立命令从空目录准备输入，实际编译与发现见[源码及路径](paths.txt)。[普通编辑器](ordinary.txt)另在 C11 检查首挂、编辑与释放。范围及排除依据沿用[上轮两组对照](../cycle-3/README.md#两个反例)。

## 复跑

按[上轮环境要求](../cycle-3/README.md#复跑)准备依赖、Git 历史、Xcode、空闲的授权 iPhone 模拟器、JDK 17 和 API 35 源码检查类库。普通安装不依赖这些 Java 类库。安装会覆盖该模拟器上同标识的样例。下列步骤串行执行。

```bash
set -eo pipefail
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
export BASIS_JAVA_DEPS="$PWD/_build/android-source-check"
mkdir -p _build
fresh=$(mktemp -d "$PWD/_build/app-facade-c4.XXXXXX")
git clone --local "$PWD" "$fresh"
cd "$fresh"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
ref=docs/app-facade/reference
bash "$ref/install.sh" 2>&1 | tee _build/install.log
bash "$ref/ordinary-editor.sh"
bash "$ref/identity.sh" -negative
bash "$ref/identity.sh"
bash "$ref/qualify-paths.sh"
bash scripts/update-mbti.sh
git diff --exit-code
python3 -B "$ref/packages.py"
python3 -B "$ref/guides.py" --inventory --compile > _build/guide-inventory.txt
BASIS_IOS=required bash scripts/ci.sh 2>&1 | tee _build/ci.log
python3 -B "$ref/reports.py" _build/install.log _build/ci.log
python3 -B "$ref/reports.py" _build/identity/install.log _build/ci.log
bash "$ref/callers.sh"
bash "$ref/custom.sh"
bash "$ref/qualify.sh" "$PWD/_build/install.log" "$PWD/_build/ci.log" "$PWD/_build/hosts/editor"
bash docs/adaptive-content/evidence/cycle-12/mixed.sh
git diff --exit-code
git status --short
```

`_build/<根>-script.png` 和 `_build/<根>.png` 依次记录默认脚本和重建首屏。临时标识的对应文件在 `_build/identity/`，同目录的 initial、first、switched 三张图记录跨标识切换。实跑时默认安装和普通编辑器单独在 4d741c9 的干净克隆执行，使用本轮检查器，应用代码与 b6703b0 一致。其它检查使用 b6703b0 的干净克隆和各自临时检出。历史反例只在隔离检出运行。

## 本机门禁与未跑项

- [工具链和包](base.txt)记录三份依赖的版本。重生成接口后无差异，三包九格均通过。三后端按 [README 直接运行](install.txt)各发现并执行 9 项，含两个 README 示例。[结构与路径](paths.txt)覆盖十份说明、166 个链接和 38 个代码块。使用说明的其余逐项依据沿用[原核对](../cycle-1/README.md#使用说明逐项复核)，本轮四份指引对默认标识和用户更改后的行为分别作了说明，外链目标未变。
- [统一门禁](gates.txt)在 05:32:46 至 05:49:29 运行，退出 0，警告 0。三后端各 121 项，六个业务根的原生检查和 57 项 XCTest 通过。两组按钮各验证 14 个错误事件、60 个错误帧、1000 次挂卸和 39 条恢复。沿用同组轨迹核对空闲、换色、提交、布局增量和无下一帧退出。图文 A1–A6、导航 N1–N4、画布 E1–E4、验证码及离线认证见同份记录。[额外矩阵](mixed.txt)三后端各 405 组，零裁切。
- [独立业务替换](custom.txt)从 README 提取按五递增的业务函数，保持原 C11 宿主，依次得到 20、20、25、35。只构建一次，提交、测量与退役各三次，退出清空。[两端配置](callers.txt)只核对编译。[故障注入](faults.txt)拒绝 336 项。[交付负控](qualify.txt)拒绝 25 项，包括更换启动标识、进程号不符、脚本和重建分别缺少终止记录。还原后两种标识的六根报告都通过。
- 本机没有 Android SDK、NDK、Gradle、adb 或 Android 设备。已执行 Android Clang/JNI 与 API 35 源码编译，未跑 Gradle、双 ABI 安装、系统返回和视图交互。iOS 设备目标仅作未签名构建，未在真机运行。按[平台交接](../cycle-3/README.md#本机门禁与未跑项)及 [Q-10 追验](../cycle-1/README.md#q-10-追验)补完整 Android 作业、远端固定依赖、Linux、授权真机、设备性能、辅助功能与可选服务。iOS 真机按签名指引另核查自选标识下的设备首屏和交互。

两份安装摘录与门禁摘录保留了独立检查所用的完整记录。下列命令实测能重新生成本轮两份报告，差异为空。

```bash
set -eo pipefail
e=docs/app-facade/evidence/cycle-4
for prefix in '' 'alternate-'; do
    python3 -B docs/app-facade/reference/reports.py "$e/${prefix}install.txt" "$e/gates.txt" | diff - "$e/${prefix}reports.txt"
done
```

# Q-09 P1 干净检出复跑

[起点](before.txt)记录工具版本、三依赖提交和旧说明。所有命令在本仓或本仓 `_build` 内独立克隆运行。每个克隆均显式提供 `DELTA_DIR`、`LAYOUT_DIR`、`LOCUS_DIR` 为原仓对应依赖的绝对路径。其余临时文件位于克隆内。上游提交与 CI 固定提交不同，本轮只报告本机结果。

## 两种安装方式如何区分

- [按钮切片](button.txt)来自 210dc90。先在干净检出按 README 执行三个目标，再安装两个按钮根。将原生 runner 的根循环仅限这两项，在该克隆跑相同 C11 与 XCTest 命令，随后删除切片脚本。两个根各 9 项 XCTest、39 条恢复和 4 条 FR03。后续完整门禁不限制根。
- [完整安装](install.txt)来自 2c9be07 的新检出。没有复用切片产物。每个普通根均用 `bash scripts/test-ios.sh --install <根名>` 执行，从选根、归档、设备和模拟器链接到安装启动。每次使用启动返回的设备和进程，截图后终止应用，再运行下一根。普通安装不生成回放输入，所有归档初始化各一份、测试导出各零份。XCTest 另在完整门禁运行。最后的 c4aa547 只改 Android 源码下载、说明和链接，没有改变这些 iOS 命令或业务代码。
- [下载反例](network.txt)来自同次检出。`BASIS_JAVA_DEPS` 指向原仓 `_build/android-source-check`，提供本地 JDK 17、API 35 和测试编译类库。首次 CI 在获取 AOSP View 源码时退出 1。直接重试同一镜像仍退出 18，响应 293862 字节。改从 android.googlesource.com 取同版本源，严格解码 Base64 后核对原摘要，保持缓存复查。c4aa547 再次独立克隆，无预存源码、归档或下载缓存。安装和三后端示例均不依赖该可选类库目录。

## 复跑命令

以下在准备好上游的原仓执行。需要完整 Xcode 和 iOS 17+ iPhone 模拟器。结构检查用 macOS 自带的 libcmark-gfm。若缺少可选的 Android 本地编译依赖，跳过 `callers.sh` 并记录未跑的代码片段。统一门禁的 Clang/JNI 检查始终要跑。Android 专用作业另见下表。

```bash
set -eo pipefail
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
if test -s _build/android-source-check/api35.jar; then
  export BASIS_JAVA_DEPS="$PWD/_build/android-source-check"
fi
mkdir -p _build
fresh=$(mktemp -d "$PWD/_build/app-facade.XXXXXX")
git clone --no-local "$PWD" "$fresh"
cd "$fresh"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code
ref=docs/app-facade/reference
python3 -B "$ref/packages.py"
python3 -B "$ref/guides.py" --inventory > _build/guide-inventory.txt
(
  for target in native js wasm-gc; do
    echo "moon test --target $target ./src -v"
    moon test --target "$target" ./src -v || exit 1
  done
  for root in counter pairs editor windowed article canvas; do
    echo "bash scripts/test-ios.sh --install $root"
    bash scripts/test-ios.sh --install "$root"
  done
  echo exit=0
) 2>&1 | tee _build/install.log
bash "$ref/ordinary-editor.sh"
BASIS_IOS=required bash scripts/ci.sh 2>&1 | tee _build/ci.log
python3 -B "$ref/reports.py" _build/install.log _build/ci.log
if test -n "${BASIS_JAVA_DEPS:-}"; then bash "$ref/callers.sh"; fi
bash "$ref/custom.sh"
bash "$ref/qualify.sh" "$PWD/_build/install.log" "$PWD/_build/ci.log" "$PWD/_build/hosts/editor"
git diff --exit-code
```

## 核对范围和依据

1. [包检查](../../reference/packages.py)取 moon.mod 的模块和源目录，递归比对包清单、Git 接口、Moon 的 all_pkgs、真实逐目标检查及编译计划里的 `-pkg`、`-i`、`-pkg-type`。JS 和 wasm-gc 拒绝最终入口须命中 native 限制。入口与应用的声明见[生成接口](../../../../src/app/pkg.generated.mbti)。`app` 另有 `adaptive` 和 `document` 可作业务函数，普通样例选择器未注册它们。生成接口的完整内容以重新生成和零差异为准。
2. [文档检查](../../reference/guides.py)取签入树、根 README 和别名、docs 直属指南与一级子目录 run.md，与实际文件反查。别名合并到主文档。按 GFM 结构遍历正文、行内项、标题、表格和示例，遍历结果及位置用 `--inventory` 复现。对本地链接、标题、命令、版本、脚本选根、README 路由、Gradle 注册及 Android 测试方法做交叉核对。[外链](external.tsv)列出 17 个不同 URL 的实查页面和用途，19 处引用逐项对照。五个 HTML 片段确认有对应 id 或 name。View.java 行号对应已校验 Android 15 r1 的 `setAutofillId`。这不证明外部服务可用。
3. [报告检查](../../reference/reports.py)把本次根、构建模式、归档符号、模拟器启动、XCTest 编译方法与发现结果、README 实际执行和表中旅程数字对应起来。CI 已逐例核对每个测试结果、ABI 声明、调用、原生回调和轨迹。普通 editor 用[独立 C11 调用者](../../reference/ordinary-editor.sh)复查，CI 的 editor 是另一次回放构建。[调用方替换](../../reference/custom.sh)提取 README 业务函数，新建独立业务包，改默认入口及其 import。宿主源码保持不变。C11 调用者自行读实际提交的排版结果。
4. [负控](../../reference/qualify.sh)只在新克隆和日志副本中注入。还原 4d8d9a9 的 README 与根清单复现仅检查版本，指引恢复到旧 XCTest 计数复现文档与发现漂移。同类范围包括全部当前使用指引、三后端发现、归档选择器和两端安装参数。历史交接、流程记录、外部仓内部和未注册为入口的任意业务组合依据任务边界排除。

## 使用说明逐项复核

| 权威入口 | 实际对照与适用范围 |
| --- | --- |
| README 与别名 | 根 `version()` 保持 0.1.0。三目标分别跑包目录的 verbose 测试。标签槽取共享协议 BASIS_LABEL，业务更新保持对象身份，close 和 is_drained 验证无下一帧退出。三种计数规则由公开函数构造，根包只在黑盒测试导入 app。 |
| 画像及架构指南 | 以 src 包图、C11 入口、平台工程、CI 工作流、工具链与有效测试发现为当前实现依据。基线实验只适用于注明的旧提交，L2 算法和生命周期约束保留。代码块中上游检查、原生分派自测和完整 CI 共用本次实跑。指南中的导出构建在最终入口执行，裸 moon info 为禁用说明。 |
| 计数按钮 | 两根与旅程 6 行逐轮核对，事件 11 种、槽 3 种、命令 3 种。布局框、文本与颜色读取、求解、命中和未命中、字节与提交分别看 stats 和 XCTest 回调。合法重试路径 S1–S5 检查确认基准、换池、迟到事件、在途绘制和关根。 |
| 稳定键与窗口编辑 | 选择 editor 或 windowed 普通入口。以平台轨迹、E1–E4 和 W 系列逐项核对业务键、焦点、UTF-16 选区与组合、拒帧、交接、锚点、重用、边缘、投影和清理。iOS 编辑器 93 条、交接 7 条。Android 设备另需 E4。桌面 Android 只核对编译与可执行分支。 |
| 图文、导航 | 同一 article 根。A1–A6 用 editor 回放，普通 article 验证 32 行和 288×96 插图。N1–N4 在 article 回放，内存、C11 各 295 条，平台 280 条。保留按压与取消、焦点和锚点、抽屉及返回恢复、拒帧、重接和最后清理。单独命令见两份指南。 |
| 画布 | 以 E1–E4、平台动作注册、真实控件轨迹和全量像素对照核实拖动、抢占、撤销、共享段落与退出。同步回调、原生排版和绘制回收独立计数。支持范围限于当前场景的操作集，读屏实际播报需要设备。 |
| 可选认证 | 公开代码片段从文档提取后对照两端声明。配置的 JSON 与 XML 作为占位结构解析，未应用到外部环境。命令映射到 editor replay、API 35 类库检查和离线 F、W、Passkey 轨迹，未配置时不得将取得断言视为业务验证通过。 |

## Q-10 追验

| 未跑原因 | 命令和应取得的结果 |
| --- | --- |
| 本机为 macOS，未运行远端作业 | [工作流](../../../../.github/workflows/ci.yml)三个固定提交。Linux 执行 `bash scripts/ci.sh` 核对三后端、C11、JNI 及故障传播。macOS 执行 `BASIS_IOS=required bash scripts/ci.sh`，核对模拟器用例与设备交叉链接。 |
| 缺 Android SDK、NDK、Gradle 和设备 | [版本与安装](../../../native-button-app/run.md#android)。在 API 35 Google APIs x86_64 模拟器执行 `BASIS_ANDROID=required bash scripts/ci.sh`，另在授权 arm64-v8a 设备复查，要求双 ABI 符号和加载、JUnit 4 项、设备 counter/pairs 各 6 项、editor 27 项、article 4 项、canvas 6 项。按各指南构建六个普通 APK 后安装启动，核对可见状态、实际输入与释放。另做[分系统导航和覆盖层](../../../interactive-navigation/run.md#q-10-移交表)。 |
| 无授权双端真机或服务 | 按[阶段验证](../../../mobile-architecture-overview.md#72-逐阶段提供运行证据)和[认证追验](../../../credential-entry/run.md#q-10-追验)分别补系统键盘、真实读屏、手势、触觉、授权域与验证端点，保留输入、长帧、内存及重复释放证据。没有发送短信或使用真实身份。 |

## 本轮实测索引

| 检查 | 结果与原始输出摘录 |
| --- | --- |
| K1 | [三后端直接执行](direct.txt)分别发现两个 README 测试，保留版本和三种业务。[C11 自定义业务及两端片段](callers.txt)核对 20、20、25、35，构建一次，三次提交均回收。[普通编辑器](ordinary-editor.txt)独立验证编辑及关闭。 |
| K2 | [三包九格及生成接口](packages.txt)、[交付文档十份、链接 163 处、代码块 37 个](guides.txt)、[外部链接锚点](verified-anchors.txt)。[构建、运行及测试发现交叉核对](reports.txt)覆盖六个普通根、57 项 XCTest。 |
| 普通安装 | 安装启动后截取[按钮](counter.png)、[另一个按钮](pairs.png)、[编辑器](editor.png)、[窗口](windowed.png)、[图文](article-loaded.png)、[画布](canvas.png)。图文初次启动 1 秒时插图仍在加载，重新安装启动约 5 秒后确认插图可见。截图只作显示核对，事件与清理另见轨迹。 |
| G | [统一门禁](gates.txt)、[故障传播](faults.txt)和[负控](qualify.txt)。17 个反例按各自预期拒绝，恢复后再次核对十份文档与六根报告。该门禁使用本机可用依赖和模拟器，范围外的设备及服务见上表。 |

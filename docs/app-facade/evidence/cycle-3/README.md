# 从独立使用指引复核业务根和测试输入

## 两个反例

[修前实测](negative.txt)先在 8d41878 的干净克隆按 [c1 编译和重建步骤](../cycle-1/accept-paths.txt)复现。原指南检查 10/10，article 普通构建没有产生 NavigationJourney，独立测试编译 28 错。相同 windowed 设备库在脚本中使用 `_applyEditors`，重开工程却使用 `_apply`。再用[两条路径的负控](../../reference/qualify-paths.sh)在 be75d50 重放。它从导航指南跟进旧系统分支的操作段，独立于覆盖层命令编译。两条路径分别在缺失类时失败。窗口列表普通安装成功，重建却在回调比较时失败。

| 缺陷 | 修后实测 | 覆盖与排除 |
| --- | --- | --- |
| AF-C1-01 | [方法和整类两条命令](../../../interactive-navigation/run.md#单独核对-android-覆盖层)各自从空生成目录执行指引所列的 [输入准备](../../../../scripts/prepare-journeys.sh)。[编译发现](paths.txt)各有四项，过滤后分别为 NavigationTest.overlayGeometry 和 SystemBackTest.ordinaryBack。 | [编译检查](../../reference/android_paths.py)解析 Gradle 的业务根编号、源集选择、测试源目录与命名空间，按该配置写出 BuildConfig.ROOT，编译 main、完整测试源集和当次生成的 Java。用现有 AndroidTests.java 在字节码上发现并对照声明。四个设备源集 androidTest、articleTest、canvasTest、editorTest 各自检查 6、4、6、27 项。普通 APK 命令不运行回放生成器。窗口列表使用 editor 的共享回放，独立测试命令只选 article。本机检查到 javac 与方法发现为止。 |
| AF-C1-02 | [六根安装及重建](install.txt)在设备和模拟器 SDK 上分别核对脚本与默认 Basis scheme。可执行文件都只有一份初始化，无编辑夹具。[窗口列表](windowed.png)有 Row 1 至 Row 16，另见 [editor](editor.png)、[article](article.png)、[counter](counter.png)、[pairs](pairs.png)、[canvas](canvas.png)。 | [重建检查](../../reference/rebuild.py)读取共享 scheme 的启动配置和应用目标。每个 SDK 取与 libbasis.a 同目录的选根头。重建使用独立 DerivedData，跨根复用以验证切换。用 C11 调用者的提交字段对照实际二进制回调，图文另查请求所有者和资源尺寸。在模拟器重新安装并启动默认构建，4 秒后截图，逐张对照首屏。设备目标只做无签名链接。 |

同类范围来自 [指南结构](../../reference/guides.py)、README 路由、构建入口、C11 调用者及 Android 工程。两端各七处普通安装指引，图文和导航共用 article 的命令。脚本逐个运行六个不同的普通根。编辑器回放另作独立构建。当前签名段指向原样例的普通安装命令，切换根或跑过门禁后须重建。系统返回的现行命令已在[导航指南](../../../interactive-navigation/run.md#单独核对-android-系统返回)展开，不必从旧版的交接表推断测试数或生成时机。旧版说明只作对应版本的记录，引用到操作段的命令按使用路径检查。历史 FR-01、AC-C3-01 和 WL-C13-01 分别关于 README 发现、JNI 诊断顺序和窗口边缘效果，未发现两条相同因果链的复发。

## 复跑

在有三依赖、完整 Xcode 和 iOS 17 以上 iPhone 模拟器的原仓根开始。Android 独立源码复核另需 [JDK 17、API 35 与测试类库](../../../credential-entry/run.md#先跑离线样例)，包括从 AndroidX Test monitor 1.7.2 AAR 提取的 `monitor-1.7.2.jar`。这些本地类库只用于开发机源码检查，普通安装无需该目录。负控需要完整 Git 历史。以下命令依次执行，模拟器只供当前一步使用。

```bash
set -eo pipefail
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
export BASIS_JAVA_DEPS="$PWD/_build/android-source-check"
mkdir -p _build
fresh=$(mktemp -d "$PWD/_build/app-facade-c3.XXXXXX")
git clone --local "$PWD" "$fresh"
cd "$fresh"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code
ref=docs/app-facade/reference
python3 -B "$ref/packages.py"
bash "$ref/qualify-paths.sh"
python3 -B "$ref/guides.py" --inventory --compile > _build/guide-inventory.txt
bash "$ref/install.sh" 2>&1 | tee _build/install.log
bash "$ref/ordinary-editor.sh"
BASIS_IOS=required bash scripts/ci.sh 2>&1 | tee _build/ci.log
python3 -B "$ref/reports.py" _build/install.log _build/ci.log
bash "$ref/callers.sh"
bash "$ref/custom.sh"
bash "$ref/qualify.sh" "$PWD/_build/install.log" "$PWD/_build/ci.log" "$PWD/_build/hosts/editor"
bash docs/adaptive-content/evidence/cycle-12/mixed.sh
git diff --exit-code
git status --short
```

本轮将上述普通安装与编辑器、负控、完整门禁分别在仓内隔离。普通安装的检出为 61e7567，脚本及调用方代码与完整门禁一致。检查器单独从当前工作树调用。校验脚本 a85422a 初版错误地要求 Android 模式变量带引号，检查实际脚本时退出 1，尚未进入 CI。4620281 修正解析并在新克隆重新核对全部路径。[版本、接口与包](base.txt)列出该克隆、工具链、上游和目标发现。运行前重生成接口，工作树无差异。

## 本机门禁与未跑项

- [统一门禁摘录](gates.txt)记录 04:38:30 至 04:55:21 的完整运行，退出 0，警告 0。[故障注入](faults.txt)按原门禁拒绝 336 项。[交付负控](qualify.txt)拒绝 21 项，包括过期数字、错根、缺失生成、串用其它测试、缺安装和回调错配。还原后 10 份指南与 6 个根的报告检查通过。
- [交叉检查](reports.txt)把三后端各 121 项和 57 项 XCTest 的实际发现与样例对照。六个普通归档分别只有一个初始化、零测试导出。C11 和两组计数按钮分别核对按压、换色不求解、每帧提交上限、39 条恢复、4 条标题与 1000 次挂卸。沿用原轨迹核对各层增量计数及无后续帧退出，图文 A1–A6、导航 N1–N4、画布 E1–E4、验证码及离线认证见门禁摘录。[额外矩阵](mixed.txt)在三后端各 405 组、351 次拒收、裁切 0。
- [独立调用方](custom.txt)从 README 提取按五递增的业务函数，使用真实 C11 宿主。起始 20，空闲 20，按一次 25，同帧再按两次 35。构建一次，提交、测量与退役各三次，退出清空。[两端配置片段](callers.txt)只做编译。结构检查的链接与正文沿用[逐项复核](../cycle-1/README.md#使用说明逐项复核)的依据。外链目标集合与[核查记录](../cycle-1/external.tsv)一致。
- 本机缺 Android SDK、NDK、Gradle、adb 及设备，Android 含 Clang/JNI 和 API 35 编译，未执行 Gradle、设备加载、系统返回或真实视图交互。专用作业须在 API 35 跑 `BASIS_ANDROID=required bash scripts/ci.sh`、双 ABI 和全部设备回放，另按[覆盖层](../../../interactive-navigation/run.md#单独核对-android-覆盖层)与[系统返回](../../../interactive-navigation/run.md#单独核对-android-系统返回)在对应版本实测。按 [Q-10 移交](../cycle-1/README.md#q-10-追验)补远端固定依赖、Linux、双端授权真机、设备性能、辅助功能与可选服务。iOS 另按[真机签名](../../../native-button-app/run.md#ios-真机签名)核对设备首屏和交互，本次只构建未签名设备目标，未使用用户凭据。

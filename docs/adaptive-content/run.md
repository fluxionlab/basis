# 运行图文编辑页

选择 [`@app.article`](../../src/app/rich_title.mbt) 可看到标题「A中文🙂」、预览按钮、本地山湖插图和 32 行系统输入框。参见[普通启动截图](evidence/cycle-11/article.png)。按住预览时出现指示层，移出松手或切到后台应取消。有效释放或辅助功能激活记一次预览动作，并打开[可交互返回的详情](../interactive-navigation/run.md)。编辑「行1·5」后切换主题、调大字号或转屏，检查文字、选区、焦点和插图。首行位于系统栏下方。键盘打开后，只要可用区域足够，焦点输入框就应完整可见。试着在图片加载前聚焦第二行并转到横屏，检查图片出现后输入框底边仍在键盘上方。主动拖走焦点后，图片完成应保留首个可见行和行内偏移。读屏依次访问标题、按钮、可见插图和可见行，指示层不单独获得焦点。

## 构建普通应用

从仓库根执行。准备 [CI 所用的工具链和上游检出](../../.github/workflows/ci.yml)，或按[本机检查步骤](#从干净检出复验)复用已有依赖。安装命令仅用于授权的测试目标，几个样例共用应用标识 `lab.fluxion.basis`。一次只运行一个模拟器作业。

**iOS** 需要 Xcode 和可用的 iOS 17 或更新版本的 iPhone 模拟器。脚本构建设备和模拟器的 Release 版本，在模拟器上运行普通启动 XCTest。复制其输出的模拟器 UDID。其它根会重写同一产物，安装前须选回 article。

```bash
bash scripts/ensure-deps.sh
bash scripts/build-button-root.sh article
bash scripts/test-ios.sh "$PWD/_build/hosts/article/button_native.c" article
device="<脚本打印的模拟器 UDID>"
app="$PWD/_build/hosts/DerivedData/Build/Products/Release-iphonesimulator/Basis.app"
xcrun simctl install "$device" "$app"
xcrun simctl launch --terminate-running-process "$device" lab.fluxion.basis
```

**Android** 设置 `ANDROID_HOME`，准备 JDK 17、Gradle 8.9、API 35、Build Tools 35.0.0、NDK 27.2.12479018 和 CMake 3.22.1。连接 arm64-v8a 或 x86_64 的测试设备或模拟器。

```bash
bash scripts/build-android.sh article
adb="$ANDROID_HOME/platform-tools/adb"
"$adb" install -r _build/hosts/article/android/outputs/apk/debug/app-debug.apk
"$adb" shell am start -n lab.fluxion.basis/.CounterActivity
```

## 替换业务内容

[选根脚本](../../scripts/build-button-root.sh)在隔离副本中将[同一应用入口](../../src/button_native/entry.mbt)的 `@app.counter` 替换为选定函数。普通应用只链接一个 MoonBit 运行时，不含 `basis_editor_fixture`。在 `article` 中替换业务蓝图即可复用以上构建方法。完整回放按原始样本断言，改动样本数据后请分开保留默认根的回归。

- 通过 [`windowed_editors`](../../src/app/windowed.mbt) 提供 `RxList[EditorItem]`、按唯一正整数 key 返回的逻辑宽高和 `fill_width=true`。这里采用 48 高的行、上下各一行预取，系统滚动组件持有偏移。更多约束见[窗口列表](../windowed-list/run.md)。
- 用 `RichTitle::new` 为单行标题提供连续、完整、不拆代理对的 UTF-16 区间，再用 [`document_toolbar`](../../src/app/toolbar.mbt) 绑定标题和预览动作。标题复用已采纳的段落，编辑内容由 UITextField 和 EditText 独立排版。
- 图位属于 key 1。普通样例从两端共用的 [Article.png](../../platforms/shared/assets/Article.png) 读取数据，在该行确认挂接后请求，每个新绑定以其递增 tag 发起一次。已展示的图可离屏保留，未完成的请求在绑定退出后失效。换宿主或重新绑定且仍无图时重新加载。更换图片时注意样例按 1 个像素对应 1 个逻辑单位显示，普通测试校验此文件为 288×96。
- 接入其他图源时用 [UIKit 的 loadPicture:request:](../../platforms/ios/Counter.m) 或 [Android 的 loadPicture](../../platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java) 替换自动发起处，按宿主代数使用单调递增的正请求号。只在 UI 线程、提交回调外启动。后台工作只解码独立数据。回到 UI 线程后核对实例、代数、绑定和请求号。失败保持 80×40 占位。取消会撤销发布权，独立解码可结束，迟到结果无效。

## 从干净检出复验

在已有本机检出根运行。下例将干净克隆与临时产物放在仓内。可选的 `BASIS_JAVA_DEPS` 指向已有本地 JDK 17 和 API 35 编译依赖，目录布局见[桌面复核脚本](evidence/cycle-11/java.sh)。Android 专用作业使用实际 SDK。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
if test -s _build/android-source-check/api35.jar; then
  export BASIS_JAVA_DEPS="$PWD/_build/android-source-check"
fi
mkdir -p _build
checkout=$(mktemp -d "$PWD/_build/article-clean.XXXXXX")
git clone --local "$PWD" "$checkout"
cd "$checkout"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh
```

统一门禁先检查接口、编译和测试发现，再由 [原生 runner](../../scripts/test-native-hosts.sh) 构建五种根。普通 article 与 editor replay 运行同一业务函数。回放通过专用入口选择 A1、A2 的前置根和 A3–A6 的图文根。以下命令可复查各轨迹，先在相应平台跑完门禁以生成对应的记录和编译对象。失败、未知、缺项、重复或跳过均须阻断。

```bash
for target in native js wasm-gc; do
  moon test --target "$target" ./src/app/adaptive_wbtest.mbt -v > "_build/article-$target.txt"
  python3 scripts/check-adaptive.py moon "_build/article-$target.txt"
done
_build/hosts/article/roundtrip
_build/hosts/editor/roundtrip > _build/hosts/editor/roundtrip.txt
python3 scripts/check-adaptive.py c11 _build/hosts/editor/roundtrip.txt
# 在 macOS 门禁后执行
python3 scripts/check-adaptive.py ios _build/hosts/editor/ios.txt
# 在 Android 专用作业后执行
python3 scripts/check-adaptive.py android _build/hosts/editor/android.txt
```

[冻结输入](evidence/d1/inputs.md)使用种子 5。[输入表](../../src/app/adaptive_wbtest.mbt)经[生成脚本](../../scripts/editor-journey.py)供 C11、UIKit 和 Android 使用。[判定器](../../scripts/check-adaptive.py)逐帧检查几何、业务状态、资源和工作量。以下数目含退出记录，详见[本机逐帧输出](evidence/cycle-12/frames.txt)。

|契约|每路观测|复核要点|
|---|---:|---|
|K1 A1|12|安全区和停靠键盘同变，纵屏可用 y 为 47 至 544，横屏宽 750、高 210。拒收重试不重复插字或扣边距。|
|K1 A2|19|弹性标题与 64 宽动作共边，按压层重合。取消、后台、激活、读序、主题与局部换色分别核对。纯色无求解。|
|K2 A3|8|多样式和字体回退、字号放大及恢复。另测同尺寸基线 10、18、10，经过祖先后与基线 14 的兄弟顶边差为 4、−4、4，逐框对照冷解。|
|K2 A4|11|重绘、换色、拒收、换池和延迟结束绘制。分列测量、采纳、实际绘制、平台编辑排版和最后释放。|
|K3 A5|17|截断 PNG、80×64 和 80×88 的实际解码。增长前后 key 2 顶边保持 −10，偏移 98 至 146，确认前不发布候选。|
|K3 A6|75|十个分支覆盖乱序、取消、复用、重挂、错实例、换代、前后台、拒收重试、局部卸载与无下一帧退出。|

`calls` 是本帧下行次数，至多一次，`base` 只在确认后推进。`work` 依组记录输入、订阅、求解、缓存命中与访问、变化框、指令、字节、源补丁及活跃资源。`native` 记录实际测量、排版与同步仲裁，内存与 C11 的第二列为应用框数。核对只读段落的 `pool`、`paint` 和独立编辑排版时见 [A4 计量](evidence/cycle-6/run.md)，图像持有与输入补丁见 [A5](evidence/cycle-7/run.md) 和 [A6](evidence/cycle-9/run.md)。关根检查运行时和布局清理、宿主引用、队列及延后使用者。图文页没有创建画布、场景图或指针路由。

### 图像与焦点交错

除上述固定样本，门禁还检查真实编辑框的上下边缘、焦点、文字、选区、拒收后重试和更新期间的主动滚动。横屏 844×390、左右 47、底部 21、键盘 180、标题栏 48 时，第二行输入框在 288×96 插图加载后应位于 y=162 至 210，滚动偏移为 30。键盘 224 时，首行输入框应位于 y=118 至 166，偏移为 26。两种完成顺序均应满足。

按上文运行完整门禁后，可在同一检出重跑[额外矩阵](evidence/cycle-12/mixed.sh)。在有 JDK 和 API 编译依赖的 macOS 电脑上，可按[本轮步骤](evidence/cycle-12/run.md)复验普通 C11、桌面 JNI、UIKit 受控视口和系统停靠键盘。普通入口与额外测试使用同一份图文根。

## 平台移交

[本次版本](evidence/cycle-12/environment.txt)与[检查记录](evidence/cycle-12/run.md)仅覆盖本机实测。以下测试数量对应 Q-05 检查点，加入交互导航后的数量与命令见 [Q-06 移交表](../interactive-navigation/run.md#q-10-移交表)。Q-10 仍须补以下项目。

- **远程固定版本**按 [CI](../../.github/workflows/ci.yml) 的完整提交和 Node 22 在 Linux 跑 `bash scripts/ci.sh`，在 macOS 跑 `BASIS_IOS=required bash scripts/ci.sh`。三后端各 92 项，C11 五根，普通归档 9 个导出、6 个回调，回放多一个夹具导出。macOS 核对两类目标链接、模拟器 29、1、9、9 项 XCTest 和 A1–A6。
- **Android 专用作业**在上述工具链和 API 35 x86_64 模拟器运行 `BASIS_ANDROID=required bash scripts/ci.sh`。检查两种 ABI 的库、APK、运行时和所有 JNI 声明。实际装载设备对应的库。每个测试构建的 JUnit 4 项，editor 设备 25 项、article 1 项、counter 与 pairs 各 6 项。检查编译方法、XML 与实际控件注册，执行全部 A1–A6 和普通应用图像、焦点及编辑回归。另核对 WindowTest.articleFocus 以实际 EditText 的可见边界检查首行和第二行，拒收图片后保持原框，重试后仍保留同一焦点、文字与选区。缺 SDK、库、设备、测试或报告均须失败。桌面 JNI 与合成 XML 只证明相应的桥接和判定逻辑。
- **双端真机**在授权目标按上文启动普通根，iOS 设备须用已有签名配置从同一入口构建。核对物理转屏、系统键盘、输入法组合、系统字号与深浅色、前后台、VoiceOver 与 TalkBack 顺序及离屏不暴露。重复启动、编辑、滚动、退出后检查持有和堆增长，按[指南第 7.2 节](../mobile-architecture-overview.md)记录设备、负载、构建、帧时延和内存。模拟器读序断言、无签名设备链接及本机 CI 不抵扣这些实测。

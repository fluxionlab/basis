# 运行图文列表的交互导航

[普通 article 根](../../src/app/rich_title.mbt)展示「A中文🙂」、预览按钮、本地插图和 32 行系统输入框。预览会显示当前编辑行的文本快照。没有聚焦行时，显示挂载窗口中第一行的文字。详情上的「文章信息」会打开底部抽屉。

## 试用

1. 在列表上纵向滑动，确认列表仍能惯性滚动。回到顶部，编辑第三行，输入「中🙂文」，选中表情。这里的选区是 UTF-16 码元区间 [1, 3)。
2. 按住「预览」，移出后松开，留在列表。正常激活后，详情应显示「中🙂文」。从左边缘向右滑到一半再退回，详情应回原位。拖到半程时切后台再返回，同样应复位。原生输入焦点和读屏焦点分别核对。
3. 打开「文章信息」。在抽屉正文向下拖动并中途取消，随后下拖超过抽屉高度一半再释放，应只关抽屉。再打开一次，使用「关闭抽屉」和「返回列表」。检查文本、选区、焦点和滚动位置。开启读屏后只应访问当前顶层。关闭时辅助焦点依次回到「文章信息」和「预览」。
4. iOS 的边缘识别器和抽屉下拖识别器在开始时根据主方向决定接管。Android 的顶层控件从按下起跟踪边缘或抽屉内的指针，超出触摸容差后核对方向，系统预测返回开始时取消本地拖动。普通拖动恰好一半释放会取消。系统明确给出的取消或确认按系统结果处理。在支持预测返回的设备上再用系统手势分别试取消和确认，在不支持的系统上用常规返回键。
5. 每次有效关闭在宿主确认后才卸载一层。有触觉能力时请求一次反馈，无能力时零次。取消、拒收、旧回调、断开及关根都不增加反馈。真实震感还受系统和设备设置影响。

## 从干净检出复跑

准备 [CI 固定版本](../../.github/workflows/ci.yml)的 MoonBit、Node、Python、Clang 和三个上游。macOS 需要 Xcode 和可启动的 iOS 17 或更新版本的 iPhone 模拟器。以下命令从当前已准备依赖的仓库根开始，克隆本地检查点。三个依赖保持只读。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
if test -s _build/android-source-check/api35.jar; then
  export BASIS_JAVA_DEPS="$PWD/_build/android-source-check"
fi
mkdir -p _build
checkout=$(mktemp -d "$PWD/_build/navigation-clean.XXXXXX")
git clone --local "$PWD" "$checkout"
cd "$checkout"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh > _build/navigation-ci.log 2>&1
```

检查最后一条命令的退出码与日志。有实际 Android 工具链和设备时，按下表在专用环境中运行。桌面编译的 JDK 17 和 API 35 依赖布局见[编译脚本](evidence/cycle-6/java-check.sh)。所有模拟器作业串行执行。[Q-06 历史复验](evidence/cycle-9/run.md)的计时、附加反例和脚本对应当时的检查点。当前版本的独立测试使用下文的[系统返回](#单独核对-android-系统返回)和[覆盖层](#单独核对-android-覆盖层)命令。

### 单独构建普通应用

工程沿用[可替换的最终入口](../../src/button_native/entry.mbt)。[构建脚本](../../scripts/build-button-root.sh)在仓内隔离副本选择 `@app.article`，每个应用只链接一个运行时。普通应用没有回放专用导出。样例的默认应用标识是 `lab.fluxion.basis`。iOS 按当前应用目标的 Bundle ID 启动。只在已有授权的测试设备上安装。

iOS 依次执行以下命令。脚本自动选择可用的 iPhone 模拟器。构建其他根会覆盖同一位置的应用。

```bash
bash scripts/test-ios.sh --install article
```

Android 需要设置 `ANDROID_HOME` 并连接单台目标设备。Java 类和原生库要用同一版源码构建。导航回调通过 JNI 传入原输入序号。

```bash
bash scripts/build-android.sh article
adb="$ANDROID_HOME/platform-tools/adb"
"$adb" install -r _build/hosts/article/android/outputs/apk/debug/app-debug.apk
"$adb" shell am start -n lab.fluxion.basis/.CounterActivity
```

### 复查固定轨迹

按[冻结样本](evidence/d0/inputs.md)和[共享输入表](../../src/app/navigation_wbtest.mbt)回放。与普通启动分开，固定轨迹控制视口、安全区、外观、字体、图像完成时间和触觉能力。重排、拒收、旧回调和精确半程由测试驱动。各路均检查真实确认、作用域和输入序号。平台回放另核对实际控件、手势接线、编辑选区、可达性、反馈请求及解绑。原生回放使用统一门禁生成的本次记录。

```bash
for target in native js wasm-gc; do
  moon test --target "$target" ./src/app/navigation_wbtest.mbt -v > "_build/nav-$target.txt"
  python3 scripts/check-navigation.py moon "_build/nav-$target.txt"
done
python3 scripts/check-navigation.py c11 _build/hosts/article/roundtrip.txt
# 仅在对应平台已执行完整门禁后运行
python3 scripts/check-navigation.py ios _build/hosts/article/ios.txt
python3 scripts/check-navigation.py android _build/hosts/article/android.txt
```

|组|共同记录数，每路含两档触觉能力|断言重点|
|---|---:|---|
|N1|28|点击取消、打开详情、返回取消、确认与空闲。内存与 C11 另有 15 条多次换代交错|
|N2|36|列表滚动、模态隔离、下拖、系统返回、辅助操作、逐层恢复焦点|
|N3|60|输入、重排、滚动、同批及旧序号、错代和错目标、拒帧与重试|
|N4|156|横竖屏、中断、后台、换代、拒收后换代、两种无后续帧退出、两轮完整挂卸|

`step` 在各冷启动内从零计数。`calls` 是本次尝试的下行批次数，最多一次。`mask` 按实际命令号置位。`page` 为详情号、顶层事务号、进度百分比、详情横移和摘录长度。`drawer` 为抽屉号及下移量。`anchor` 为首个可见 key 与行内偏移。`edit` 是未滚动的 y 加编辑行的身份、版本、选区、组合范围、焦点和 UTF-16 码元。`row` 为首行诊断。`work` 按 [基础统计](../../platforms/shared/basis.h)与[编辑统计](../../platforms/shared/editor.h)的字段顺序输出。累计命令与字节包括拒收尝试。确认基准在新一代重新从零建立，逻辑持有和输入序号延续。`native` 依次记录本代测量、列表框写入、行值安装和返回仲裁，平台另计原生测量、排版，编辑组再列输入仲裁和快照。`detach` 记录旧代清理，`exit` 记录关根，两者都不得隐式推动新帧。

## Q-10 移交表

本机只核验了 macOS arm64、三个 MoonBit 后端、真实 C11 归档、iOS 模拟器、Android 源码编译和桌面 JNI。以下项目须按交付版本留存新证据。分级结果不能替代设备验收。

|待测环境|命令或操作|预期|
|---|---|---|
|Linux、远端 macOS|按[工作流](../../.github/workflows/ci.yml)分别运行 `bash scripts/ci.sh`、`BASIS_IOS=required bash scripts/ci.sh`|每后端依据 Moon 实际发现清单执行。C11 及内存每路 295 条导航记录。macOS 另核对各套 XCTest，含 article 的普通应用、导航及边缘手势和 280 条导航记录。缺项、未知、故障注入未命中均失败|
|Android 完整作业|JDK 17、Gradle 8.9、SDK 35、Build Tools 35.0.0、NDK 27.2.12479018、CMake 3.22.1。连接 API 35 模拟器或设备后运行 `BASIS_ANDROID=required bash scripts/ci.sh`|构建并检查 arm64-v8a、x86_64 库，实际加载目标 ABI。执行宿主单测、editorTest 和 articleTest 全部编译用例。普通入口六组手势，固定回放 280 条，另测下述八组窗口变化。EditText 经 InputConnection 编辑，换代恢复焦点和选区，关闭后注销系统接收者并清空持有|
|Android 系统分支|在 API 30–32、33、34+ 分别按[兼容分支命令](#单独核对-android-系统返回)运行 SystemBackTest。API 34+ 另在真实预测手势启用时从左右系统边缘试取消和确认|校验 Activity 返回、dispatcher 和预测回调。常规返回每次仅退一层。预测取消不退栈，失效接收者不能误关新页|
|已授权 iOS、Android 真机|按上文安装并试用，打开 VoiceOver 或 TalkBack，切换触觉，执行中文候选、旋转、后台及宿主重建。按 [Q-10](../../prompt/basis-mobile.md#q-10-正文)记录系统、设备、刷新率、构建、重复次数、原始计数和耗时|验证真实系统手势与输入时序、读序和焦点、震感、有效关闭次数。重复挂卸并无后续帧关根，核对在途任务、原生堆和平台引用趋势，跟踪长帧、内存与释放峰值|

### 单独核对 Android 覆盖层

已安装上述 Android 工具链且只连接一台 API 35 设备时，可单独运行 [NavigationTest.overlayGeometry](../../platforms/android/app/src/articleTest/java/lab/fluxion/basis/NavigationTest.java)。从仓库根按顺序执行。第二步为整个设备测试源集生成输入，Gradle 编译完成后才过滤测试方法。完整发布验收仍运行上表中的全部测试。

```bash
bash scripts/build-android.sh article
bash scripts/prepare-journeys.sh
export GRADLE_USER_HOME="$PWD/_build/hosts/gradle" TMPDIR="$PWD/_build/hosts/tmp"
gradle -p platforms/android --project-cache-dir "$PWD/_build/hosts/project-cache" \
  --no-daemon --no-build-cache --rerun-tasks -Psample=article \
  '-Pandroid.testInstrumentationRunnerArguments.class=lab.fluxion.basis.NavigationTest#overlayGeometry' \
  :app:connectedDebugAndroidTest
```

在装入普通 Activity 的真实视图中，测试向窗口分派固定的安全区和键盘数据。用密度 2 验证四种变化及其反向过程。详情或抽屉半程时窗口宽从 390 变到 430、右安全区从 0 变到 40，右内距应从 16 变为 56，详情的「文章信息」右边保持在 374。抽屉半程时窗口高从 300 增至 320 或 560，停靠高度同步增至 40 或 280，半程位移由 145 变为 135。取消后抽屉底边在 280，按钮应能收到触摸，抽屉能重新下拉。各组均检查不重排列表、编辑焦点和选区不丢失，关闭抽屉后详情仍是原实例，每次确认卸载及反馈各一次。另在真机使用系统键盘和实际转屏重试，核对系统通知先后顺序及可触区域。

### 单独核对 Android 系统返回

使用上表指定的工具链，设置 `ANDROID_HOME`，每次只连接一台目标设备。从仓库根执行整段，分别在 API 30–32、33 和 34+ 运行。这里按类选择 [SystemBackTest](../../platforms/android/app/src/articleTest/java/lab/fluxion/basis/SystemBackTest.java)，同样需要先生成测试输入。

```bash
bash scripts/build-android.sh article
bash scripts/prepare-journeys.sh
export GRADLE_USER_HOME="$PWD/_build/hosts/gradle" TMPDIR="$PWD/_build/hosts/tmp"
gradle -p platforms/android --project-cache-dir "$PWD/_build/hosts/project-cache" \
  --no-daemon --no-build-cache --rerun-tasks -Psample=article \
  '-Pandroid.testInstrumentationRunnerArguments.class=lab.fluxion.basis.SystemBackTest' \
  :app:connectedDebugAndroidTest
```

`ordinaryBack` 必须实际执行并通过。第一次返回退出详情，重新打开详情和抽屉后，再按两次应依次退出抽屉和详情。预测手势的取消和确认另按移交表实测。

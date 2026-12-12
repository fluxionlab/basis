# M-03 S5 Android 工程复验

## 本机可运行的部分

在仓库根执行以下命令。项目门禁单独执行，避免两个作业同时读写产物或使用同一模拟器。

```bash
export PATH="$HOME/.moon/bin:$PATH"
e=docs/windowed-list/evidence/cycle-12
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh
bash "$e/jni.sh"
python3 "$e/discover.py"
bash "$e/negative.sh"
```

[环境探测](environment.txt)中未找到 Android SDK、NDK、Gradle、设备、系统 JDK。项目门禁会自行建立 C11 与可移植 JNI 编译环境，Clang 使用 C11、Wall、Wextra、Werror 和 Wswitch-enum，真实归档、JNI 对账、XCTest 和三目标结果见 [ci.txt](ci.txt) 及 [接口检查](interfaces.txt)。首次运行过程中追加了密度故障注入，已隔离的旧源码没有新字段和检查器，[脚本读到新用例后返回 1](interrupted.txt)。用同一版源码和脚本重建副本，三项故障注入均命中，再按最终代码整套串行重跑。

后面三条额外检查使用本机已有的 `_build/android-source-check/` 下的 macOS JDK 17、API 35 平台声明、AndroidX 和 JUnit 依赖。干净克隆可将原工作树此目录作为只读输入链接到克隆的 `_build/` 内。编译和临时输出在克隆自己的 `_build/android-window` 及 `_build/hosts`。这些额外检查不依赖旧的应用编译结果或设备日志。

- [jni.txt](jni.txt) 使用当前源码 javac -Werror 与 javac -h，编译生产代码和全部测试，运行 4 项 BoundsTest。对照 [class 文件中的 JUnit 注解与源码](discovery.txt)，共 4 项单测、6 项基础设备测试、13 项编辑设备测试。仅单测在桌面运行。
- [WindowJNI.java](WindowJNI.java) 用新建的 MoonBit AOT 归档、共享 C 和实际 bridge.c，在桌面 JVM 开启 -Xcheck:jni。32、1000、10000 行分别跑 2、3 倍 W1。检查安装及普通滚动的差别、非法输入、旧代和清理。W4 头插拒帧后，成功回调中只编辑应允许 170，编辑再滚动至 61 应压过 170。并复跑原小表在途编辑与重连 32 次。[四个桥接负例](negative.txt)分别破坏安装、半点滚动、提交期仅编辑和更新滚动。均在目标断言退出。
- `python3 "$e/qualify.py"` 仅检查判定器格式和故障注入可达性。输入使用本次 2、3 倍 UIKit 的公共字段及显式构造的 Android 计数测试值。只在临时目录检验脚本，[九条负例命中](parser.txt)。不向 Android 作业写入任何记录，也不证明设备行为。

## 密度变更的同类排查

项目画像关于实际测量和共同边缘的约束、K1 及 c6 的两档切换要求适用于所有窗口内、预取和焦点行。对照 WL-C2-01 的半开判交、WL-C4-02 的逻辑末边以及 WL-C5-01 的正物理尺寸，三者都可能在逻辑框不变时通过。Android 控件使用已经取整的像素，密度本身也是失效条件。

32 行在逻辑 61 处从 2 倍切到 3 倍，拒绝一次后重试，旧 [JNI 输出](density-red.txt) 的根框、首行框、校正标记均缺失，旧宽度 640 和偏移 122 无法变为 960 和 183。原 [内存反例](moon-red.txt) 还发现常规小表缺 4 条框。首次挂载和重连已有空基准，普通滚动不得强制反复发送校正。只在密度与已确认帧不同的情况下重新发布整个活跃集的框，窗口还发当前偏移。仍按确认推进，拒帧后重试，禁止额外发文本、换代或重挂。

用可丢弃的仓内干净克隆复现红例。保留本步新增 JNI 桥、测试和构建脚本，仅把 `src/app/app.mbt`、`src/app/editor.mbt` 内容替换为 `git show dc487a1:<对应路径>` 的输出。执行 `moon test --target native ./src/app/editor_window_wbtest.mbt --filter 'editor density*'` 应退出 2。执行 `bash "$e/jni.sh"` 应在最后的 WindowJNI 密度断言退出 1。`transport.sh` 可用同一版已构建的桌面 JNI 库单独复跑该 Java 探针。恢复当前代码后重新编译，两个命令均应退出 0。

同一测试包含普通小表和三种窗口规模、两个方向、首轮拒绝、成功重试和空闲。修后见 [三目标](moon-green.txt) 和 [桌面 JNI](jni.txt)。验证已确认密度的全部编译器引用和写入点，门禁另注入别名提前更新、漏发框及漏发偏移。Android 设备侧还检查最小尺寸行在 2、3、2 倍时的身份、像素边界及锚点。

## Android 强制验收与 Q-10 追验

本机没有执行 Android APK、NDK .so 构建、Android 设备测试、Linux 作业或双端真机。需要与 .github/workflows/ci.yml 一致的 Ubuntu 24.04、JDK 17.0.12+7、Gradle 8.9、SDK 35、Build Tools 35.0.0、NDK 27.2.12479018、CMake 3.22.1 和 API 35 x86_64 Google APIs 模拟器。执行 `BASIS_ANDROID=required bash scripts/ci.sh`。另在 Linux 的普通 CI 环境执行 `bash scripts/ci.sh`。真机性能和系统体验按指南 7.2 追验。

- 沿用必跑的 CI 作业、CMake 和 Gradle，生成 x86_64、arm64-v8a 两个 .so 并核对真实符号、归档入口和设备执行报告。设备应真实加载并操作 Views。运行时从应用 DEX 发现 EditText 和 ScrollView 子类并与实际挂载匹配。逐项对账测试声明与运行报告，控件、输入表、未知记录、缺工具、缺测试、漏日志和失败均须拒绝。
- WindowTest 用生成的 EditorJourney 和实际提交、回调路径，两个密度与三档规模共 684 帧、54 次轨迹退出，另有 70 组提交时序、15 组像素边界、实际密度下 56 次判交、视口变化、密度切换、提交和遍历之间的新滚动、退出前未处理的输入、真实 MotionEvent 拖动后系统惯性和 Choreographer 提交。动作后核对实际子树、标签、句柄、数值、选区、标记、焦点、输入连接失效、布局及资源。32 行另由真实全量 layout 比对。
- 检查 `_build/hosts/editor/android.txt`。每条 android 字段依次为 EditText 实际布局、测量、快照、同步输入决策、原生滚动上行、显式校正、子控件 requestLayout、列的 onMeasure 与 onLayout 累计次数。每个尺寸改变的存续行要求请求、精确测量、排版实际增加。无关同尺寸、同版本、同内容的行不得额外测量。普通滚动不写回偏移，松手后至少两次系统滚动和两次窗口批次。原子校验和负例使用设备本次真实输出，入口为 scripts/test-native-hosts.sh、scripts/check-editor-coverage.py --android、scripts/test-host-failures.sh。不得用上述本机辅助检查替换。

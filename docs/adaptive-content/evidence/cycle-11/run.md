# M-03 S7 普通入口、覆盖与平台移交

起点 7911675，产品检查点 912f40b。[本机环境](environment.txt)含版本、依赖与原始入口失败。`bash scripts/build-button-root.sh article` 在起点退出 1，普通入口只接受四个历史根。保留原选根方式，在同一个 `src/button_native` 入口选择 `@app.article`。没有新增协议成员、公开 MoonBit 接口或另一份运行时。[接口生成](mbti.txt)无差异。

## 真实切片

- [首次设备链接及模拟器 XCTest](first-ios.txt)运行 ArticleTests/testArticle。测试直接从当前场景取宿主，等待原生标题绘制及图像交付。核对实际解码对象、288×96 尺寸、状态栏下方的标题及标题→预览→插图→编辑框读序。使用原生按下与松开、输入「好」、改变外观，验证框身份、焦点、内容、动作数和退出。实际安装并[独立启动](launch.txt)同一应用，见[模拟器截图](article.png)。首次包装命令在 Xcode 完成后误写 zsh 只读变量 status，包装层退出 1。上列结果直接取自 xcodebuild 与 xcresulttool，随后统一门禁改以 rc 保存退出码。
- [普通 C11](../../../../platforms/shared/article_roundtrip.c)链接真实归档，走正常打开、环境回调、标题测量、图片请求、编辑快照与激活、解码尺寸、拒绝重复完成、空闲和直接关根。确认三次提交，分别显示原始行、占位和已加载图像，编辑与完成同帧。C11 在这里提供尺寸事件。后台解码与真实显示由平台测试核对。另用 [ASan 和 UBSan](sanitized.txt) 检查 C11 调用端，MoonBit 归档内部未插桩。
- [Android 普通入口](../../../../platforms/android/app/src/articleTest/java/lab/fluxion/basis/ArticleTest.java)由 ActivityScenario 打开实际 Activity，等待 Bitmap、布局和标题绘制。检查系统栏、插图、辅助顺序、原生输入连接、动作和退出。每个普通宿主在首行确认后读内置 PNG，将已确认的单调标签用作这一次请求号。离屏取消后新绑定可重发，已显示的图片由原有持有协议保留。两个平台共享文件，普通根和回放根走相同的接收与发布逻辑。普通根不导出回放夹具，Android 的两个 JNI 夹具方法在该构建始终返回 false。
- [桌面补验](java.txt)对四套 JUnit 源和应用按根编译，通过 4 项平台无关单测。以 javac 生成的头链接普通归档和实际 JNI，32 轮中每轮测量、图片和激活、中文编辑、过期投递、释放成功，会话归零。桌面未运行 Activity、Views、Looper 或 BitmapFactory。Android 设备、双端真机和远程作业按[运行与移交手册](../../run.md)追验。本机只读上游版本与 CI 目标提交不同，未声称二者等价。

## 对账和反例

1. 用 [MoonBit 类型和 Clang AST](../../../../scripts/protocol_types.py) 分别发现 15 个编辑事件、6 个命令，沿用原有按钮协议、编辑、窗口与五类 ListPatch 检查。E1、W1、A2、A3、A5 的接收和错误掩码取并集，另以 A5 实际图像帧证明 Illustration 的正例。A1–A6 按[冻结样本](../d1/inputs.md)比较每帧共同观测、原生工作量、拒收确认及退出。编辑控件来自应用镜像或 DEX 对照实际实例，标准图片视图与指示层由原生实例、子视图顺序、可见性和读序验。图文路径没有场景和路由。
2. 每个生成对象的导出和回调与声明、归档唯一符号和宿主调用对账。普通 9 个导出含运行时初始化，6 个回调。回放多 1 个夹具导出。额外从普通对象的 nm 记录直接取 14 个 Basis 函数，[逐一误改 C 返回类型](abi.txt)，全部冲突且恢复通过。另由 javac 头及 javap 发现 JNI 的 19 个方法和 4 个回调。[四种环境](order.txt)下分别改变每个签名和一个导出名，96 项均拒绝，覆盖本机有无 Java 依赖与专用作业的前置检查。
3. 三后端对账编译器发现清单与已执行项，UIKit 对账编译方法和实际报告。Android 专用门禁在每个测试构建中对账 Java 源集、JDK 17 读取的编译方法以及 Gradle XML。四套编译清单分别为 1、4、24、6 项。[合成报告检查](reports.txt)仅验证检测能力，各套均拒绝删除、重名、未知、跳过、失败及错配的编译产物。[分派反例](dispatch.txt)另从真实 C11、XCTest 和合成的 Android 检查输出各删、重复或改错一条，12 项均拒绝，恢复后通过。没有用合成数据补设备观察。
4. 历史 AC-C7-01 [非法源回填](c7-probe.txt)无吞图，AC-C9-01 [每端 176 组拒删](c9-probe.txt)误显、残留等待和占位均为 0，16 组同标签回返有效。[每端另测 72 组](c10-mix.txt)滚出后拒删、重挂或关根，移除标签校验会令原用例失败，恢复通过。[A6 逐条变异](qualify.txt)五路各 2,695 个反例全拒。
5. [完整门禁摘录](gates.txt)包含正例、检查范围、用例数和各个预期失败。行首 Rejected 是独立故障注入的诊断。[逐帧记录](frames.txt)中同组顺序为 native、js、wasm-gc、C11、UIKit。[审计](audit.txt)核对 5 路、关根和历史负例。[手册中的分路复跑](replays.txt)另验证命令可用。

## 复跑

从仓根按[手册](../../run.md)准备干净环境。以下替代手册最后一次完整门禁命令，使用与本机相同的 Java 环境和已启动的 iOS 模拟器。附加脚本在仓内 _build 建临时目录。audit.py 取当前提交的本机计数作为回归基准，输出到本圈目录，复验时可在干净克隆操作。

```bash
export PATH="$HOME/.moon/bin:$PATH"
export BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export TMPDIR="$PWD/_build/tmp"
mkdir -p "$TMPDIR"
D=docs/adaptive-content/evidence/cycle-11
( date; bash scripts/ci.sh; rc=$?; date; echo "ci exit $rc"; exit "$rc" ) > _build/s7-gates.log 2>&1
python3 "$D/audit.py" _build/s7-gates.log
python3 docs/adaptive-content/evidence/cycle-9/qualify.py _build/s7-gates.log
bash docs/adaptive-content/evidence/cycle-7/accept7-probe.sh
bash docs/adaptive-content/evidence/cycle-9/accept9-probe.sh
bash docs/adaptive-content/evidence/cycle-10/accept10-mix.sh
bash "$D/java.sh"
export PATH="$BASIS_JAVA_DEPS/jdk/Contents/Home/bin:$PATH"
python3 "$D/reports.py"
python3 "$D/dispatch.py" _build/s7-gates.log
python3 "$D/abi.py"
sed 's/len(exports) == 17/len(exports) == 19/g;s/17\/17/19\/19/' docs/adaptive-content/evidence/cycle-4/check-order.py > _build/c11-order.py
python3 _build/c11-order.py
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared \
  -fsanitize=address,undefined -fno-sanitize-recover=all platforms/shared/{basis,editor,article_roundtrip}.c \
  _build/hosts/article/button_native.a -o _build/s7-sanitized
_build/s7-sanitized
```

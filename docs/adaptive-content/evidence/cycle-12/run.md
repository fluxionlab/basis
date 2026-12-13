# M-03 S7 焦点与图片交错复验

起点 7c5543b，产品检查点 87778f5。[工具与只读上游](environment.txt)和[接口生成](interfaces.txt)已复查。公开接口没有差异。普通应用选择和平台移交见[手册](../../run.md)。

## AC-C11-01 同输入对照

原验收者的四个探针均在产品修改前后执行。几何判定取宿主显示的编辑框和可用列。把框转换到外部坐标后，上沿不得越过列顶，下沿不得超过列底。所有输入框自身均可容纳。

|入口|修前|修后|
|---|---|---|
|[三后端矩阵](../cycle-11/accept11-matrix.sh)|[各 504 组中 168 组裁切、40 组全遮挡](before-matrix.txt)|[三端均零裁切](after-matrix.txt)。含首行与后两行、失败占位、64/88/96 高图片、键盘 0/180/198/199/224/250、字号 1/2 倍、两种完成顺序及拒帧。|
|[普通 C11](../cycle-11/accept11-focus.c)|[7/10 越界](before-focus.txt)|[0/10 越界](after-focus.txt)。两种顺序下第二行偏移均为 30，首行随键盘和字号分别为 0、14、26 或 52。|
|[桌面 JNI](../cycle-11/accept11-jni.sh)|[晚到时第二行超出 30 点](before-jni.txt)|[两序均在 162 至 210 内](after-jni.txt)。|
|[普通 UIKit](../cycle-11/accept11-ios.sh)|[晚到时受控第二行和系统停靠键盘首行均失败](before-ios.txt)|[两序均通过](after-ios.txt)。系统导线与列底同为 166。图片晚到时，首行从占位下方移至 y=118 至 166，实际偏移 26。|

[正式回归在原产品上失败](focus.txt)，首轮试修另遇[拒绝新焦点偏移后又收到插图](intervening.txt)。只看已发布框会遗漏待提交的校正，故正式回归在重试前再送完成。把读取退回已发布框与已报告偏移时，这条断言仍能独立击中。

## 机制与同类范围

- [编译器引用](refs.txt)覆盖原生视口进入 App、事件消费、源初挂与刷新、分支和仅宿主投影。两条索引入口最终都用 [slide](../../../../src/app/editor_window.mbt#L577) 处理可见范围。原先几何改变只触发锚点，视口改变又把插图计入焦点框。现由索引按有效密度计算一次图片高度。布局、编辑框和图片使用该高度，焦点从含图行顶加同一高度到行底，按绝对边缘对齐。先保留原锚点，确有裁切才移动到最近可见位置，再由原选择器夹紧。
- [消费输入](../../../../src/app/editor.mbt#L400)在换索引前查看上一轮的编辑框、列和对应偏移，按最新快照辨认新焦点，也保留已有完整可见的焦点。拒收后的布局和偏移仍配对，宿主确认前不发布。原生滚动优先，同一帧与更晚的拖动均覆盖旧校正。先前拖离可见区的焦点仅保留，图片完成不强拉回来。无焦点或锚点已能容纳焦点时仍按原锚点定位。
- [编译器检查](../../../../scripts/check-editor-writer.py)要求图片高度只在索引处求得，分别流向图、框和焦点边界，枚举有效偏移的全部引用。拒绝新增别名写入、重新计算图片高度、退回整行裁切、跳过完成校正、覆盖用户拖动和遗漏拒帧偏移。两种原生宿主仍只在主线程应用同一批次。[C 序号](../../../../platforms/shared/basis.h#L54)、[UIKit](../../../../platforms/ios/Editor.m#L328)、[JNI](../../../../platforms/android/bridge.c#L330)与 [Android 后续布局](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/EditorViewport.java#L67)继续拒绝较早的滚动校正。普通按钮与非窗口编辑页没有此图位和索引。历史拒源、标签迁移、密度及滚动夹紧另有各自的状态边界，本次不改请求准入、释放或 ABI。
- [三条常设内存回归](../../../../src/app/adaptive_wbtest.mbt#L1533)在各后端按真实框和偏移断言，逐步核对同一对象、焦点、中文和跨代理对的选区，覆盖键盘先于聚焦、先于占位、先于完成、晚于完成及拒收重试。另核对先拖离、同帧拖动、提交中更晚的滚动、超尾夹紧、可见第三行与第二行锚点并存、空闲和释放。普通 C11 把横屏、键盘和图片完成放在同一提交，检查首行真实框。新增 [UIKit](ios.txt) 与 Android 同步回放以 80×88 的解码结果、首行和第二行真实原生控件复查拒收后重试，Android 仅编译。
- [额外矩阵](mixed.txt)每端 405 组，含 351 次拒绝，密度 2、2.625、3，字号 1、1.675、2 倍，五个到达顺序，正常、非法源后修复、帧拒收后重试，替换成坏图再转回竖屏，均无裁切。第三行使用键盘 188，前两行 243。初稿第三行也用 243 时，先缩窗口再聚焦会在大字号下回收第三行，旧标签快照被正常拒绝。改为能保留目标控件的窗口，原四组探针未改。
- 历史 [c7 拒源](c7-probe.txt)、[c9 每端 176 组](c9-probe.txt)、[c10 每端 72 组](c10-mix.txt)均按原探针复验。恢复错误标签准入会失败。五路每路 2,695 个 [A6 记录变异](qualify.txt)均被拒。

## 门禁、平台与复跑

[完整门禁](gates.txt)和[五路记录](frames.txt)经[审计](audit.txt)核对原有 179 项故障及新增 8 项、15 个事件和 6 个命令正反例、A1–A6 每路 142 条观测、逐帧至多一次提交和退出。[手册分路复跑](replays.txt)另查普通归档和冻结记录。[C 接口](abi.txt)、[JNI 签名](order.txt)、[分派检查](dispatch.txt)分别拒绝 14、96、12 个独立错误。[ASan 和 UBSan](sanitized.txt)覆盖 C 调用端，归档内部未插桩。

[桌面 Java](after-java.txt)运行 4 项 JUnit 和 32 轮 JNI 普通根。与[先前编译](before-java.txt)相比，editorTest 增加 articleFocus 后为 25 项。[四套合成报告](reports.txt)拒绝 24 项错误。另将方法在源码、编译输出和合成 XML 同步改名，[仍然拒绝](android.txt)，恢复通过。未执行 Android 设备测试、双端真机或远程固定版本作业，按 Q-10 分级移交。没有用桌面测试推断设备表现。

从[干净检出](../../run.md)执行。下例替换手册最后一次完整门禁并附加探针。在有本机 Java 依赖和已启动模拟器的 macOS 上串行执行，日志写到当前克隆。本轮修改前先对 7c5543b 生成普通归档，以 replay.sh before 保留四项原始失败。下列 preflight.sh 还会把工作副本中的两个源文件换成 7c5543b 原文，先验常设用例能否复现，再在同一副本恢复。初次提取故障用例的副本漏了平台头文件，别名注入也曾碰到局部变量定位检查。补齐依赖并将注入移到独立语句后，验明命中的是偏移引用检查，早先的非目标错误不计为通过。

```bash
export PATH="$HOME/.moon/bin:$PATH"
export BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export TMPDIR="$PWD/_build/tmp"
mkdir -p "$TMPDIR"
D=docs/adaptive-content/evidence/cycle-12
P=docs/adaptive-content/evidence/cycle-11
( date; bash scripts/ci.sh; rc=$?; date; echo "ci exit $rc"; exit "$rc" ) > _build/s7-repair.log 2>&1
python3 "$D/audit.py" _build/s7-repair.log
python3 "$D/refs.py"
bash "$D/preflight.sh"
bash "$D/mixed.sh"
bash "$D/replay.sh"
bash "$D/ios.sh"
bash "$D/android.sh"
bash docs/adaptive-content/evidence/cycle-7/accept7-probe.sh
bash docs/adaptive-content/evidence/cycle-9/accept9-probe.sh
bash docs/adaptive-content/evidence/cycle-10/accept10-mix.sh
python3 docs/adaptive-content/evidence/cycle-9/qualify.py _build/s7-repair.log
export PATH="$BASIS_JAVA_DEPS/jdk/Contents/Home/bin:$PATH"
python3 "$P/reports.py"
python3 "$P/dispatch.py" _build/s7-repair.log
python3 "$P/abi.py"
sed 's/len(exports) == 17/len(exports) == 19/g;s/17\/17/19\/19/' docs/adaptive-content/evidence/cycle-4/check-order.py > _build/c12-order.py
python3 _build/c12-order.py
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared \
  -fsanitize=address,undefined -fno-sanitize-recover=all platforms/shared/{basis,editor,article_roundtrip}.c \
  _build/hosts/article/button_native.a -o _build/c12-sanitized
_build/c12-sanitized
```

# M-02 S1 覆盖期间的终结和停靠键盘

## 复跑

使用[上圈的普通 article 和环境准备](../cycle-4/run.md)，[本机版本和可用工具](environment.txt)见记录。下列脚本在仓库根执行。独立探针和变异从当前 HEAD 取全套宿主源码，在仓内临时目录编译。模拟器各轮串行。

```bash
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
e=docs/interactive-navigation/evidence/cycle-5
c=docs/interactive-navigation/evidence/cycle-4
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh >_build/n5-final.log 2>&1
python3 "$c/audit.py" _build/n5-final.log
bash "$c/callbacks.sh"
bash docs/interactive-navigation/evidence/cycle-3/java-check.sh
bash "$c/jni-smoke.sh"
bash "$c/probes.sh" jni
bash "$c/probes.sh" focus
bash "$e/accept-probes.sh"
bash "$e/regressions.sh"
grep '^N2 ' _build/hosts/article/ios.txt | cmp "$c/ios-frames.txt" -
grep '^N2 ' _build/hosts/article/roundtrip.txt | cmp "$c/memory-frames.txt" -
```

[独立探针](accept-probes.sh)直接取 [c4 验收原文](../cycle-4/accept4-probes.md)中的两段 Objective-C 和运行代码，单独执行普通 article 的 ArticleTests/testArticle。第一次制作副本时没把输入文件更名为 extra.m，尚未进入编译。修正文件名后，在 `7976f29` 用 `bash scripts/build-button-root.sh article` 生成归档再执行脚本，两次[目标断言失败](red.txt)。修正产品代码后在 `2d17353` 上[同一输入和断言通过](green.txt)。[恢复错误路径](regressions.sh)用新常规测试，分别删除覆盖时清零和强制忽略键盘，每个变异都要退出 65 并命中指定断言，见[输出](regressions.txt)。

## 作用范围和对照

1. 详情先排入打开，再开始边缘返回，逻辑层接受打开而拒绝下层返回。原生登记的局部活动号只能由获准终结或卸载释放，详情被临时盖住后两条路径都不会执行。无开始和覆盖前取消的两组原本可用，其余四组结束时都被拒，恢复后点击无效。修后同六组每次关闭数增加 1、详情消失。两端都在开始覆盖时撤销局部所有权。UIKit 先释放活动号再禁用边缘识别器，解除覆盖后复用同一详情和识别器。Android 同时清除触摸指针，注销并失效化旧系统回调，恢复时按版本注册新接收者。延迟调用旧回调无法命中已恢复的详情。
2. [UIKit 常规测试](../../../../platforms/ios/EditorTests.m)覆盖无开始、提前取消、覆盖后取消、失败、短拖和长拖终结，另含终结丢失，共 7 组。每组实际重开抽屉，依次关闭两次抽屉和一次详情，核对原详情身份、关闭数、逐次卸载和有无触觉能力对应的反馈数。恢复错误时，常规用例在覆盖后取消这一组无法重开抽屉。[Android 普通 Activity](../../../../platforms/android/app/src/articleTest/java/lab/fluxion/basis/ArticleTest.java)中触摸 6 组和预测回调 3 组，另在恢复后回调旧接收者。新旧回调的注册、注销和目标检查见 [AndroidOwners](../../../../scripts/AndroidOwners.java) 与 [NavigationTest](../../../../platforms/android/app/src/articleTest/java/lab/fluxion/basis/NavigationTest.java)。移除覆盖的注销或重装调用均由[编译产物检查拒绝](gates.txt)。
3. [UIKit](../../../../platforms/ios/Counter.m)使用现有窗口键盘导线，变化时令抽屉重新布局。[Android](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java)保留实际视口接受的 IME 高度，[抽屉](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/ArticleDetail.java)在创建和视口批次更新底边、可用高度及位移。两端在没有超过安全区下边的遮挡时仍以整窗为底，超过时使用键盘顶边，避免把安全区和键盘相加。原反例窗口高 874，键盘高 224、340 时关闭项原来都在 566–614，现分别为 342–390、226–274，均高于对应的 650、534，第一响应者仍在。恢复旧底边后，常规测试在抽屉已展示且键盘由 0 变为 224 时报告 874 与 650 不符。
4. 两端普通测试先将首行编辑为「行1·5好」，再选中 UTF-16 范围 [1, 4)。以 0、224、340 为三种起始高度，在同一抽屉内循环到另外两种高度。共 9 个静止位置，每个高度均检查初次打开、动态变化、短拖复位和长拖关闭，返回列表后核对同一字段、文本、选区、焦点、反馈与卸载。iOS 用无高度的输入视图和两种 UIInputView，等待实际导线和列底边稳定，命中测试关闭按钮与起拖区域，沿注册识别器的入口送入状态和位移。Android 用例使用真实 Activity 上的 WindowInsets 分派、屏幕触摸和不消费事件的按钮探针，避免依赖可能延迟的按压样式。
5. 同类按原生操作层和返回事务核对。只有详情会带着原生实例临时退出顶层又恢复。抽屉无上层，卸载和关根均走 detach。列表预览无未结束的原生返回事务。按钮与常规返回同步开始并终结，未另持指针。布局方面，底部模态仅有抽屉，详情操作位于上安全区，列表本已按系统输入避让。历史 IN-C1-01 发生在宿主换代，WL-C10-01 涉及解绑前已接受的输入，AC-C11-01 涉及复合行内焦点几何。本轮同一宿主、同一详情实例、成功提交，未解绑或改行内焦点计算。保留交接、复制回调和编辑可见性测试。

## 非空选区补查

用 `a863041` 将光标改为 [1, 4) 非空选区后，两次[同一普通入口](selection-red.txt)都抛出选择器异常。系统把选区辅助视图加入正在编辑的列，键盘避让触发重排时，工具栏把所有直接子视图当作字段写字体。选区不空才暴露这一条件。该路径直接影响本步编辑状态下的抽屉导航，故随本步修复。

`4394555` 使 [EditorColumn](../../../../platforms/ios/Editor.m) 只在绑定次序改变时，按提交的 EditorOrder 保存对应输入框。原生交换仅作用于登记过且实例一致的字段，峰值按同一登记表计，卸载根时清掉顺序。工具栏移除、图片请求、辅助遍历、字号和颜色更新共五处消费同一字段序列，图片候选也按登记的标签查找。普通计数器的列只有按钮和标签，没有输入字段。Android 的 EditorColumn 用 SparseArray 和显式绑定次序管理字段，插图单独放到字段之后，工具栏读取字段前缀。Android 是否在非空选区下改变原生子项仍待设备验证。

`24f10fe` 另在编辑器的 testArticleFocus 中、仅在第二组插入与字段同标签的普通 UIView。异步图片请求、键盘避让、拒收后重试和重排后核对实际子视图位置、登记身份与读屏列表，防止测试只在特定系统插入辅助视图时才生效。原普通 article 的非空选区路径仍使用系统视图。见[修后原探针](selection-green.txt)和[非空选区两项变异](selection-regressions.txt)。

首次整合重试期间，独立探针与负例内嵌的另一轮 XCTest 占用了同一模拟器，发生连接前中止和负例提前失败。见[两条 xcodebuild 命令和中止记录](concurrency.txt)。该次输出不计通过。最终检查点将这些模拟器工作错开，重新执行两项探针和统一门禁。

## 保留检查和环境边界

[统一门禁](gates.txt)、[五轮复核](audit.txt)、[提交中回调](callbacks.txt)、[Java 编译和发现](java-discovery.txt)、[桌面 JNI](jni-smoke.txt)以及[错误抽屉号](jni-mutation.txt)和[错误焦点请求](focus-mutation.txt)按上圈口径执行。本轮五路 K1/K2 共 380 条。三后端和 C11 各 79 条，iOS 共 64 条，未见失败或未知。N2 的 36 条 iOS 和 C11 日志分别与上圈[逐字一致](frames.txt)。读数、增量与资源计数沿用[上圈定义](../cycle-4/run.md)。检查点 `89dd8b0` 增加两端普通测试，`455bcaa` 核对 Android 实际按钮触摸分派，`a863041` 加强非空选区断言。

iOS 实测为本机模拟器，Android 覆盖为 JDK 17 / API 35 编译、字节码及桌面 JNI。Android SDK、NDK、模拟器和设备、Linux、远程作业、双端实机读屏、系统手势与物理触觉按[原移交表](../cycle-4/run.md)继续追验。双端按系统版本的真实回调、手势竞争和中断留给 M-02 S2。

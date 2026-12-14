# M-03 S2 中断、恢复和无后续帧退出

产品检查点 `29d6fb6`。从[普通 article 和干净检出说明](../../run.md)准备环境。[本机探测](environment.txt)和[接口结果](interfaces.txt)记录实际版本与依赖，三个只读依赖无改动，生成接口无漂移。以下命令在仓库根执行。复用前几圈的脚本时读取本次构建产物。模拟器命令串行运行。

```bash
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
c=docs/interactive-navigation/evidence/cycle-4
d=docs/interactive-navigation/evidence/cycle-6
e=docs/interactive-navigation/evidence/cycle-7
f=docs/interactive-navigation/evidence/cycle-8
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh > _build/navigation-ci.log 2>&1
python3 "$f/audit.py" _build/navigation-ci.log
python3 "$f/mutations.py"
python3 "$e/mutations.py"
python3 "$f/repeat.py"
bash "$f/geometry.sh"
bash "$f/jni-n4.sh"
bash "$e/transactions.sh"
bash "$e/jni-n3.sh"
bash "$e/stale.sh"
bash "$c/callbacks.sh"
bash "$c/jni-smoke.sh"
bash "$c/probes.sh" jni
bash "$d/java-check.sh"
bash "$d/dispatch.sh"
bash "$c/probes.sh" focus
bash "$d/retained.sh"
bash "$d/regressions.sh"
```

上面的 `geometry.sh` 需要本地克隆中保留上一检查点 `d3be052` 的历史。桌面 JNI 检查采用 macOS 和本机 JDK 17，`BASIS_JAVA_DEPS` 目录见[前一里程碑说明](../cycle-6/run.md#复跑)。判定器和回放通过标准见[冻结输入](../d0/inputs.md)和[运行说明](../../run.md)。有能力与无能力各冷启一次。原生回放按真实事件和提交走普通归档，没有增加测试导出。

## 输入与观测

[MoonBit 表](../../../../src/app/navigation_wbtest.mbt)派生 C11、UIKit、Android 三路输入。沿用 N3 的第 0 至 5 步，key 3 原生编辑「中🙂文」，选中 UTF-16 [1, 3)，移动到零基位置 3，滚动至 48 并预览。首个可见 key 为 2，行内偏移 0，编辑框在未滚动坐标 y=144。每步比较已单独核验的 N3 前缀，记录绑定、作用域、布局节点及代数，之后对照该身份。每代检查平台输入控件和窗口中存续行的实际身份，重连允许重新物化平台控件。第 4 步开页前的活跃作用域为 68。

|轨迹|每档条数|检查结果|
|---|---:|---|
|主序列|20|半程位移随整窗 390 → 844 → 390 依次为 195 → 422 → 195。横屏保留 9 行，竖屏恢复 17 行。事务 1 取消回原位。事务 2 半程换代，旧池退役 3 次，原页和 69 个作用域保留。新代从基准 1 恢复详情。旧确认在空闲及新事务中均无效。新确认后仅关闭一次，回到 68 个作用域|
|抽屉半程关根|10|详情、抽屉同在，抽屉下移 160。无后续驱动，关根销毁两个逻辑层，正常关闭与反馈均为零|
|拒收后关根|11|提交期间插入重复确认，拒收保留基准 7、70 个作用域、待处理 1、重试 1、半程抽屉。直接关根，持有全部清零|
|拒收后换代|18|旧池退役 2 次。新代已确认详情和抽屉均在，事务 0、位移 0、70 个作用域。新事务复用编号 1，旧代同号确认不生效。依次确认后，正常关闭 2、作用域 68、反馈按能力为 0 或 2|
|后台与连续两轮挂卸|19|半程收到停用，原位恢复，重新激活和迟到确认不提交。两轮详情和抽屉分别挂载、逐层关闭，累计挂载和正常关闭均为 4，每轮结束作用域回到 68。最终输入 22、确认基准 14、命令 53、3480 字节，反馈 0 或 4|

以上共 142 个帧观察、4 条旧代断开和 10 条关根，见 [C11 与 UIKit 原始观测](frames.txt)。首轮 UIKit 回放曾在换代后因测试分支多余的 `break` 跳过新控制器的挂接，导致 `h.editors == list` 断言失败。修正后用初始挂接和换代共用的显示路径复跑，另验证新旧控件身份不同、旧场景已解除调度、手势及输入回调。系统停用和恢复通过 UIKit 场景通知注入。固定横竖屏通过改变视口和安全区驱动，真机旋转另验。

## 反例与范围

- **整窗尺寸。** [最初失败](red.txt)是详情半程用列表宽度 750 计算出 375，原生详情按横屏整窗 844 显示 422。按滑动距离应等于顶层可移动表面相应尺寸乘进度的规则，核对 [UIKit](../../../../platforms/ios/Counter.m)、[Android](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/ArticleDetail.java)、[内存宿主](../../../../src/app/editor_memory.mbt)和 [C11 观测](../../../../platforms/shared/article_roundtrip.c)。两平台分别从视图边界与实际抽屉高度取值。内存宿主原先把安全内容框当作外层表面，且只在提交中更新位移。C11 回放原先只在导航命令中观察位移。修正后内存以视口变化为尺寸来源，读取已确认进度，覆盖首挂、普通 resize、安全区更新和重连。C11 在窗口和导航任一变化时按外层尺寸观察。列表自身继续使用原内容约束。未创建场景或指针路由。
- **同类检验。** 查过历史安全区问题，[Q-05 记录](../../../adaptive-content/retro.md)涉及旧宿主的列表边距。此次对照详情横移、抽屉纵移两轴，以及外窗变化但列表不必重排的场景。只增右侧 40，列表宽度不变，半程应从 195 到 215。高度 300、上 10、下 20 的抽屉半程为 145，外窗增高至 320 且键盘覆盖 40 后为 135。两次列表约束均未改变，不增加提交。[同一测试在三后端修前与修后](geometry.txt)分别命中 375 与 195 的旧值，并在修后通过。普通列表、标题和插图不随手势平移，保留原几何门禁。
- **过期输入与持有。** C11 以另一个已关闭会话的实例号配当前代数，以及原实例号配旧代数分别提交。旧接收者、旧控件和同号旧确认均不可影响新一代。[桌面 JNI](jni-n4.txt)使用真实弱引用接收者、相同和不同代数交叉重送，核对换代后完整编辑码元、焦点、选区、框、校正偏移和测量持有。五种分支结束均为零会话、零持有。根清理在 [App::dispose](../../../../src/app/app.mbt) 检查作用域、订阅、队列、布局和页面挂卸平衡。内存额外核对根销毁不会计作正常关闭。
- **历史反例。** [提交期 32 组](transactions.txt)、[抽屉回调 8 组](callbacks.txt)、[实际 C11 接收和反馈交错 12 组及变异](repeat.txt)均用本次构建复跑。最后一组复用上圈验收探针时，从测量辅助代码排除新增且无关的旧实例变量。[N3 桌面 JNI](jni-n3.txt)、[N2 桌面 JNI](jni-smoke.txt)、[旧序号](stale.txt)、[错误抽屉号](jni-mutation.txt)、[Java 测试发现](java-discovery.txt)和[返回接收者诊断](dispatch.txt)分别核验。模拟器另测[恢复焦点错误](focus-mutation.txt)、[被覆盖的手势和两档键盘](retained.txt)、[触觉、错误识别器、阈值和方向](regressions.txt)。预期失败的故障注入保留退出码及命中断言。
- **计数。** [统一门禁](gates.txt)检查实际类型、符号、控件注册和测试发现。三后端、C11 和 UIKit 的 K1/K2 共 1460 条，失败和未知均为 0，其中 N4 为 780 条。五路共同观测各 280 条，在每组内按执行顺序逐条一致，宿主工作量另按实际计数断言。内存和 C11 各另有 15 个换代交错。[五轮计时](audit.txt)含类型发现，不含构建和宿主回放，每条中位数依次为 2.225、2.219、2.230、2.250、2.332 毫秒。除统一门禁的负例外，[N4 扰动](recovery-mutations.txt)在五路各独立改变 10 个字段。[N3 扰动](mutations.txt)24 项和[上圈独立记录扰动](repeat.txt)25 项同样被拒绝。恢复原记录后均通过。

本机环境缺 Android SDK、NDK、Gradle、adb 和真实设备。未经实测的系统、真机、远端和性能项目及复跑预期见 [Q-10 移交表](../../run.md#q-10-移交表)。

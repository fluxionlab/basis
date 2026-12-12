# AC-C7-01 拒绝业务源后的图片投递

本步接续 S5。复现时为 e220f74，产品提交 d5ac147。固定 A5 输入不变。本次另外交叉检查三个不同的时点，即拒绝不合法的源、拒收有效的提交，以及宿主真正应用提交。判定时分开记录已接收请求、业务目标、宿主候选、实际展示、控件持有和帧基准。

## 复跑顺序

在仓库根执行。绝对依赖按[干净克隆说明](../cycle-4/run.md)准备。工具与硬件同[上次](../cycle-7/environment.txt)，BASIS_JAVA_DEPS 指已有的 JDK 17 和 API 35 编译依赖目录。隔离反例编译在仓内临时目录，独占已启动的模拟器。使用包含 d99ffc5 和 e220f74 的仓库历史。

```bash
export PATH="$HOME/.moon/bin:$PATH"
export BASIS_JAVA_DEPS="$PWD/_build/android-source-check"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
B=docs/adaptive-content/evidence/cycle-7
D=docs/adaptive-content/evidence/cycle-8
bash scripts/update-mbti.sh
git diff -- '*.mbti'
bash "$B/accept7-probe.sh"
bash "$D/suffix.sh"
moon test --target native src/app/adaptive_wbtest.mbt -f 'A5 refused*' -v
( date; bash scripts/ci.sh; rc=$?; date; echo "ci exit $rc"; exit "$rc" ) >_build/s5-repair.log 2>&1
python3 "$D/audit.py" _build/s5-repair.log
bash "$D/compare-ios.sh"
bash "$D/jni.sh"
bash docs/adaptive-content/evidence/cycle-6/c11.sh
python3 "$B/qualify.py"
```

## 机制和同类

- 原实现的 RxList 游标要继续接收生产者按原数组下标给的补丁，包括暂时非法的源。已接收的图片结果属于 UI 输入。拒源时事件已消费，下一帧没有事件重新驱动投影，变高时若沿用游标又会重复拒绝。现在只有源或条件分支变化才提交生产者数组。单独的图片几何与字体、密度一样使用已验证索引。图片只影响对应行及受累积高度影响的后缀，仍保留生产者未处理的区间供后续修源。文档输入在拒源后保留一次刷新机会，不重放事件本身。正常提交后清除重试标志，拒帧后沿原有确认机制保留目标。
- [WL-C8-01](../../../windowed-list/retro.md)当时覆盖原生焦点、失焦和滚动。新增的文档输入与异步图片没有纳入该恢复路径，尤其是等高成功只改身份。普查 EditorEvent 的实际分派，Snapshot 与 Scroll 由原生值、焦点投影和 pending_scroll 处理，Move 由生产者补丁处理，FontScale 在实际变化时标记布局。另覆盖 Request、Decoded、按压及取消、释放、后台和调色。Activate 与 Release 共用动作执行，Foreground 本身只恢复可交互状态，A2 另验。无新手写事件清单或第二套提交基准。
- [原探针](../cycle-7/accept7_wbtest.mbt.txt)从 SetAt、Splice、ReplaceAll、同批清空重建、条件分支、非法 key、超长正文制造拒源。单独清空和重排不会凭空重复合法键。图文页行高供应固定有效，自定义尺寸无效由原窗口探针覆盖。每种拒源与首次占位、换图占位、等高成功、两种变高和失败交叉，再分别有无同帧滚动。内存新增常驻测试验证第一次无输入重试、修源和再次空闲，核对控件对象、绑定、内容、尺寸、首个可见 key、偏移、拒源次数、下行与释放。源拒绝与下行拒收可以叠加。C11 和两端平台另用头插两次 68、删除重复项的真实业务路径。图片前还有一行，原生滚动 146 已确认，第 2 行顶边在窗口上方 10。甲从 40 增至 64 后仍为该行，滚动变成 170，顶边为 160。拒收宿主提交的分支必须保留旧展示和候选，首次接受前后都不再发请求。
- 两端候选随本代请求和原生控件标记保存。接受新请求即结束旧候选，成功安装图片后转为展示，应用确认后的标题或原控件消失即结束尚未安装的候选。仅滚出时已确认图仍按业务编号保留。没有提交或提交失败本身均不释放有效候选。关闭与换宿主走既有 detach。两端回归额外验证甲已解码、未显示时换乙、乙也已解码、无既有图片指令可撤销时仅卸载行，先拒收再确认，标题仍在且候选清零。原测试继续覆盖标题和列表一起移除。A6 乱序和换代等完整矩阵仍在 S6。

## 先红后绿

- 同一[独立三端命令](../cycle-7/accept7-probe.sh)，[修前](probe-red.txt)每后端 63/84 未恢复，退出 2。[修后](probe-green.txt)每后端 0/84 未恢复，另 252 组几何、保留编辑、拒收、复用与卸载对照通过，原焦点、失焦与滚动恢复仍通过。常驻矩阵同样[修前失败](regression-red.txt)、[修后通过](regression-green.txt)。
- 同类排查中，最早只比较图片编号的局部修正遇到解码失败保持占位、同帧换强调色和拒源时，标题标记[停在 1 而非 5](effects-red.txt)。进一步试验把所有事件都标成待重试，既有 [W3Refusal](overretry.txt) 检出 step 4 对已在系统展示的快照多记了一次重试。现仅为本次涉及的文档效果保留重试，原生编辑与窗口条件不变。新增[效果回归](effects-green.txt)并确认按压释放仅执行一次。初次单跑 scripts/test-moon.sh 只传了 src/app，78 个用例通过但被根包完整性检查拒绝，随后均按 G 传入全部包，无放宽。
- [UIKit 原反例](ios-red.txt)确认空闲返回成功、提交 0、目标 5、展示 0、候选 0、高 40，修源两次刷新仍失败。运行 [compare-ios.sh](compare-ios.sh)，收到[混合版本对照](compare-ios.txt)。用旧协调器配新宿主，空闲未提交时仍持候选，修源后一次发布。用新协调器配 d99ffc5 的宿主，重试能发布，但合并卸载时仍持 80×64 的 UIImage，XCTest 退出 65。恢复 d5ac147 后[同一反例](ios-green.txt)首次空闲就提交一次、展示 5、高 64，修源和再空闲均成功，无额外下行。合并卸载与标准 A5 同时通过。
- [额外区间测试](suffix.sh)让源先在第 4 行制造重复，同时修改第 9 行。再交付图片，任选第 12 行制造第二次拒源。只修复错误的键，验证中途没有提前显示第 9 行的新正文，修复时该正文仍能应用，原控件、锚点 −10 和图片未变。四档密度、三种高度、一次或两次拒源、零到两次拒帧，每后端 [72 组](suffix.txt)。
- [桌面 JNI](jni.sh)用 JDK 17 和真实归档分别把修源安排在第一次重试前、连续拒收中、首次提交后。0–2 次拒帧的 9 个交错各跑 8 轮，核对确认前后目标、图片、尺寸、锚点、空闲、标记与关闭。首次探针误把 JNI 第 6 个值当作高度，头插后[实际边缘](jni-setup.txt)为 48 与 88。改为下沿减上沿，保留高 40 及确认后 64 的要求。另跑 JUnit 4 项及 A1–5 桌面回放各 32 轮，按编译所得 22 个编辑器用例分别合成两项新增用例的缺失、重复、未知、跳过和失败 XML，复原后通过。见[结果](java.txt)。[C11 插桩](c11.txt)沿用 ASan 与 UBSan 检查宿主及回放，链接的 MoonBit 归档内部未插桩。
- [判定器资格化](qualify.txt)在内存、C11、UIKit 使用[上圈脚本](../cycle-7/qualify.py)重新运行，各 22 个日志变体均被拒，恢复各运行 5 次。[接口重新生成](mbti.txt)后无差异。

## 环境交接

沿用 [Q-10 平台交接](../cycle-7/run.md)。本机无 Android SDK、NDK、Gradle、adb 和设备。设备侧用 JDK 17、API 35、NDK 27.2.12479018、Gradle 8.9 执行 `BASIS_ANDROID=required bash scripts/ci.sh`，核对两种 ABI、设备实际加载、WindowTest.articleSourceRecovery 和 articleStagedRelease 与既有 20 个编辑用例各通过一次，A1–5 仍应分别 12、19、8、11、17 项，无失败或未知。上述合成报告只验证报告判定，不能代替实际 Bitmap、View、线程和读屏行为。双端真机及远程 Linux、macOS 作业仍待实测。

## 完整门禁

[完整 G](gates.txt)在 d5ac147 上退出 0，零警告。三端各 86 项，XCTest 26、9、9 项。分别删除新增的 MoonBit、C11、UIKit 拒源回归记录，三个入口均检出缺失。[对照](audit.txt)按名称及次数保留上一圈 150 项故障，再增加这 3 项。A1–5 在每路核对 11、18、7、10、16 个活动帧，平台工作量逐端判定，确认和退出另外核对，合计每路依次为 12、19、8、11、17 项。五路 A5 含关闭和原生工作在内的 85 条记录与 c7 相同。

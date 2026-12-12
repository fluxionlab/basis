# AC-C9-01 请求和绑定同寿命

产品检查点 `5196887` 修复请求归属，`53e4bbc` 在编译器解析的访问清单中登记新读取。依据目标 3、要求 3–4、D-03，范围为 A6、拒收和重挂补充交错及相邻的 A5。协议、公开接口、平台生产代码、冻结的十个分支和验收方法不变。

## 复现与边界

| 5dce0a8 所含原实现 | 修后同一入口 | 判据 |
| --- | --- | --- |
| [三端探针](before.txt)退出 2 | [逐端结果](probe.txt)退出 0 | 各 176 组中，旧图 40、仅占位 40、等待未清 80，修后均为零。其余 16 组标签仍相同，成功和失败回调继续有效。 |
| [UIKit](before-ios.txt)退出 65 | [同一 XCTest](ios.txt)退出 0 | 旧标签 1 指向的逻辑行已经退出。重挂标签 20 之前或之后完成，均应无等待、无图、无占位，首行编辑框 y 为 0。 |
| [桌面 JNI](before-jni.txt)退出 1 | [同一 peer](jni.txt)退出 0 | 旧标签早交付、迟交付、新标签拼接旧请求号三个分支，均在旧请求入队时拒绝，后续结果都无效。 |
| [新增白盒测试的原始失败](red.txt) | [两项独立回退与复原](mutation.txt) | 一个检查实际准入和再次拒收，一个在一次发布前分开投影两个批次。独立恢复错误行为时都在目标断言退出 2，复原后两项通过。 |

- 查阅 [AC-C7-01](../cycle-8/run.md) 及 [WL-C8-01、WL-C10-01](../../../windowed-list/retro.md)。非法源保留最近有效投影，提交内编辑快照仍有交付规则。AC-C9-01 是有效删除已投影、宿主拒收后又收到原控件的图片请求。原先仅按已确认行准入，再按 key 1 生成图片。这个时间差允许旧控件重新创建已删除的槽位。
- [入队与投影](../../../../src/app/editor.mbt)沿用 [窗口身份](../../../../src/app/editor_window.mbt)。Request 和 Decoded 在更新请求号、等待、期望及事件序号前，都要有相同的已确认 key 与标签、有效索引，以及同标签物化行或尚未断开的暂离控件。滚出被拒后原标签仍在暂离表，可正常回返。滚出获确认时继续撤销等待。每个有效投影失去 key 1 时清空等待、期望和节点，保留最后一次展示供宿主拒收与重试，保留单调请求号防止重放。无须第二份绑定索引或另一个写者。
- [内存回归](../../../../src/app/adaptive_wbtest.mbt)覆盖 Splice、SetAt、Clear、ReplaceAll 和条件行退出，滚出为对照。四种前态为无图、等待、已展示、拒收候选，各测成功和失败。五种退出还在重挂发布被再次拒绝时再尝试一次，检查序号、控件、等待、期望和空闲。合法新请求只生效一次。补充[原验收脚本](../cycle-9/accept9-probe.sh)变换交付早晚和拒收次数。[同标签 120 组](cross.txt)再区分同一代替换、换代重用请求号和先关闭。Reorder 不移除逻辑 key。同一批次删后插回保留标签。另用白盒的 scheduler.flush 将两个批次分开交给真实列表订阅，证明在一轮发布里旧槽也不能跨有效投影存续。
- [C11](../../../../platforms/shared/editor_roundtrip.c)经实际归档，在两次拒收中检查应用布局和更新数，随后核对新旧标签混搭、成功和失败，以及第 2 行作为锚点的 y 与偏移均从 48 到 112。重挂仅新首行和新进入的预取行 17 各写一次，额外空闲无提交。初版测试把已编码的 writes 当作已应用量，核对 submit 和 apply 后改用 updates。未改变应用行为。
- [UIKit](../../../../platforms/ios/EditorTests.m)在后台实际解码，主线程控制交付。首轮把旧解码留到重挂后。另两轮先展示 64，再令 88 的候选被拒，随后删除与重挂再被拒。分别验证正常重试后释放和不再送帧直接销毁，检查暂存、展示、视图、第二行身份和锚点。Android [设备用例](../../../../platforms/android/app/src/editorTest/java/lab/fluxion/basis/WindowTest.java)保留真实 Decode 交付，分别在重试和直接关闭后检查像素清空。旧请求在准入时已被拒，外部硬送结果的分支由内存、C11 和 JNI 覆盖。
- 修复初版完整 G 在[读取清单](routing.txt)拦住新增的暂离表访问。53e4bbc 按编译器解析将 EditorList::enqueue 精确登记为读取者，继续拒绝其他未分类访问。两个新增行为变异和 Moon、C11、XCTest 缺失均接入 G。另复跑[原有真实故障](faults.txt)、[UIKit 变异](ios-faults.txt)与[五路判定器](qualify.txt)。放行过期候选、拒收即丢像素、替换仍持甲分别在模拟器退出 65，恢复原版通过。每路 2,695 次记录篡改均被拒绝。

## 复跑

[本机环境](environment.txt)使用可用的本地 Java 依赖。干净克隆按[前置说明](../cycle-4/run.md)设三个绝对依赖路径和 BASIS_JAVA_DEPS。以下命令从仓库根执行，独占模拟器。先红使用 5dce0a8 的实际产品与 c9 归档，修后使用本圈归档。桌面 JNI 的合成报告脚本按编译结果将预期总数更新到 24，并专门删除或篡改新增用例。

```bash
export PATH="$HOME/.moon/bin:$PATH"
export BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
D=docs/adaptive-content/evidence/cycle-10
P=docs/adaptive-content/evidence/cycle-9
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
( date; bash scripts/ci.sh; rc=$?; date; echo "ci exit $rc"; exit "$rc" ) > _build/s6-repair.log 2>&1
python3 "$D/audit.py" _build/s6-repair.log
python3 "$P/qualify.py" _build/s6-repair.log
bash "$P/accept9-probe.sh"
bash "$P/cross.sh"
bash "$P/faults.sh"
bash "$P/accept9-ios.sh"
bash "$P/ios.sh"
sed -e 's/len(cases) == 23/len(cases) == 24/' -e 's/articleRaces/articleRejectedRemoval/g' "$P/jni.sh" > _build/c10jni.sh
bash _build/c10jni.sh
bash "$P/accept9-jni.sh"
```

[接口](mbti.txt)无变化。[桌面 Java 与 JNI](java.txt)通过实际编译、4 项 JUnit、A6 的 320 个分支及新增用例报告的五种错误和正常对照。尚未实测 Android Views、Looper、BitmapFactory。Q-10 在 JDK 17、API 35、NDK 27.2.12479018、Gradle 8.9 和设备或模拟器运行 `BASIS_ANDROID=required bash scripts/ci.sh`，原有设备用例加 WindowTest.articleRejectedRemoval 各一次，K1–3 均应零失败零未知。双平台真机、远程 Linux 与 macOS 按[既有平台清单](../cycle-7/run.md)交接。

## 完整结果

在 53e4bbc 上于 07:23:50 至 07:32:41 CST 运行[完整 G](gates.txt)，退出 0，零警告。三后端各 89 项，XCTest 28、9、9 项。[五路审计](audit.txt)对照内存三端、C11、UIKit 逐步共同字段，A1–6 每路各 12、19、8、11、17、75 项，均为零失败零未知。包含原生与退出字段在内的 375 条 A6 记录与 c9 全部相同。原有 168 项负例均在，新增 5 项全部命中。

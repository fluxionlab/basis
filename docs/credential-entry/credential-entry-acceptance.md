# credential-entry 验收记录

## 未闭合缺陷

c2 **不接受**。M-02 O1 恢复开放。按双端真实编译及本机分级验证重算，验证码接入端数为 1。保留通过项，R-04、R-05 待 O1 补验。没有变更编号要求或设计。

**CE-C2-01，阻塞，上游契约不符·platforms/android，逃逸 A。** K1 W 的五个输入框在换绑后仍带旧自动填充 ID。对照 [WindowTest.trace](../../platforms/android/app/src/editorTest/java/lab/fluxion/basis/WindowTest.java#L1404) 的原断言，step 3 记录五个系统 ID 后，在 step 4、6 分别应有 0 个旧 ID。按 API 35 的源码切片实测分别为 5、5，三次合计只有 5 个不同 ID，预期 15 个。故同一系统 ID 可再指向另一逻辑输入框，与[接入说明](run.md)及强制 Android 测试矛盾。影响目标 1、编号 1、3、4 及 R-04，不能按缺设备放行。未在 Android 设备运行，也未声称实际收到了错误填充。

## 根因与范围

- [EditorColumn.Field.bind](../../platforms/android/app/src/main/java/lab/fluxion/basis/EditorColumn.java#L152) 在脱离窗口后调用 `setAutofillId(null)`。[Android 15 View](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/core/java/android/view/View.java#L10201-L10224) 对从未显式赋值的 ID 直接返回。[首次读取](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/core/java/android/view/View.java#L10098-L10105) 只缓存系统生成的 ID。该输入框没有显式赋值，清空提示和更换业务 tag 均未使旧 ID 退役。
- 复现位于主仓 `_build/credential-entry/a2/_build/id-check`。用仓内 JDK 17 运行 `java Rebind.java`，退出 1，见 `_build/credential-entry/rebind-a2.log`。由 `probe.py` 直接提取本次 bind 和上述 View 的 getAutofillId、getAutofillViewId、setAutofillId 三个原方法。仅隔离无关的 UI、日志和分配环境。模拟脱窗状态，按照 W 在同一五个对象上绑定 1..5、10..14、1..5，每轮取得 ID 与先前集合比较。独立 ID 对照 `java Distinct.java` 退出 0，基线 4a727ff 的 `java Old.java` 同样复现 5、5。基线尚无验证码入口，本次新增的重置分支及设备断言明确要求隔离。
- 同类核对了生产输入控件、注册、绑定和脱离路径。Android 仅 EditorColumn.Field 一种，对换绑统一走 [apply](../../platforms/android/app/src/main/java/lab/fluxion/basis/EditorColumn.java#L340)。目标转普通、普通转目标及普通互换均受影响。同一 tag 重排、永久移除、交接新对象没有把旧对象换给别的 tag。UIKit 不使用该 ID。既往卡片未见同因复发，单点平台语义误判，无多处写者或跨层改造依据。
- 已有 `WindowTest.windows` 会拒绝复用旧 ID。本机 CI 实编且发现该方法，缺设备未执行。[示例核对](evidence/cycle-2/verify-examples.sh) 只确认存在调用，无法确认调用生效。逃逸 A 归于本地看不到该失败。补救须直接观察同一类系统身份在换绑前后的变化，并保留设备断言。

c2 从 db37905 干净克隆复核 0851b15，未发现方法偏离。

1. 预期 1 命中。K1 F 的九步内存与 UIKit 逐条相同，34 项统计匹配。B 保持焦点，版本从 1 到 2，选区 [6,6]，无回声或登录，重复、重排、旧写和移除结果符合预期。提交仅首挂、重排和删除各一批，移除后作用域减三，效果、边和节点各减一，退出排空。Android 原生入口及 F 自动化实编。
2. 预期 2 未命中。W 内存与 UIKit 八步、43 项统计相符，五个对象复用两次，提示 tag 为 1、1、1、1、0、0、11、11。Android 有 CE-C2-01。
3. 预期 3 未命中。两个独立调用例在 iOS 设备与模拟器、Android JDK 17/API 35 均编译，配置示例可解析。K2 重算 25 条 86 步，仅两条确认后成功，9 种终止交错无迟到生效，V 旧确认未生效。独立注入错误提示、重复输入、复用旧 tag、未知记录、过早成功、旧确认生效及交接后误投，七次均在目标断言退出 1。编号 2 成立，编号 1、3、4 尚有上述矛盾。追验边界见 [Q-10](run.md#q-10-追验)。拒绝本圈完结提案，缺陷可局部复验，暂无复评条件。

## 下一步要达成的结果

M-02 O1 原步返修，预计工作者 25 分钟、独立验收 20 分钟。c3 预期如下。

1. CE-C2-01 关闭。Android 在 K1 W 两次复用中，step 3、4、6 的五个对象保持一致，各次自动填充 ID 集合分别含五个成员，三组两两不交。旧身份不能命中新绑定。所有复用途径满足该约束，普通字段和同一绑定重排不受影响。以 API 35 实际语义取得同一断言的先红后绿结果，保留设备测试，明确本机验证与设备实测的边界。
2. K1 F/W、K2、G、双端调用例、配置与追验清单按本机分级全部通过。保留增量、释放与反例检查，编号 1–4 无未决冲突。

## 门禁

当前应红项为上述 W 旧 ID 断言。完成应绿，保留 `BASIS_ANDROID=required bash scripts/ci.sh` 中的设备验证。修改后执行 `bash scripts/update-mbti.sh` 并核对差异，在干净克隆复验调用例与 `bash scripts/ci.sh`。本次校验日志见主仓 `_build/credential-entry/` 内的 `ci-a2.log`、`compare-a2.log`、`examples-a2.log` 和 `negative-a2.log`。

独立 CI 从 02:00:32 到 02:17:34 退出 0，零编译警告。三后端各 120 项，六套 C11，JNI 21 方法和 7 回调，Android 三组所有权无违规，editorTest 实编发现 27 项，XCTest 五组分别 31、3、9、9、5 项通过，336 项故障注入均被拒。Android 设备及其他环境缺项按[接入说明](run.md#q-10-追验)单列。

## 工作者提案

c3 M-02 O1 返修，产品检查点 be79d5e，实际约 21 分钟，含干净检出 G 17 分 07 秒。M-02 标待审，请独立复验 CE-C2-01。无对主 agent 提问，无复评或换量提案。

1. 先用验收者保留的 Rebind.java 重现两次 5 个旧身份命中。在所有已安装字段的脱窗换绑分支显式赋回 ID 后再重置，原探针复跑结果为 0、0。新增本机 JVM 检查直接运行固定 Android 15 View 源码的四个方法与本仓 bind，核验启用和关闭提示的五控件重复换绑。三组各 5 个系统身份，两两不交，累计 15，旧 ID 查找无命中。保留 WindowTest.windows 设备断言，增加普通编辑和重排同一对象 ID 不变的设备断言。见[同类范围与排除依据](evidence/cycle-3/run.md#同类范围)、[先红后绿及再次换绑的反例](evidence/cycle-3/rebind.txt)。
2. 干净克隆中 K1、K2、G、两套独立接入和配置检查按本机分级通过。三后端各 120 项，iOS 五组 XCTest、六套 C11、Android 三组引用检查、27 个设备测试实编、336 项故障注入均符合预期。见[本圈实测](evidence/cycle-3/run.md)。本机未执行 Android 设备、真实建议、选择器与端到端，继续按 [Q-10 清单](run.md#q-10-追验)追验。

按实际平台绑定和本机工程证据提报验证码接入端数 2。若独立验收接受，建议本圈执行最终核验，复核 CE-C2-01、R-04/05、K1、K2、G 和编号 1–4。预计验收 20 分钟。

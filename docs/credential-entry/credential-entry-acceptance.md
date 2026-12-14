# credential-entry 验收记录

## 未闭合缺陷

无。c3 **已完成**。从干净克隆 d0300e6 独立复验产品提交 be79d5e，按本机分级重算验证码接入端数为 2。M-02 O1 完成，R-04、R-05 退休，M-01 的 K2 复验通过。两项预期均命中，无方法偏离、编号取舍或复评请求。

## 根因与范围

### 预期 1 命中，CE-C2-01 已关闭

- **上游契约不符·platforms/android，逃逸 A。** 原缺陷阻塞核心目标 1 和编号 1、3、4。K1 W 中五个控件换绑两次，每次仍有五个旧身份有效。c2 在 4a727ff 同样复现身份保留，彼时没有验证码入口。新增的字段隔离语义与设备断言使之成为本项必修问题。[Android 15 View](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/core/java/android/view/View.java#L10201-L10224) 忽略对隐式 ID 的直接清空。旧门禁实编了 [WindowTest.windows](../../platforms/android/app/src/editorTest/java/lab/fluxion/basis/WindowTest.java#L1404)，本机无设备不能执行，原调用例也只确认存在重置调用。
- [生产字段](../../platforms/android/app/src/main/java/lab/fluxion/basis/EditorColumn.java#L152) 在脱窗换绑时显式赋回当前 ID 再清空。复核主源集及 EditorColumn.apply 的创建和复用途径，唯一可编辑字段统一经过 detach、bind、addView，覆盖目标转普通、普通转目标和普通互换。已有 tag 重排不换绑，交接新建对象，永久删除不复用。iOS 无该类系统 ID。历史检索未见复发，单点 API 语义错误，无独立写者冲突。
- 在隔离副本对 8b32539、be79d5e 分别运行 c2 原探针和[新门禁](../../scripts/check-editor-autofill.py)。两个判定均先退出 1、再退出 0。新门禁直接使用固定 API 35 的分配、重置与查找方法和本仓 bind。选择 key 1 或不选择时，同样五个对象在 step 3、4、6 各有五个身份，累计不同 ID 从 5、5、5 改为 5、10、15，后两次旧 ID 查找命中从 5、5 降到 0、0。另注入仅普通字段漏重置的变体，选择 key 1 全过，关闭提示后旧 ID 两次命中 5、4，判定器退出 1。设备测试仍要求三组 ID 不相交，并在 [EditorTest.oneTimeCode](../../platforms/android/app/src/editorTest/java/lab/fluxion/basis/EditorTest.java#L130) 核对原绑定重排时 ID 保持。JVM 试验隔离挂接和系统服务，实际系统分配及填充送达保留设备追验。

### 预期 2 命中，最终核验

- 编号 1，K1 F 的 9 步和 W 的 8 步在三后端内存与 UIKit 逐项匹配，含 34、43 项统计和工作量。内存 W 关闭行另有 8 个事件和 30 条命令的拒绝计数，单独核对后再比共同的清洁标记。仅 B 带提示，聚焦后版本 1，填充后 2，选区 [6,6]，无组合。重放同值、重排、旧写、移除与迟到事件无回声或登录。首挂、重排和移除各一批，总计 3 次布局、缓存命中 5、未命中 6、9 个框、15 条命令、896 字节。移除时作用域减 3，效果、边、节点各减 1，队列归零。W 两次各复用 5 个对象，提示 tag 依次为 1、1、1、1、0、0、11、11，旧快照无效，两个场景均无下一帧关根。
- 编号 2，K2 实际 iOS 结果 25 条 86 步。仅两条服务确认后成功，配置缺失不可用，取消、失败和错误分类相符。V 的旧成功到达后仍在等新回复，最终仅取消与错误。三个在途阶段各自取消、卸载或交接共 9 种交错，全部迟到回调无效。各路径结束在途数为 0，编辑页基线不变。核对两端 SDK 请求与回调、服务接口、宿主失效顺序、测试源集隔离与四态声明。另用本轮结果独立注入错误提示、重复提交、恢复旧 tag、未知记录、断言即成功、过期确认被接受和交接后误投，7 项均在对应断言退出 1。
- 编号 3，按[接入说明](run.md)运行[样例检查](evidence/cycle-2/verify-examples.sh)，两个入口在设备及模拟器 arm64、iOS 16 目标和 JDK 17.0.21.1、API 35、Credentials 1.5.0 均独立编译。三个 JSON 与 XML 可解析，域、应用及服务配置一致且默认关闭。仅合成数据，未使用真实身份、秘密或短信，无外部配置变更。
- 编号 4，G 结果如下。未跑的 Android APK、Gradle 单测与设备、Linux、远程 CI、真机内存、真实建议、系统选择器和端到端验证按 [Q-10 清单](run.md#q-10-追验) 的命令、授权和预期接续。本机缺完整 Android SDK、NDK、Gradle、adb、设备及已授权关联域、签名测试身份与服务。本次工程验收不外推到以上环境。

## 下一步要达成的结果

接受本轮完结提案。无下一圈。由主 agent 总结并按任务约定接力。

## 门禁

主仓 `_build/credential-entry/a3` 为干净克隆。日志在主仓 `_build/credential-entry/` 的 `ci-a3.log`、`rebind-a3.log`、`compare-a3.log`、`examples-a3.log`。后续保留本机检查及 `BASIS_ANDROID=required bash scripts/ci.sh` 的设备断言。

本机 macOS arm64，moon 0.1.20261207、moonc 1.0.0-rc2+ca74ebe6d、Node 26.13.0、Xcode 27.2，delta 77b41bb、layout c36d709、locus bb7d918。依赖、分派自测、`bash scripts/update-mbti.sh` 与接口差异检查均退出 0。02:39:33–02:56:38 独立运行一次 `bash scripts/ci.sh`，耗时 17 分 05 秒，退出 0，编译警告 0。三后端各 120 项。实际协议覆盖 20 种编辑事件、7 种命令。六套 C11 各 7 回调，编辑器回放 11 导出，其余各 10 导出。JNI 21 方法、7 回调。Android 三组各核对 69 个引用字段、17 处捕获，违规 0。editorTest 实编并发现 27 项，未运行设备。XCTest 五组 31、3、9、9、5 项均通过。336 项故障注入均被拒绝。克隆和三个上游工作树干净。

## 工作者提案

c3 M-02 O1 返修，产品检查点 be79d5e，实际约 21 分钟，含干净检出 G 17 分 07 秒。M-02 标待审，请独立复验 CE-C2-01。无对主 agent 提问，无复评或换量提案。

1. 先用验收者保留的 Rebind.java 重现两次 5 个旧身份命中。在所有已安装字段的脱窗换绑分支显式赋回 ID 后再重置，原探针复跑结果为 0、0。新增本机 JVM 检查直接运行固定 Android 15 View 源码的四个方法与本仓 bind，核验启用和关闭提示的五控件重复换绑。三组各 5 个系统身份，两两不交，累计 15，旧 ID 查找无命中。保留 WindowTest.windows 设备断言，增加普通编辑和重排同一对象 ID 不变的设备断言。见[同类范围与排除依据](evidence/cycle-3/run.md#同类范围)、[先红后绿及再次换绑的反例](evidence/cycle-3/rebind.txt)。
2. 干净克隆中 K1、K2、G、两套独立接入和配置检查按本机分级通过。三后端各 120 项，iOS 五组 XCTest、六套 C11、Android 三组引用检查、27 个设备测试实编、336 项故障注入均符合预期。见[本圈实测](evidence/cycle-3/run.md)。本机未执行 Android 设备、真实建议、选择器与端到端，继续按 [Q-10 清单](run.md#q-10-追验)追验。

按实际平台绑定和本机工程证据提报验证码接入端数 2。若独立验收接受，建议本圈执行最终核验，复核 CE-C2-01、R-04/05、K1、K2、G 和编号 1–4。预计验收 20 分钟。

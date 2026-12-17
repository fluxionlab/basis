# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | R-02、D-05、D-10（C11 wake 线程安全与热重连交接） | 1) R-02 声称已实测 <pthread.h>+<stdatomic.h> 编译运行通过并标已退休，但 evidence/d0/baseline.txt 无任何实验输出，且未覆盖 scripts/test-ui-native.sh 与 scripts/build-ui-root.sh 仅链接 -lm 在 Linux glibc -std=c11 下是否需 -pthread 以及 iOS SDK 编译验证（关键技术主张验证不真实）；2) D-05 规定 basis_ui_request_frame 在 pthread_mutex_t 锁内直接调用外部 wake(context, instance) 回调（含 Android JNI AttachCurrentThread/NewLocalRef/CallVoidMethod），存在回调重入自死锁与 JNI 锁序死锁风险；3) D-05 与 D-10 未规定配置变更热重连期间 oldHost.detachForReconnect() -> newHost 接管同一 instanceId 的 wake 注销/重注册及防误注销所有权校验。后果：跨里程碑同步原语/ABI 返工（重做 M-01 stub.c 及双端宿主接线）或热重连期间旧宿主空指针/死锁。 | closed | d1: 已修订 D-05/D-10/R-02：改为 pthread_mutex+pthread_cond+in_flight 无锁外调架构、增加 expected_context 所有权校验与热重连精确交接时序、统一在 test-ui-native.sh/build-ui-root.sh 增加 -pthread，并补跑 macOS 4线程原型与双 iOS SDK 严格编译实测落盘于 evidence/d1/experiments.txt |
| N-01 | d0 | note | D-10（BasisUIActivity.onDestroy 与 BasisUIHost.rootContainer） | Android ActivityScenario.recreate() 在 Manifest 声明全量 configChanges 时建议同时核对 onRetainNonConfigurationInstance() 实际保留标记（不仅依赖 isChangingConfigurations()），并在 BasisUIHost 中将 final 字段 rootContainer 改为可变以支持 detachForReconnect() 清空引用。 | note | |
| N-02 | d0 | note | D-05（bridge_ui.c 跨线程 JNI 局部引用计数与异常清理） | platforms/android_ui/bridge_ui.c 第 57 行 g_live_local_refs 为非原子 static int32_t，后台线程 android_wake_cb 需避免非原子读写该计数器（或改为原子），并在 CallVoidMethod 后检查清理异常与按需 DetachCurrentThread。 | note | |
| N-03 | d0 | note | R-03（src/ui 控制器普查与 physical_equal 证据归档） | 独立评审已亲自 grep src/ 证实 src/ui/ 仅含 CanvasController/NavController/BottomSheetController 三类控制器且 physical_equal 在 src/app/ 广泛使用；建议下轮顺手将命令输出归档至 evidence/ 便于审计。 | note | |
| B-02 | d0 | blocking | M-01、M-02、M-03（验收命令与进度量口径） | 1) M-01 声明覆盖并闭合 REQ-01/REQ-02（进度量 11 -> 7），但 M-01 验收命令未包含 REQ-01 必达的 scripts/test-host-failures.sh 及 REQ-02 必达的 scripts/test-ios.sh（WindowGestureTests.m 编译与选择器/运行验证），反而将 R-05 推迟至 M-02，导致 M-01 未编译验证 WindowGestureTests.m 亦未验证故障注入钩子却宣称闭合，违反竖切与 REQ-01/02 验收口径并引发跨里程碑返工；2) M-02/M-03 进度量口径自相矛盾：M-02 写预期 7 -> 1 又紧接着声明 REQ-07..10 待 M-03 远端 API 35 模拟器确认（且 REQ-04/05 的 Android 真机测试同样待 M-03 确认），M-03 又写 1 -> 0 或 5 -> 0，缺乏唯一可二元复算的计数规则。后果：与 Task 编号要求验收口径冲突且验收者无法唯一判定进度量。 | closed | d1: 已修订 M-01/M-02/M-03 与进度量：M-01 验收命令补齐 scripts/test-host-failures.sh 与 Phase 1 scripts/test-ios.sh (article/windowed) 并于 M-01 退休 R-05；改用 15 项二元门禁表 remaining-gates(down): 15 (15->10->8->6->0) 消除跨里程碑口径歧义 |
| B-03 | d0 | blocking | 契约:K-01、K-02、K-03（A 类契约命令清单与切片单位成本） | A 类验收契约要求列出具体可执行命令清单及预期结果。K-01 结束依据写『以下全部命令退出码 0』但正文未列出具体命令清单（缺 ensure-deps.sh 自愈对照命令、WindowGestureTests.m 选择器集合比对命令与 test-host-failures.sh/test-ios.sh 命令）；K-02 与 K-03 同样仅用概略名替代可执行命令清单与预期输出断言；此外 K-02/K-03 切片未单独标出各项测得单位成本（K-02 缺本地 test-ios-ui.sh 实测耗时或显式假设/风险说明）。后果：违反评审条件 2、3（契约字段与命令清单不全），验收者缺少唯一权威命令清单。 | closed | d1: 已修订 K-01/K-02/K-03 与第7节：为三份 A 类契约补全逐条可执行命令清单与预期输出断言；拆分各项实测单位成本并补跑本地 test-ios-ui.sh 实测耗时 60s 落盘于 evidence/d1/experiments.txt；d1: K-02/K-03与单位成本已闭合，但K-01第4、5条命令及同类引用(第2节REQ-02、R-05、G-02、M-01)不成立：1) scripts/test-ios.sh第35-38、98-99行对windowed仅做xcodebuild build不跑任何XCTest，testInertialScroll仅在root==3(build-button-root.sh editor replay && test-ios.sh _build/hosts/editor/button_native.c 3，见test-ios.sh第42-48行与test-native-hosts.sh第37-38、97行)执行，导致REQ-02的testInertialScroll在M-01根本未执行；2) scripts/test-host-failures.sh第46、153-163、181-248、350-374、495-835行硬依赖_build/hosts/{editor,article,canvas,windowed}下产物，在干净克隆中无法独立于bash scripts/test-native-hosts.sh(或bash scripts/ci.sh)运行，会导致M-01干净克隆验收直接崩溃。须统一修正K-01第4/5条与同类引用(建议改为先运行bash scripts/test-native-hosts.sh覆盖editor root=3/article/canvas并生成_build/hosts产物，再运行bash scripts/test-host-failures.sh，或直接以bash scripts/ci.sh覆盖，并同步核对M-01估算耗时)；d2: d2 已全面修正 K-01 命令 4/5 与全文档同类引用（第 2 节 REQ-02、R-05、G-02、M-01）：将 testInertialScroll 目标改为 scripts/build-button-root.sh editor replay + scripts/test-ios.sh ... 3（并加 prepare-journeys.sh），将干净克隆下 test-host-failures.sh 验证改为自包含的 bash scripts/ci.sh（先产出 _build/hosts/* 再跑故障注入） |
| N-04 | d1 | note | 契约:K-01第6条（ensure-deps.sh临时目录自愈夹具） | 临时目录验证 ensure-deps.sh 自愈时，若目标临时目录位于随机路径且缺少同级 delta/layout/locus 目录，scripts/ensure-deps.sh 第 30–49 行无法定位候选检出目录；建议夹具在同一临时父目录下同时构造 fake/_build/delta 与真实同级 delta/layout/locus（含 moon.mod）或基于工作区路径测试，保证任意干净克隆均可复现。 | note | |


## d0 · 独立评审结论（首次立项）

- **结论**：`需要修订`（`design-round` 已更新为 `1/3`）
- **四条件逐项核对**：
  1. **无未反驳阻塞问题**：未通过（存在 `B-01`、`B-02`、`B-03` 共 3 项 `open` 阻塞问题）。
  2. **契约齐全且与价值判断一致**：未通过（`B-03`：`K-01`/`K-02`/`K-03` 缺少 A 类契约必需的具体可执行命令清单与预期输出断言；残余容忍与 Task 一致）。
  3. **真实切片计数、单位成本与估算**：未通过（`B-03`：`K-02`/`K-03` 单位成本拆分与 iOS Simulator 门禁耗时假设未厘清；`B-02`：`M-01/02/03` 进度量口径矛盾）。
  4. **风险消除方式、立项期义务退休与首个里程碑竖切**：未通过（`B-01`：`R-02` 缺落盘实验输出且未覆盖 Linux `-pthread`/iOS SDK 验证；`B-02`：`M-01` 未对 `REQ-01`/`REQ-02` 做真实验收即宣称闭合）。
- **已亲自核实的成立项**（无新证据不重开）：`D-01`（`test-moon.sh` `--outline` 保留与 `--no-parallelize`）、`D-02`（`WindowGestureTests.m` 方法选择器白名单约束与修复边界）、`D-03`（`ensure-deps.sh` 自愈 `_build` 软链且不动真实目录）、`D-04`（双端 `dispatchCanvasPointer` 接入自动刷新）、`D-06`（三类控制器重复绑定与 `on_cleanup` `physical_equal` 守卫）、`D-07`（Manifest 自适应深浅色无 ActionBar 主题与 API 30–33 返回回退）、`D-08`（`setDecorFitsSystemWindows(false)` + `SOFT_INPUT_ADJUST_NOTHING`）、`D-09`（`BottomSheetNodeView` `onInterceptTouchEvent` + `touchSlop`/速度判定与轻点零虚假事务）。
- **下一步**：主 agent 进入「再设计」（先执行 `snapshot design-d0`），逐项修或驳 `B-01`、`B-02`、`B-03` 后再次发起首次立项独立评审。

## d1 · 独立评审结论（首次立项）

- **结论**：`需要修订`（`design-round` 已更新为 `2/3`）
- **上一轮 `open` 项核验结果**：
  - `B-01`：**关闭成立**（`D-05` 已改为 `pthread_mutex_t` + `pthread_cond_t` + `in_flight` 无锁外调架构、增加 `expected_context` 所有权校验与 `unregister_wake_all`，并在 `test-ui-native.sh`/`build-ui-root.sh` 统一加 `-pthread`；`D-10` 补齐了热重连 4 步精确交接时序且与 `BasisUIHostInstrumentedTest.reconnectInstanceExtAndDynamicScaleSync` 一致；`R-02` 补齐 macOS 4 线程原型 `R02_WAKE_PROTO wakes=400 after_unreg=0` 与双 iOS SDK 严格编译 `OK` 证据落盘于 `evidence/d1/experiments.txt`）。
  - `B-02`：**关闭成立**（进度量已改为 15 项无歧义二元门禁 `remaining-gates(down): 15` (`15->10->8->6->0`)，`R-05` 已移入 `M-01`）。
  - `B-03`：**改回 `open`**（`K-02`、`K-03` 与分项单位成本/iOS Simulator `60s` 实测已闭合，但 `K-01` 第 4、5 条命令及第 2 节 `REQ-02`、`R-05`、`G-02`、`M-01` 同类引用在真实脚本上不成立：1. `scripts/test-ios.sh` 第 35–38、98–99 行对 `windowed` 仅执行 `xcodebuild build`，不运行任何 XCTest，`testInertialScroll` 仅在 `root == 3` 即 `bash scripts/build-button-root.sh editor replay && bash scripts/test-ios.sh _build/hosts/editor/button_native.c 3` 时执行；2. `scripts/test-host-failures.sh` 第 46、153–163、181–248、350–374、495–835 行硬依赖 `_build/hosts/{editor,article,canvas,windowed}` 下产物，在干净克隆中无法独立于 `bash scripts/test-native-hosts.sh` 或 `bash scripts/ci.sh` 运行）。
- **四条件逐项核对**：
  1. **无未反驳阻塞问题**：未通过（仅剩 `B-03` 1 项 `open`）。
  2. **契约齐全且与价值判断一致**：未通过（`B-03`：`K-01` 第 4 条未覆盖 `testInertialScroll` 执行且第 5 条在干净克隆中缺少前置产物不可执行；`K-02`/`K-03` 与残余容忍均已满足）。
  3. **真实切片计数、单位成本与估算**：通过（`K-01`/`K-02`/`K-03` 切片计数、实测单位成本与硬预算均已拆分明确；修正 `K-01` 第 4/5 条后须顺带核对 `M-01` 估算耗时与 `test-native-hosts.sh`/`ci.sh` 实际成本一致）。
  4. **风险消除方式、立项期义务退休与首个里程碑竖切**：通过（`R-01..R-03` 立项期义务均已实测退休，`R-04`/`R-05` 消除方式明确，首里程碑为端到端竖切）。
- **已亲自核实的成立项**（无新证据不重开）：全部 10 项决定 `D-01..D-10`、风险 `R-01..R-04`、契约 `K-02` 与 `K-03`、以及 15 项二元门禁进度量 `remaining-gates(down)`。
- **下一步**：主 agent 先执行 `snapshot design-d2` 进入「再设计」，统一修正 `K-01` 第 4、5 条命令及第 2 节 `REQ-02`、`R-05`、`G-02`、`M-01` 的同类引用（使用 `bash scripts/test-native-hosts.sh` + `bash scripts/test-host-failures.sh` 或 `bash scripts/ci.sh` 确保真实执行 `editor` `root=3` 的 `testInertialScroll` 与 `article` 的 `testArticleEdge` 并在干净克隆中生成 `test-host-failures.sh` 所需的 `_build/hosts/*` 产物），关闭 `B-03` 后再次派发首次立项独立评审。


## d2 · 独立评审结论（首次立项）

- **结论**：`通过`（`status` 已更新为 `实现中`，`next-step` 已更新为 `M-01-S1`）
- **上一轮 `open` 项核验结果**：
  - `B-03`：**关闭成立**。经 `diff design-d2` 并亲自核对 `scripts/test-ios.sh`（第 35–48、98–146 行）、`scripts/prepare-journeys.sh`、`scripts/build-button-root.sh`、`scripts/test-native-hosts.sh`、`scripts/ci.sh`（第 80–89 行）与 `platforms/ios/WindowGestureTests.m`（第 52–169 行）：
    1. `K-01` 第 4 条已修正为 `bash scripts/prepare-journeys.sh && bash scripts/build-button-root.sh article && bash scripts/test-ios.sh _build/hosts/article/button_native.c article`（编译执行 `testArticleEdge`）与 `bash scripts/build-button-root.sh editor replay && bash scripts/test-ios.sh _build/hosts/editor/button_native.c 3`（编译执行 `testInertialScroll`），且全文档同类引用（第 2 节 `REQ-02`、`R-05`、`G-02`、`M-01` 验收命令与 `M-01-S1`）已全部同步更新，无残留过时引用。
    2. `K-01` 第 5 条已修正为干净克隆自包含的 `bash scripts/ci.sh`（先执行 `scripts/test-native-hosts.sh` 生成 `_build/hosts/{editor,article,canvas,windowed}` 与全量宿主测试，再执行 `scripts/test-host-failures.sh`），`M-01` 估算耗时同步校核为与第 7 节一致的 `4–6 min`。
    3. `K-01` 第 6 条已顺带采纳 `N-04`（同级含有效上游检出的临时目录夹具）。
- **四条件逐项核对**：
  1. **无未反驳阻塞问题**：通过（`B-01`、`B-02`、`B-03` 全部关闭成立，无新阻塞项）。
  2. **契约齐全且与价值判断一致**：通过（`K-01`/`K-02`/`K-03` 对应三条核心目标，字段齐全，命令清单与预期输出可二元复核，残余容忍均为 `0` 与 Task 一致，`REQ-01..REQ-11` 全部有明确确立方式）。
  3. **真实切片计数、单位成本与估算**：通过（`K-01`/`K-02`/`K-03` 切片计数与实测单位成本齐全，未本地直跑的远端 Android API 35 CI 明确记为风险 `R-04` 与经验假设，`C = 5` 与硬预算分列）。
  4. **风险消除方式、立项期义务退休与首个里程碑竖切**：通过（`R-01`–`R-03` 已在立项期实测退休，`R-04`/`R-05` 消除方式明确，`M-01` 为端到端竖切片）。
- **下一步**：进入实现阶段，派发工作者执行 `M-01-S1`（详见验收记录「下一步要达成的结果」）。

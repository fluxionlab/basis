# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | R-02、D-05、D-10（C11 wake 线程安全与热重连交接） | 1) R-02 声称已实测 <pthread.h>+<stdatomic.h> 编译运行通过并标已退休，但 evidence/d0/baseline.txt 无任何实验输出，且未覆盖 scripts/test-ui-native.sh 与 scripts/build-ui-root.sh 仅链接 -lm 在 Linux glibc -std=c11 下是否需 -pthread 以及 iOS SDK 编译验证（关键技术主张验证不真实）；2) D-05 规定 basis_ui_request_frame 在 pthread_mutex_t 锁内直接调用外部 wake(context, instance) 回调（含 Android JNI AttachCurrentThread/NewLocalRef/CallVoidMethod），存在回调重入自死锁与 JNI 锁序死锁风险；3) D-05 与 D-10 未规定配置变更热重连期间 oldHost.detachForReconnect() -> newHost 接管同一 instanceId 的 wake 注销/重注册及防误注销所有权校验。后果：跨里程碑同步原语/ABI 返工（重做 M-01 stub.c 及双端宿主接线）或热重连期间旧宿主空指针/死锁。 | open | |
| N-01 | d0 | note | D-10（BasisUIActivity.onDestroy 与 BasisUIHost.rootContainer） | Android ActivityScenario.recreate() 在 Manifest 声明全量 configChanges 时建议同时核对 onRetainNonConfigurationInstance() 实际保留标记（不仅依赖 isChangingConfigurations()），并在 BasisUIHost 中将 final 字段 rootContainer 改为可变以支持 detachForReconnect() 清空引用。 | note | |
| N-02 | d0 | note | D-05（bridge_ui.c 跨线程 JNI 局部引用计数与异常清理） | platforms/android_ui/bridge_ui.c 第 57 行 g_live_local_refs 为非原子 static int32_t，后台线程 android_wake_cb 需避免非原子读写该计数器（或改为原子），并在 CallVoidMethod 后检查清理异常与按需 DetachCurrentThread。 | note | |
| N-03 | d0 | note | R-03（src/ui 控制器普查与 physical_equal 证据归档） | 独立评审已亲自 grep src/ 证实 src/ui/ 仅含 CanvasController/NavController/BottomSheetController 三类控制器且 physical_equal 在 src/app/ 广泛使用；建议下轮顺手将命令输出归档至 evidence/ 便于审计。 | note | |
| B-02 | d0 | blocking | M-01、M-02、M-03（验收命令与进度量口径） | 1) M-01 声明覆盖并闭合 REQ-01/REQ-02（进度量 11 -> 7），但 M-01 验收命令未包含 REQ-01 必达的 scripts/test-host-failures.sh 及 REQ-02 必达的 scripts/test-ios.sh（WindowGestureTests.m 编译与选择器/运行验证），反而将 R-05 推迟至 M-02，导致 M-01 未编译验证 WindowGestureTests.m 亦未验证故障注入钩子却宣称闭合，违反竖切与 REQ-01/02 验收口径并引发跨里程碑返工；2) M-02/M-03 进度量口径自相矛盾：M-02 写预期 7 -> 1 又紧接着声明 REQ-07..10 待 M-03 远端 API 35 模拟器确认（且 REQ-04/05 的 Android 真机测试同样待 M-03 确认），M-03 又写 1 -> 0 或 5 -> 0，缺乏唯一可二元复算的计数规则。后果：与 Task 编号要求验收口径冲突且验收者无法唯一判定进度量。 | open | |
| B-03 | d0 | blocking | 契约:K-01、K-02、K-03（A 类契约命令清单与切片单位成本） | A 类验收契约要求列出具体可执行命令清单及预期结果。K-01 结束依据写『以下全部命令退出码 0』但正文未列出具体命令清单（缺 ensure-deps.sh 自愈对照命令、WindowGestureTests.m 选择器集合比对命令与 test-host-failures.sh/test-ios.sh 命令）；K-02 与 K-03 同样仅用概略名替代可执行命令清单与预期输出断言；此外 K-02/K-03 切片未单独标出各项测得单位成本（K-02 缺本地 test-ios-ui.sh 实测耗时或显式假设/风险说明）。后果：违反评审条件 2、3（契约字段与命令清单不全），验收者缺少唯一权威命令清单。 | open | |


## d0 · 独立评审结论（首次立项）

- **结论**：`需要修订`（`design-round` 已更新为 `1/3`）
- **四条件逐项核对**：
  1. **无未反驳阻塞问题**：未通过（存在 `B-01`、`B-02`、`B-03` 共 3 项 `open` 阻塞问题）。
  2. **契约齐全且与价值判断一致**：未通过（`B-03`：`K-01`/`K-02`/`K-03` 缺少 A 类契约必需的具体可执行命令清单与预期输出断言；残余容忍与 Task 一致）。
  3. **真实切片计数、单位成本与估算**：未通过（`B-03`：`K-02`/`K-03` 单位成本拆分与 iOS Simulator 门禁耗时假设未厘清；`B-02`：`M-01/02/03` 进度量口径矛盾）。
  4. **风险消除方式、立项期义务退休与首个里程碑竖切**：未通过（`B-01`：`R-02` 缺落盘实验输出且未覆盖 Linux `-pthread`/iOS SDK 验证；`B-02`：`M-01` 未对 `REQ-01`/`REQ-02` 做真实验收即宣称闭合）。
- **已亲自核实的成立项**（无新证据不重开）：`D-01`（`test-moon.sh` `--outline` 保留与 `--no-parallelize`）、`D-02`（`WindowGestureTests.m` 方法选择器白名单约束与修复边界）、`D-03`（`ensure-deps.sh` 自愈 `_build` 软链且不动真实目录）、`D-04`（双端 `dispatchCanvasPointer` 接入自动刷新）、`D-06`（三类控制器重复绑定与 `on_cleanup` `physical_equal` 守卫）、`D-07`（Manifest 自适应深浅色无 ActionBar 主题与 API 30–33 返回回退）、`D-08`（`setDecorFitsSystemWindows(false)` + `SOFT_INPUT_ADJUST_NOTHING`）、`D-09`（`BottomSheetNodeView` `onInterceptTouchEvent` + `touchSlop`/速度判定与轻点零虚假事务）。
- **下一步**：主 agent 进入「再设计」（先执行 `snapshot design-d0`），逐项修或驳 `B-01`、`B-02`、`B-03` 后再次发起首次立项独立评审。

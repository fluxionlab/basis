# 验收记录：`mobile-interactive-wake-back-and-ci`

## 未闭合缺陷

无（c4 对 `M-03` / `M-03-S1` 及最终合入的 `origin/main` 提交 `9252c0addedbe3ffea3d20ee3d296fc60f5e2c8e` 完成独立终验，全部 15 项门禁 `G-01..G-15`、三份契约 `K-01..K-03`、全部 11 项编号要求 `REQ-01..REQ-11` 与 5 项风险 `R-01..R-05` 均已通过/退休，零阻塞实现缺陷与验证缺口；`remaining-gates(down)` 归零至 `0`，`M-03` 标记 `已完成`，`milestones: 3/3`，`risks: 5/5`，状态头置为 `status: 已完成`）。

## 根因与范围

- **c4 独立终验汇总（`M-03` / 最终核验）**：
  1. **远端 PR `#7`、合入状态与 GitHub Actions 三平台原始日志独立核验（闭合 `G-10`–`G-14`，退休 `R-04`）**：
     - 直接查询 `gh pr view 7`、`gh pr checks 7` 与 `gh run view 50041524860` 并下载全部三项作业原始日志解析：
       - PR `#7`（`https://github.com/fluxionlab/basis/pull/7`）状态 `MERGED`、`isDraft=false`、`headRefOid=48c7350d611f92b5e043d2c5c1e86dfe250ee01c`、`mergeCommit=9252c0addedbe3ffea3d20ee3d296fc60f5e2c8e`（`mergedAt=2026-12-17T12:51:34Z`）；本地与远端 `mobile-interactive-wake-back-and-ci` 分支均保留于 `48c7350d611f92b5e043d2c5c1e86dfe250ee01c`，`git merge-base --is-ancestor mobile-interactive-wake-back-and-ci origin/main` 返回 `0`，且 `origin/main^{tree} == 48c7350^{tree}`（无额外未审计改动）。
       - `check (ubuntu-24.04, true)`（Job `154264629913`，Android API 35 模拟器 `BASIS_ANDROID=required bash scripts/ci.sh`）：`SUCCESS`，编译并发现全部 `29/29` 项仪器测试（精确包含 `canvasTouchAutoFlushRedrawsWithoutManualTick`、`asyncWakeCoalescesConcurrentThreadsAndSafeAfterDisposeAndReconnect`、`realSystemBackPopsNavStackAndDismissesSheetWithoutFinishingActivity`、`edgeToEdgeAndSoftInputAdjustNothingPreventDoubleInsets`、`bottomSheetInterceptsChildDragDismissesAndTapBlankEmitsNoSpuriousTx`、`activityConfigChangeRecreatePreservesStateViaReconnectInstanceExt`），输出 `Android UI host verification passed: abis=2 moonbit_init=1 unit_tests=6 android_tests=29 golden_reconciled=3 failed=0 unknown=0`、`BASIS_UI_ANDROID_ENDURANCE rounds=200 normal=100 abrupt=100 jni_leaks=0 elapsed_ms=21663 clean=1`、C11 与 Android 三套黄金（15/18/19 步）均 `exact_match=1 failed=0 unknown=0`、`==> All basis CI gates passed.`。
       - `check (ubuntu-latest)`（Job `154264629422`）：`SUCCESS`，`MoonBit discovery passed=197/195/195 failed=0 unknown=0`、`UI facade qualification passed: mutations_rejected=17`、`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=7`、C11 Release & ASan/UBSan 200 轮 `clean=1`、`UI JNI verified: methods=40 callbacks=5`、`==> All basis CI gates passed.`。
       - `check (macos-latest)`（Job `154264629954`）：`SUCCESS`，`MoonBit discovery passed=197/195/195`、Phase 1 `WindowGestureTests/testInertialScroll`、`testArticleEdge`、`testChartGestures` 均 `Passed`、Phase 2 `iOS UI host verification passed: sdks=2 moonbit_init=1 tests=25 golden_reconciled=3 failed=0 unknown=0`、`BASIS_UI_IOS_ENDURANCE rounds=200 normal=100 abrupt=100 weak_remaining=0 clean=1`、三套黄金 `exact_match=1`、`==> All basis CI gates passed.`。
     - 证据：`evidence/cycle-4/acceptor_remote_ci_audit.txt`。
  2. **`origin/main` 独立干净克隆全量终验（闭合 `G-15` / 全部 `K-01..K-03` 终验）**：
     - 直接从远端 `origin` 克隆 `main` 分支至临时干净目录 `/tmp/basis-accept-c4-2604`（核验 `HEAD=9252c0addedbe3ffea3d20ee3d296fc60f5e2c8e`），执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh && bash scripts/ci.sh`：耗时 `1090s`（`18m10s`），退出码 `0`，完整通过全部 7/7 门禁（`UI facade check & qualification passed` `17/17` 变异全拒、`MoonBit discovery passed=197/195/195`、Phase 1 `WindowGestureTests` 全部 `Passed`、`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=7`、C11 Release & ASan/UBSan 200 轮 `clean=1`、`UI JNI verified: methods=40 callbacks=5`、iOS 双 SDK 编译与 `tests=25` `weak_remaining=0 clean=1`、三套黄金 `exact_match=1`、故障注入全绿、`==> All basis CI gates passed.`），且在干净克隆复跑 `bash scripts/update-mbti.sh && git diff --exit-code` 零接口漂移。证据：`evidence/cycle-4/acceptor_origin_main_clean_clone.txt`。
     - 独立在 `origin/main` 代码上复验 `K-01` #1（`scripts/test-moon.sh` 保留顶格 `--outline` 与 `--no-parallelize`）、`K-01` #3（`WindowGestureTests.m` 严格 4 选择器不变）、`K-01` #6（`ensure-deps.sh` 指向 `*/_build/*` 软链自愈且真实目录不变：`K01_6_ENSURE_DEPS_HEAL_PASS`）。
  3. **对抗性源码审计与红线核对**：
     - 逐项审查 `origin/main` 上新增的 6 项 Android 仪器测试与 `BasisUIActivity`/`BasisUIViews`/`AndroidManifest.xml`/`res/values{,-night}/styles.xml`：确认画布触控测试具备 `autoFlush=false` 负向对照与无手动 `tickInstance` 真 `MotionEvent` 正向像素断言；`wake` 测试覆盖 4 线程×50 并发严格合并为 `1` 次 `flush`、空闲 150ms 零 60Hz 轮询、热重连所有权保护及销毁后安全返回 `0`；系统返回测试通过真实 `sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)` 依次关抽屉、出栈与栈底放行并核验 API 30–33 `handleLegacyBackPressed()` 与 Manifest `configChanges`/`Theme.BasisUI`；Edge-to-Edge 测试核验 `SOFT_INPUT_ADJUST_NOTHING`、零 padding 叠加与 `SA:24/18`/`KB:160` 单次透传；`BottomSheet` 测试覆盖空白轻点零事务、子按钮点击、子按钮起手长拖/快滑关闭与慢短拖取消；`ActivityScenario.recreate()` 测试覆盖 `instanceId` 保留、`STAT_RECONNECT_COUNT=1`、状态保留、重建后点击与异步 `wake` 正常及真退出 `jni_leaks=0`。
     - 范围红线：`git diff --name-status 0673b88...origin/main` 共 37 个授权文件，`PHASE1_LOCKED_VIOLATIONS=0`；`.deps/{delta,layout,locus}` 工作树均干净（`clean=YES`）；硬预算已用量 `0 美元`。

## 下一步要达成的结果

无（全部里程碑 `M-01..M-03` 均已独立验收 `已完成`，全部风险 `R-01..R-05` 均已 `已退休`，全部 15 项门禁 `G-01..G-15` 已归零通过；交主 agent 按「运行记录」补充终态总结并按任务特定说明完成文档终态同步与队列接力）。

## 门禁

- **当前应红 / 待实测闭环**：无（全部门禁已闭合，`remaining-gates(down) = 0`）。
- **已终验全绿（`origin/main` `9252c0addedbe3ffea3d20ee3d296fc60f5e2c8e` + 远端 Run `50041524860`）**：
  - `K-01`（`G-01`–`G-03`）、`K-02`（`G-04`–`G-08`、`G-10`）、`K-03`（`G-09`、`G-11`–`G-15`）全部通过
  - 远端三平台 CI（`ubuntu-latest`、`ubuntu-24.04` API 35 模拟器、`macos-latest`）全绿
  - `origin/main` 独立干净克隆 `bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿（`1090s`，退出码 `0`）
  - 四宿主三套黄金轨迹（`spine_v1`、`list_editor_v1`、`nav_canvas_v1`）100% 逐字节 `exact_match=1`
  - Phase 1 锁定文件 `0` 越界，`.deps/{delta,layout,locus}` 工作树均干净

## 工作者提案

（任务已终验完成，无后续提案。）

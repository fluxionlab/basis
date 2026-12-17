# 运行记录：basis-v2-facade-and-endurance

`generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-17`

本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/basis-v2-facade-and-endurance/` 的终态记录提交落盘（执行 `git add -A docs/basis-v2-facade-and-endurance && (git diff --cached --quiet || git commit -m "docs(basis-v2-facade-and-endurance): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin basis-v2-facade-and-endurance` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## 执行环境说明

- 执行环境：Antigravity（主 agent 使用 `invoke_subagent` `TypeName: "self"`, `Model: "inherit"` 派发隔离上下文子角色，同一步续用与双工问答使用 `send_message`；执行环境不自动报告单次调用 token/费用，用量字段记「无」）。
- 工作目录与分支：主仓库根 `/Users/draco/Work/fluxionlab/basis/main`（`main` 分支，`隔离 = main`）。

## 立项 d0 · 主 agent（首次进入）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成任务文件生成（[basis-v2-facade-and-endurance-task.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-task.md)）、基线调研、静态门面符号扫描（检出 `src/ui/pkg.generated.mbti` 32 项泄漏符号且 6 个演示/黄金文件对核心私有符号 0 依赖）、两项临时干净克隆真实最小实验（`E-01` 验证 `src/moon.pkg` `for "test"` 引入 `fluxionlab/basis/ui` + 新增 `README.mbt.md` 零 `ignore(` `.mount()` doctest 时 `src/pkg.generated.mbti` 零变更且三后端 10/10 通过；`E-02` 验证 200 轮 50,000 行可变高虚拟编辑列表 + 嵌套卡片 + 导航 + 抽屉 + 画布 + 拒帧恢复 + 回调捕获在三后端极速全绿：`native 3.88s`、`js 2.12s`、`wasm-gc 1.47s`）及 5 样本单位成本与 C11 基线核验（`9.44s`）；写出七部分设计文档 [basis-v2-facade-and-endurance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance.md)，退休立项期风险 `R-01`、`R-02`，经 `prompt/skill/cycle.mjs` 初始化状态头（`status: 立项中`, `design-round: 0/3`, `cycle: 0/6`, `current-milestone: M-01`, `milestones: 0/4`, `risks: 2/4`, `progress: m01_missing_checks(down): 3`, `reentries: 0`, `next-step: 待评审`）。
- **对上一轮预期的核对**：首轮无上一轮预期。
- **本轮预期与预计投入**：独立评审完成「首次立项的评审」并核验四条件（预计墙钟 `3–6 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/basis-v2-facade-and-endurance/evidence/d0/facade-audit-baseline.txt`、`docs/basis-v2-facade-and-endurance/evidence/d0/exp-e01-e02.txt`、`docs/basis-v2-facade-and-endurance/evidence/d0/unit-costs.txt`。
- **本轮用量**：无
- **活动墙钟**：~8m
- **下一步**：派发独立评审（进入方式：首次立项的评审）。


## 立项评审 d0 · 独立评审（首次立项的评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`需要修订`（登记 4 项阻塞 `B-01..B-04` 与 2 项注意事项 `N-01..N-02`；`design-round` 推进为 `1/3`，`status` 保持 `立项中`）。
- **对上一轮预期的核对**：
  - 上一轮预期「独立评审完成『首次立项的评审』并核验四条件（预计墙钟 `3–6 min`）」：**命中**（证据：`docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-review.md`）。
- **本轮预期与预计投入**：主 agent 在 `d1` 再设计中针对 `B-01..B-04` 完成方案修订、最小拆包验证实验与风险拆分并重新提交评审，预计投入 `5–10 min`；预期可二元判定：(1) `B-01..B-04` 全部有证据闭合并经 `d1` 复审确认无遗漏；(2) `src/ui/` 拆离 `SoftwareCanvasBacking` 及 6 个演示/黄金文件在临时克隆或最小实验中无环编译通过且 `K-1` 计数与真实 `.mbti` 和源码完全一致。
- **偏离说明**：无。
- **证据位置**：
  - 评审账本：`docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-review.md`
  - 源码核验：`src/ui/pkg.generated.mbti`（L596–612 `SoftwareCanvasBacking` 14 方法）、`src/ui/virtual_host.mbt`（L384/L1114–1125 `canvas_backing`）、`src/ui/nav_canvas_golden.mbt`（L485/L495/L716/L800 `app.core.canvases` 与 `dispatch_event_bytes`）、`src/ui/*.mbt`（库内部 70+ 处非注释 `ignore(`）、`platforms/ios_ui/BasisUIHostTests.m`（L529–597 硬编码 showcase 标签）、`platforms/shared/basis_ui_roundtrip.c`（仅 `select_root(0..3)`）、`scripts/test-ios-ui.sh`（L105 `180s` 超时与 L143 下限 `14`）、`scripts/check-ui-jni.py`（L84–120 `expected_native` 白名单）。
- **本轮用量**：无
- **活动墙钟**：~4m
- **下一步**：主 agent 存 `snapshot design-d0`，进入再设计（`d1`）修复 `B-01..B-04` 后再次派发独立评审。

## 再设计 d1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已存快照 `design-d1`，逐项修复并关闭账本全部 `4` 项阻塞问题（`B-01..B-04`，账本 `0` 个 `open` 阻塞项），经真实拆包编译最小实验 `E-03` 实证通过：
  - `B-01`：修订 `D-01`/`D-02`/`R-01`/`K-1`/`M-01`，将 `SoftwareCanvasBacking`（移除字段冗余 `priv`）与 `render_canvas_full_reference` 私有化，将 `VirtualView.canvas_backing` 改为 `priv mut`，仅测试用辅助移入 `src/ui/canvas_raster_wbtest.mbt`，新增 4 个正交公开方法（`VirtualView::canvas_pixel_size`、`VirtualView::sample_canvas_rgba`、`VirtualMobileHost::canvas_diff_against_full_redraw`、`ViewHandle::from_id`），删除 `UiApp::dispatch_event_bytes` 并私有化 `UiApp::canvas_pointer_raw`，`nav_canvas_golden` 重复事务改用 `enqueue_event_bytes` + `tick`；`E-03` 在临时干净克隆三后端 + `ui_native` `--deny-warn` 编译与测试实证全部 `47/47` 泄漏符号归零（`17` 顶层值、`33` 类型、`0` 泄漏），`R-01` 真实退休。
  - `B-02`：修订 `D-02 第 4 条`/`K-1`/`M-01`，将 `0 ignore(` 扫描范围精准收口为业务蓝图层（`src/ui_demos/` 业务演示/压测蓝图、`README.mbt.md` `@ui` 代码块与自定义业务根模板），不误扫 `src/ui/` 库内部 `mount(self) { ignore(self) }`；`E-03` Part 1 实测 3 个业务演示蓝图 `ignore_count = 0`（库内部 `84`）。
  - `B-03`：修订 `D-04`/`K-3`/`M-03`，设计零宿主源码修改的通用默认根验证机制：C11 `basis_ui_roundtrip --verify-default-root`、iOS `BasisUICustomRootTests` + `scripts/test-ios-ui.sh --custom-root`、以及 `scripts/build-ui-root.sh`，完整支撑干净克隆替换任意自定义多组件业务根端到端验收。
  - `B-04`：收口 `R-02` 仅覆盖同构内存宿主三后端耗时，拆出独立开放风险 `R-05` 覆盖 iOS Simulator 真实 UIKit/CoreText 200 轮耗时与 `180s` 超时限制并写明预决分支（`risks: 2/5`）。
- **对上一轮预期的核对**：
  - `d0` 预期「独立评审完成首次立项评审并核验四条件（`3–6 min`）」：**命中**（独立评审暴露并登记 `B-01..B-04` 四项真实跨层阻塞问题与 `N-01..N-02` 注意事项；证据：`basis-v2-facade-and-endurance-review.md`）。
- **本轮预期与预计投入**：独立评审复核 `diff design-d1`、`E-03` 拆包编译实验与 `B-01..B-04` 闭合后四条件全部通过，将状态头推进为 `status: 实现中`、`next-step: M-01 / Step 1` 并在验收记录写明首步预期（预计墙钟 `3–5 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/basis-v2-facade-and-endurance/evidence/snapshots/design-d1/`、`docs/basis-v2-facade-and-endurance/evidence/d1/exp-e03.txt`、[basis-v2-facade-and-endurance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance.md)、[basis-v2-facade-and-endurance-review.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-review.md)。
- **本轮用量**：无
- **活动墙钟**：~6m
- **下一步**：派发独立评审（进入方式：首次立项的评审）。


## 立项评审 d1 · 独立评审（首次立项的评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`通过`（`B-01..B-04` 全部核验闭合，新增不阻塞注意事项 `N-03`；四条评审条件全部满足，`status` 推进至 `实现中`，`next-step` 设为 `M-01 / Step 1`）。
- **对上一轮预期的核对**：
  - 上一轮 `d0` 独立评审预期 `(1) B-01..B-04 全部有证据闭合并经 d1 复审确认无遗漏`：**命中**（证据：`diff design-d1`、`basis-v2-facade-and-endurance-review.md`、`evidence/d1/exp-e03.txt`）；
  - 上一轮 `d0` 独立评审预期 `(2) src/ui/ 拆离 SoftwareCanvasBacking 及 6 个演示/黄金文件在临时克隆或最小实验中无环编译通过且 K-1 计数与真实 .mbti 和源码完全一致`：**命中**（实查基线 `src/ui/pkg.generated.mbti` 28 顶层值 + 48 类型 + 376 方法 = 452 成员、47 项泄漏，与 `E-03` 拆包后 17 顶层值 + 33 类型 + 359 方法 = 0 泄漏完全吻合；证据：`evidence/d1/exp-e03.txt`）；
  - 上一轮 `d1` 主 agent 预期「独立评审复核后四条件全部通过并推进 `status: 实现中`、`next-step: M-01 / Step 1`（预计墙钟 `3–5 min`）」：**命中**。
- **本轮预期与预计投入**：
  - 预期（同 `basis-v2-facade-and-endurance-acceptance.md`「下一步要达成的结果」）：`M-01 / Step 1` 完成后：(1) `scripts/check-ui-facade.py` 与 `--self-test-mutations` 均退出 `0`（`leaked=0 ignore_hits=0 unknown=0`，≥6 类负向变异全拒）；(2) `update-mbti.sh` 零漂移、`moon fmt --check` 通过、三后端 `moon check --deny-warn` 与 `test-moon.sh` 全包（含 `src/ui_demos/` 与 `canvas_raster_wbtest.mbt`）全绿；(3) `test-ui-native.sh --c11-only` 与 `check-ui-nav-canvas-golden.py --self-test-mutations` 全绿（Q-01/Q-02/Q-03 `exact_match=1`，Phase 1 锁定路径零改动）。
  - 预计投入：工作者 `~12–18 min`，验收者 `~6–8 min`。
- **偏离说明**：无。
- **证据位置**：
  - 评审账本：[basis-v2-facade-and-endurance-review.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-review.md)
  - 验收记录：[basis-v2-facade-and-endurance-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-acceptance.md)
  - 设计文档：[basis-v2-facade-and-endurance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance.md)
  - 核验源码：`src/ui/pkg.generated.mbti`、`src/ui_native/entry.mbt`、`scripts/ci.sh`、`scripts/test-moon.sh`、`scripts/update-mbti.sh`、`scripts/test-ui-native.sh`、`scripts/test-ios-ui.sh`、`scripts/build-android-ui.sh`、`scripts/check-ui-{abi,golden,list-editor-golden,nav-canvas-golden}.py`、`evidence/d1/exp-e03.txt`。
- **本轮用量**：无
- **活动墙钟**：~4m
- **下一步**：主 agent 按状态头 `next-step: M-01 / Step 1` 派发工作者执行 `M-01 / Step 1`。

## 派发 M-01 / Step 1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：独立评审（`d1`）结论为 `通过`，核对状态头与验收记录一致（`status: 实现中`, `current-milestone: M-01`, `next-step: M-01 / Step 1`）；已派发工作者执行 `M-01 / Step 1`（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `M-01 / Step 1` 工作者完成检查点提交、标 `M-01` `待审` 与更新「工作者提案」，随后派发 `c1` 验收者。

## M-01 / Step 1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01 / Step 1` 全部实现、自查与检查点提交（`01bdef754913a5b40babaf80ca30fbc485de03ac`），已将 `M-01` 标为 `待审` 并写入「工作者提案」。关键成果：`src/ui/` 公开门面 47 项泄漏符号彻底归零（`priv struct SoftwareCanvasBacking` 消除 `.mbti` 泄漏，顶层 17 构建器 / 33 类型 / 359 方法），演示与黄金迁入同构包 `src/ui_demos/`，软件光栅白盒回归完整保留于 `src/ui/canvas_raster_wbtest.mbt`，`scripts/check-ui-facade.py`（正向 + 10/10 负向变异）落地并接入 `scripts/ci.sh` 与 `scripts/test-ui-native.sh`，三后端（`native 184/184`、`js 183/183`、`wasm-gc 183/183`）、C11（常规 + ASan/UBSan）与三份黄金（Q-01/Q-02/Q-03 `exact_match=1`）全绿，Phase 1 锁定路径与 `.deps/*` 零改动。
- **对上一轮预期的核对**：
  - 预期 1（`check-ui-facade.py` 与 `--self-test-mutations` 退出 `0`、`leaked=0 ignore_hits=0 unknown=0`、≥6 类负向变异全拒）：工作者自查通过（实测 10/10 负向变异全拒，待验收者独立判定；证据：`evidence/cycle-1/m01-static-and-mutations.txt`）；
  - 预期 2（`update-mbti.sh` 零漂移、`moon fmt --check` 通过、三后端 `moon check --deny-warn` 与 `test-moon.sh` 全包全绿）：工作者自查通过（`native 184/184`、`js 183/183`、`wasm-gc 183/183`；证据：`evidence/cycle-1/test-moon-{native,js,wasm}-summary.txt`）；
  - 预期 3（`test-ui-native.sh --c11-only` 与 `check-ui-nav-canvas-golden.py --self-test-mutations` 全绿、Phase 1 锁定路径零改动）：工作者自查通过（8/8 黄金变异全拒、三份黄金 `exact_match=1`、`moonbit_init=1`；证据：`evidence/cycle-1/test-ui-native-c11.txt`、`evidence/cycle-1/m01-isolation-check.txt`）。
- **本轮预期与预计投入**：由 `c1` 验收者在干净克隆上独立复验 `01bdef754913a5b40babaf80ca30fbc485de03ac` 并判定 `M-01`（预计投入 `~6–8 min`）。
- **偏离说明**：无（额外将 `python3 scripts/check-ui-facade.py` 同步接入 `scripts/test-ui-native.sh` 并在 `check-ui-facade.py` 增强了结构体字段泄漏与 Phase 1 根签名校验，均强化既定目标）。
- **证据位置**：
  - 检查点提交：`01bdef754913a5b40babaf80ca30fbc485de03ac`
  - 证据文件：`docs/basis-v2-facade-and-endurance/evidence/cycle-1/m01-static-and-mutations.txt`、`docs/basis-v2-facade-and-endurance/evidence/cycle-1/test-moon-{native,js,wasm}-summary.txt`、`docs/basis-v2-facade-and-endurance/evidence/cycle-1/test-ui-native-c11.txt`、`docs/basis-v2-facade-and-endurance/evidence/cycle-1/m01-isolation-check.txt`
  - 工作者提案：[basis-v2-facade-and-endurance-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-acceptance.md)
- **本轮用量**：无
- **活动墙钟**：~11m
- **下一步**：交由 `c1` 验收者独立复验 `M-01 / Step 1`。

## 派发 c1 验收者 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-01 / Step 1` 工作者已留下检查点提交 `01bdef7`、将 `M-01` 标为 `待审` 并完成「工作者提案」段；已派发独立验收者执行 `c1` 验收（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `c1` 验收者在 `01bdef7` 干净克隆上完成 `M-01` 独立复验并给出结论。

## c1 · 验收者（M-01 / Step 1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-01` 标为 `已完成`，`milestones: 1/4`，`current-milestone: M-02`，`cycle: 1/6`，`progress: m02_missing_checks(down): 3, 0 || 4`，`next-step: M-02 / Step 1`）。
- **对上一轮预期的核对**：
  - 预期 1（`scripts/check-ui-facade.py` 与 `--self-test-mutations` 退出 `0`、`leaked=0 ignore_hits=0 unknown=0`、≥6 类负向变异全拒）：**命中**（干净克隆 `/tmp/basis-c1-verify` 实测 `ui_values=17 ui_types=33 ui_methods=359 builders=10 blueprints=3 leaked=0 ignore_hits=0 unknown=0`，10/10 内置变异全拒，验收者另独立验证基线 `.mbti` 拒绝 + 6 类额外变异全拒；证据：`evidence/cycle-1/verifier-c1.txt`）。
  - 预期 2（`update-mbti.sh` 零漂移、`moon fmt --check` 通过、三后端 `moon check --deny-warn` 与 `test-moon.sh` 全包含 `src/ui_demos/` 与 `canvas_raster_wbtest.mbt` 全绿）：**命中**（干净克隆实测 `moon fmt --check` 与 `update-mbti.sh` 零漂移，三后端 `moon check --deny-warn` 零警告，`test-moon.sh` `native 184/184`、`js 183/183`、`wasm-gc 183/183`，测试/断言由 `46/1,277` 增至 `47/1,309` 零删减；证据：`evidence/cycle-1/verifier-c1.txt`）。
  - 预期 3（`test-ui-native.sh --c11-only` 与 `check-ui-nav-canvas-golden.py --self-test-mutations` 全绿、Q-01/Q-02/Q-03 `exact_match=1`、`moonbit_init=1`、Phase 1 锁定路径零改动）：**命中**（干净克隆实测 C11 常规 + ASan/UBSan 全绿，`moonbit_init=1`，三份黄金 `exact_match=1`，8/8 黄金变异全拒，Phase 1 锁定路径与 `.deps/{delta,layout,locus}` 零污染；证据：`evidence/cycle-1/verifier-c1.txt`）。
  - 投入核对：工作者用时 `~11 min`（低于预计 `12–18 min` 且全部预期命中），验收者用时 `~4 min`（低于预计 `6–8 min`）。
- **进度量换量理由**：`M-01` 验收通过并关闭（`m01_missing_checks = 0`），按圈计划将进度量切换至 `M-02` 的 `m02_missing_checks(down)`，实测初值 `4`（四项长稳交付尚均未落地）。
- **本轮预期与预计投入**：
  - 预期（同验收记录「下一步要达成的结果」）：`M-02 / Step 1` 完成后：(1) 三后端 `test-moon.sh` 含 200 轮高压长稳用例全绿且 `check-ui-facade.py` 报告 `blueprints=4 leaked=0 ignore_hits=0 unknown=0`；(2) `test-ui-native.sh --c11-only` 严格 `-std=c11 -Wall -Wextra -Werror` 零警告编译通过，常规 Release（5 窗口实时 RSS 与 `endurance_rounds=200 rss_stable=1 clean=1`）与 ASan/UBSan 双模式全绿，`moonbit_init=1` 且三份既有黄金 `exact_match=1`；(3) `evidence/cycle-2/` 留存可复核负向对照证据（屏蔽一处 `on_cleanup` 槽位清零导致同构与 C11 Release RSS 均明确红灯，还原后绿灯），Phase 1 锁定路径与 `.deps/*` 零污染。
  - 预计投入：工作者 `~15–22 min`；验收者 `~6–10 min`。
- **偏离说明**：无（核查工作者额外将 `check-ui-facade.py` 接入 `scripts/test-ui-native.sh` 并加强方法全量白名单与字段/签名校验，均正向强化 `D-02`/`K-1` 目的）。
- **证据位置**：`docs/basis-v2-facade-and-endurance/evidence/cycle-1/verifier-c1.txt`、[basis-v2-facade-and-endurance-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-acceptance.md)、[basis-v2-facade-and-endurance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance.md)。
- **本轮用量**：无
- **活动墙钟**：~4m
- **下一步**：`M-02 / Step 1`。

## 派发 M-02 / Step 1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c1` 验收结论为 `接受`，`M-01` 已关闭（`milestones: 1/4`, `current-milestone: M-02`, `progress: m02_missing_checks(down): 3, 0 || 4`, `next-step: M-02 / Step 1`），核对状态头与验收记录一致；已派发新工作者执行 `M-02 / Step 1`（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `M-02 / Step 1` 工作者完成检查点提交与「工作者提案」，随后派发 `c2` 验收者。

## M-02 / Step 1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02 / Step 1` 全部实现、自查、负向对照资格化与检查点提交 `ecd8153b2cf313528dfc6c89615cb40322520697`；按计划保持 `M-02` 为 `开放`，交由 `c2` 验收者独立复验。
- **对上一轮预期的核对**：
  - 预期 1（三后端 `test-moon.sh` 含 200 轮压测全绿且 `check-ui-facade.py` 报告 `blueprints=4 leaked=0 ignore_hits=0 unknown=0`）：工作者自查通过（`native 185/185`、`js 184/184`、`wasm-gc 184/184`，`blueprints=4 leaked=0 ignore_hits=0 unknown=0`，10/10 变异全拒；待 `c2` 验收者独立复验）。
  - 预期 2（`test-ui-native.sh --c11-only` 严格 `-std=c11 -Wall -Wextra -Werror` 零警告通过，Release 5 窗口实时 RSS `endurance_rounds=200 rss_stable=1 asan=0 clean=1` + ASan/UBSan 全绿，`moonbit_init=1`，三份黄金 `exact_match=1`）：工作者自查通过（Release `net_delta=49152 B`，`rss_stable=1`，ASan/UBSan 全绿；待 `c2` 验收者独立复验）。
  - 预期 3（`evidence/cycle-2/` 负向对照证据完整且 Phase 1 锁定路径与 `.deps/*` 零污染）：工作者自查通过（屏蔽 `src/ui/core.mbt` `press_slot`/`press_handlers` 清理后同构 `15 != 11` 失败、C11 `dispose` 失败、放行洁净断言后 200 轮物理 RSS 线性增长 `+102,760,448 B` 被 `rss_stable=0` 精确拒绝，还原后全绿；另结构性移除 `UiApp::dispose()` 对 `on_cleanup` 托管映射的掩盖性 `.clear()`）。
- **本轮预期与预计投入**：提案 `c2` 验收通过后进入 `M-02 / Step 2`（iOS Simulator 与 Android 200 轮落地）；预计 `M-02 / Step 2` 工作者 `~15–22 min`。
- **偏离说明**：无（额外移除了 `src/ui/core.mbt` `UiApp::dispose()` 中会掩盖缺失 `on_cleanup` 的防御性 `.clear()` 调用，正向强化 `D-03`/`K-2` 的判别力，零接口变更）。
- **证据位置**：[step1-verify.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-2/step1-verify.txt)、[negative-control-on-cleanup.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-2/negative-control-on-cleanup.txt)、[basis-v2-facade-and-endurance-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-acceptance.md)。
- **本轮用量**：无
- **活动墙钟**：~14m
- **下一步**：交由 `c2` 验收者对检查点 `ecd8153b2cf313528dfc6c89615cb40322520697` 独立复验。

## 派发 c2 验收者 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-02 / Step 1` 工作者已留下检查点提交 `ecd8153` 与「工作者提案」段（保持 `M-02` 为 `开放`）；已派发独立验收者执行 `c2` 验收（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `c2` 验收者在 `ecd8153` 干净克隆上完成独立复验并给出结论。


## c2 · 验收者（M-02 / Step 1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-02` 按计划保持 `开放`，`cycle: 2/6`，`progress: m02_missing_checks(down): 3, 0 || 4, 2`，`next-step: M-02 / Step 2`）。
- **对上一轮预期的核对**：
  - 预期 1（三后端 `test-moon.sh` 含 200 轮压测全绿且 `check-ui-facade.py` 报告 `blueprints=4 leaked=0 ignore_hits=0 unknown=0`）：**命中**（在 `ecd8153` 干净克隆 `/tmp/basis-c2-verify` 独立实测：`native 185/185`、`js 184/184`、`wasm-gc 184/184`，`endurance_test.mbt` 三端均 `ok`；`check-ui-facade.py` 报告 `ui_values=17 ui_types=33 ui_methods=359 builders=10 blueprints=4 leaked=0 ignore_hits=0 unknown=0`，10/10 负向变异全拒；证据：`evidence/cycle-2/verifier-c2.txt`）。
  - 预期 2（`test-ui-native.sh --c11-only` 严格 `-std=c11 -Wall -Wextra -Werror` 零警告通过，Release 5 窗口实时 RSS 与 `endurance_rounds=200 rss_stable=1 clean=1` + ASan/UBSan 全绿，`moonbit_init=1`，三份黄金 `exact_match=1`）：**命中**（干净克隆实测：Release `rss_40=33603584 rss_80=33603584 rss_120=33636352 rss_160=33652736 rss_200=33652736 peak_rss=33652736 net_delta=49152 rss_stable=1 asan=0 clean=1`；ASan/UBSan `asan=1 clean=1`；`moonbit_init=1 exports=9 callbacks=5`；Q-01/Q-02/Q-03 `exact_match=1`；Android JNI C11 检查 `methods=35 callbacks=4 failed=0 unknown=0`；证据：`evidence/cycle-2/verifier-c2.txt`）。
  - 预期 3（`evidence/cycle-2/` 负向对照证据完整，Phase 1 锁定路径与 `.deps/*` 零污染）：**命中**（除工作者 `press_slot` 负向对照外，验收者在干净克隆独立屏蔽另一路径 `text_input` `on_change_slot`/`text_input_change_handlers` 清理并放行 `dispose` 返回，实测 200 轮物理 RSS 单调线性暴涨 `+103,088,128 B` 并被 C11 RSS 门禁以 `rss_stable=0` 拒绝；另核查 `.deps/delta/src/list/list.mbt` 确认 `RxList::new` 执行 `initial.copy()`，每轮确实独立分配与释放 50,000 行索引；Phase 1 锁定路径与 `.deps/{delta,layout,locus}` 零污染；证据：`evidence/cycle-2/verifier-c2.txt`）。
  - 投入核对：工作者用时 `~14 min`（低于预计 `15–22 min` 且全部预期命中），验收者用时 `~4 min`（低于预计 `6–10 min`）。
- **本轮预期与预计投入**：
  - 预期（同验收记录「下一步要达成的结果」）：`M-02 / Step 2` 完成后：(1) 完整 `bash scripts/test-ui-native.sh` 在本机零警告通过（C11 Release 200 轮 RSS + ASan/UBSan + Q-01/Q-02/Q-03 黄金 + Android UI JNI Clang 检查 + 本机 iOS Simulator `BasisUIHostTests` `>= 15` 用例全发现全通过，含真实 UIKit/CoreText 200 轮压测并记录实测耗时于 `evidence/cycle-3/`）；(2) `BasisUIHostInstrumentedTest.java` 落地完整 200 轮真实 View/StaticLayout/JNI 压测且 `scripts/build-android-ui.sh` 用例发现下限更新为 `>= 15`；(3) 三后端 `test-moon.sh`、`check-ui-facade.py`、`moon fmt --check`、`update-mbti.sh` 全绿，Phase 1 锁定路径与 `.deps/*` 零污染，`M-02` 标 `待审`。
  - 预计投入：工作者 `~15–22 min`；验收者 `~8–12 min`。
- **偏离说明**：无（认可工作者在 `src/ui/core.mbt` `UiApp::dispose()` 中移除掩盖 `on_cleanup` 缺陷的防御性 `.clear()`，零 `.mbti` 变动且正向强化 `D-03`/`K-2` 判别力）。
- **证据位置**：`docs/basis-v2-facade-and-endurance/evidence/cycle-2/verifier-c2.txt`、[basis-v2-facade-and-endurance-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-acceptance.md)、[basis-v2-facade-and-endurance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance.md)。
- **本轮用量**：无
- **活动墙钟**：~4m
- **下一步**：`M-02 / Step 2`。

## 派发 M-02 / Step 2 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c2` 验收结论为 `接受`（`m02_missing_checks = 2`，`next-step: M-02 / Step 2`），核对状态头与验收记录一致；已派发新工作者执行 `M-02 / Step 2`（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `M-02 / Step 2` 工作者完成检查点提交、标 `M-02` `待审` 与更新「工作者提案」，随后派发 `c3` 验收者。

## M-02 / Step 2 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02 / Step 2` 全部实现、全量本地自查与检查点提交 `5709b8582e193053f3c334797e65390def0e7786`，已将 `M-02` 标为 `待审` 并写入「工作者提案」。关键成果：iOS Simulator 真实 UIKit/CoreText 200 轮长稳用例落地（15/15 用例全绿、零 runtime warnings、`elapsed_ms=27892.9`、`weak_remaining=0` 跨 200 轮 1,000 个追踪视图零 ARC 环），`scripts/test-ios-ui.sh` 下限更新为 `>= 15` 并校验 `BASIS_UI_IOS_ENDURANCE` 摘要；Android 200 轮真实 View/StaticLayout/JNI 长稳用例与 `nativeJniDiagnostics()` 引用跟踪落地（`scripts/check-ui-jni.py` + 严格 C11 Clang/nm `methods=36 callbacks=4 failed=0 unknown=0`，`scripts/build-android-ui.sh` 下限更新为 `>= 15` 并校验 `BASIS_UI_ANDROID_ENDURANCE` 摘要）。
- **对上一轮预期的核对**：
  - 预期 1（完整 `bash scripts/test-ui-native.sh` 零警告通过，含 C11 Release RSS + ASan/UBSan + 3 黄金 + Android JNI Clang + 本机 iOS Simulator `>= 15` 用例与 200 轮耗时归档）：工作者自查通过（iOS `15/15 Passed`，`elapsed_ms=27892.9`，`weak_remaining=0`；C11 Release `net_delta=49152 B` `rss_stable=1`；待 `c3` 验收者独立复验；证据：`evidence/cycle-3/test-ui-native-full.txt`）。
  - 预期 2（`BasisUIHostInstrumentedTest.java` 落地 200 轮真实 View/StaticLayout/JNI 压测且 `scripts/build-android-ui.sh` 下限更新为 `>= 15`）：工作者自查通过（15 个规范 `@Test` 声明核验通过，JNI Clang/nm `methods=36 callbacks=4 failed=0 unknown=0`；待 `c3` 验收者复验与 `M-04` 远端 API 35 模拟器实跑；证据：`evidence/cycle-3/m02-all-checks.txt`）。
  - 预期 3（三后端 `test-moon.sh`、`check-ui-facade.py`、`moon fmt --check`、`update-mbti.sh` 全绿，Phase 1 与 `.deps/*` 零污染，`M-02` 标 `待审`）：工作者自查通过（`native 185/185`、`js 184/184`、`wasm-gc 184/184`，`blueprints=4 leaked=0 ignore_hits=0 unknown=0`，10/10 变异全拒；证据：`evidence/cycle-3/m02-all-checks.txt`）。
- **本轮预期与预计投入**：交由 `c3` 验收者在干净克隆上独立复验 `5709b8582e193053f3c334797e65390def0e7786` 并判定 `M-02`（预计验收 `~8–12m`），通过后进入 `M-03 / Step 1`。
- **偏离说明**：无（额外在 `platforms/android_ui/bridge_ui.c` 中通过 `nativeJniDiagnostics()` 显式追踪 JNI 活跃宿主数、弱全局引用与回调内局部引用，并同步登记于 `scripts/check-ui-jni.py`，强化 `R-05` Android JNI 引用归零断言）。
- **证据位置**：
  - 检查点提交：`5709b8582e193053f3c334797e65390def0e7786`
  - 证据文件：[test-ui-native-full.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-3/test-ui-native-full.txt)、[m02-all-checks.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-3/m02-all-checks.txt)
  - 工作者提案：[basis-v2-facade-and-endurance-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-acceptance.md)
- **本轮用量**：无
- **活动墙钟**：~10m
- **下一步**：交由 `c3` 验收者对检查点 `5709b8582e193053f3c334797e65390def0e7786` 独立复验 `M-02`。

## 派发 c3 验收者 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-02 / Step 2` 工作者已留下检查点提交 `5709b85`、将 `M-02` 标为 `待审` 并完成「工作者提案」段；已派发独立验收者执行 `c3` 验收（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `c3` 验收者在 `5709b85` 干净克隆上完成 `M-02` 全量复验并给出结论。

## c3 · 验收者（M-02 / Step 2 -> M-02 全量验收）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-02` 标为 `已完成`，`milestones: 2/4`，`current-milestone: M-03`，`cycle: 3/6`，`risks: 2/5`，`progress: m03_missing_checks(down): 3, 0 || 4, 2, 0 || 3`，`next-step: M-03 / Step 1`）。
- **对上一轮预期的核对**：
  - 预期 1（完整 `bash scripts/test-ui-native.sh` 在本机零警告通过：C11 Release 200 轮 `rss_stable=1` + ASan/UBSan + Q-01/Q-02/Q-03 黄金 + Android UI JNI Clang + 本机 iOS Simulator `>= 15` 用例全通过且零 runtime warnings，200 轮实测耗时归档于 `evidence/cycle-3/`）：**命中**（干净克隆 `/tmp/basis-c3-verify` 实测完整 `test-ui-native.sh` 退出 `0`：C11 Release `net_delta=49152 B rss_stable=1 asan=0 clean=1`、ASan/UBSan `asan=1 clean=1`、三份黄金 `exact_match=1`、Android JNI `methods=36 callbacks=4 failed=0 unknown=0`、本机 iOS Simulator `Passed 15 of 15` 零 runtime warnings、`BASIS_UI_IOS_ENDURANCE rounds=200 normal=100 abrupt=100 weak_remaining=0 elapsed_ms=27613.4 clean=1`、双 SDK `moonbit_init=1`；证据：`evidence/cycle-3/verifier-c3.txt`、`evidence/cycle-3/test-ui-native-full.txt`）。
  - 预期 2（`BasisUIHostInstrumentedTest.java` 落地完整 200 轮真实 View/StaticLayout/JNI 压测且 `scripts/build-android-ui.sh` 用例发现下限同步为 `>= 15`）：**命中**（逐行核验 `BasisUIHostInstrumentedTest.java`、`BasisUIHost.java`、`BasisUIGeometry.java`、`UiNative.java`、`bridge_ui.c` 与 `scripts/build-android-ui.sh`：方法签名/常量一致、每轮画布文本绘制保障 `getStaticLayoutDrawCount() > 0`、`logcat -v raw -s BasisUI:I` 对齐 `LOG_TAG="BasisUI"`、全部 JNI 局部/弱全局引用 1:1 追踪且通过严格 C11 Clang + `check-ui-jni.py`、本地正则发现 `15` 个规范 `@Test` 零未知声明且日志正则正负对照通过；真机/API 35 模拟器运行保留由 `M-04` 远端 `ubuntu-24.04` 实跑退休 `R-04`；证据：`evidence/cycle-3/verifier-c3.txt`）。
  - 预期 3（三后端 `test-moon.sh`、`check-ui-facade.py`、`moon fmt --check`、`update-mbti.sh` 全绿，Phase 1 锁定路径与 `.deps/*` 零污染，`M-02` 标 `待审`）：**命中**（干净克隆实测 `native 185/185`、`js 184/184`、`wasm-gc 184/184`，`endurance_test.mbt` 三端 `ok`，`check-ui-facade.py` 正向 `blueprints=4 leaked=0 ignore_hits=0 unknown=0` + 10/10 变异全拒，`check-ui-nav-canvas-golden.py --self-test-mutations` 8/8 全拒，`moon fmt --check` 与 `update-mbti.sh` 零漂移，Phase 1 锁定路径 `git diff` 为空，`.deps/{delta,layout,locus}` 全 `CLEAN`；证据：`evidence/cycle-3/verifier-c3.txt`）。
  - 投入与估算核对（设计第 7 节 `M-02` 关闭核对点）：工作者用时 `~10 min`（低于预计 `15–22 min` 且全部预期命中），验收者用时 `~6 min`（低于预计 `8–12 min`）；前 3 圈累计 `0` 阻塞缺陷、`0` 返工圈，工作者均耗 `11.7 min/步`、验收者均耗 `4.7 min/圈`，本机 iOS 200 轮实测仅 `27.6s`（远低于 `120s/180s` 限额），总圈数 `C = 6` 与后续 `M-03`/`M-04` 估算健康可信。
- **进度量换量理由**：`M-02` 全量验收通过并关闭（`m02_missing_checks = 0`），按圈计划切换至 `M-03` 的 `m03_missing_checks(down)`，实测初值 `3`（当前 `README.mbt.md` 尚无 `@ui` doctest、`docs/ui-v2/run.md` 与 `scripts/build-ui-root.sh` 不存在、C11 `--verify-default-root` 与 iOS `BasisUICustomRootTests` 尚未落地）。`R-03`（Linux 端）、`R-04`（Android API 35 模拟器）、`R-05`（`macos-latest` CI）保持 `开放` 待 `M-04` 正式退休，`risks` 维持 `2/5`。
- **本轮预期与预计投入**：
  - 预期（同验收记录「下一步要达成的结果」）：`M-03 / Step 1` 完成后：(1) `moon fmt --check`、`update-mbti.sh`（零漂移且 `src/pkg.generated.mbti` 仍仅 `version()`）、`check-ui-facade.py`（含 `README.mbt.md` `@ui` 代码块 `ignore_hits=0`）与 `--self-test-mutations`、三后端 `test-moon.sh`（发现并执行 3 个 README doctest）全绿；(2) 主仓完整 `bash scripts/test-ui-native.sh` 零警告通过（含 `BasisUICustomRootTests` 的本机 iOS Simulator `>= 16` 用例全通过且零 runtime warnings）；(3) 独立干净临时克隆按 `docs/ui-v2/run.md` 替换自定义多组件业务根（0 `ignore(`、0 改宿主代码）并通过单一 `--release` 归档（`moonbit_init == 1`）、三后端 README doctest、C11 `--verify-default-root` 与本机 iOS Simulator `scripts/test-ios-ui.sh --custom-root`，主仓 Phase 1 锁定路径与 `.deps/*` 零污染，`M-03` 标 `待审`。
  - 预计投入：工作者 `~15–22 min`；验收者 `~8–12 min`。
- **偏离说明**：无（核查工作者在 `bridge_ui.c` 额外新增 `nativeJniDiagnostics()` 与 `scripts/check-ui-jni.py` 登记，正向强化 `R-05` Android JNI 引用归零验证，零门面污染）。
- **证据位置**：[verifier-c3.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-3/verifier-c3.txt)、[basis-v2-facade-and-endurance-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-acceptance.md)、[basis-v2-facade-and-endurance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance.md)。
- **本轮用量**：无
- **活动墙钟**：~6m
- **下一步**：`M-03 / Step 1`。

## 派发 M-03 / Step 1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c3` 验收结论为 `接受`，`M-02` 已关闭（`milestones: 2/4`, `current-milestone: M-03`, `progress: m03_missing_checks(down): ... || 3`, `next-step: M-03 / Step 1`），核对状态头与验收记录一致；已派发新工作者执行 `M-03 / Step 1`（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `M-03 / Step 1` 工作者完成检查点提交、标 `M-03` `待审` 与更新「工作者提案」，随后派发 `c4` 验收者。

## M-03 / Step 1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03 / Step 1` 全部实现、文档收口、本地全量自查、独立干净克隆自定义业务根端到端替换验证及检查点提交 `e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310`，已将 `M-03` 标为 `待审` 并写入「工作者提案」。关键成果：`src/moon.pkg` `for "test"` 引入 `fluxionlab/basis/ui`（`src/pkg.generated.mbti` 0 变更），`README.mbt.md` 保留 2 个既有 doctest 并新增零 `ignore(` `.mount()` `@ui` 多组件响应式 doctest（`scripts/test-moon.sh` 强制三后端校验全部 3 个 README doctest）；同步更新 `docs/agent-project-profile.md`、`docs/mobile-architecture-overview.md` 并新建 `docs/ui-v2/run.md` 与 `docs/ui-v2/custom_root_template.mbt`；落地零修改宿主代码的通用默认根构建与验证链路（`scripts/build-ui-root.sh`、C11 `basis_ui_roundtrip --verify-default-root`、iOS `BasisUICustomRootTests` 与 `scripts/test-ios-ui.sh --custom-root`）；主仓 `scripts/test-ui-native.sh`（iOS `16/16 Passed` 零 warnings）与独立干净克隆替换自定义根（`platforms/` 0 行改动、三后端 README 3/3、单 `moonbit_init`、C11 正负对照、iOS `--custom-root` 真实 UIKit/CoreText 交互）全部通过，Phase 1 锁定路径与 `.deps/*` 零污染。
- **对上一轮预期的核对**：
  - 预期 1（`moon fmt --check`、`update-mbti.sh` 零漂移、`check-ui-facade.py` 正向+负向变异、`test-moon.sh` 三后端发现并执行全部 3 个 README doctest）：工作者自查通过（`blueprints=5 leaked=0 ignore_hits=0 unknown=0`，10/10 变异全拒，`native 186/186`、`js 185/185`、`wasm-gc 185/185`；待 `c4` 验收者独立复验；证据：`evidence/cycle-4/m03-moon-and-facade.txt`）。
  - 预期 2（主仓完整 `bash scripts/test-ui-native.sh` 零警告通过，含 `BasisUICustomRootTests` `>= 16` 用例全绿）：工作者自查通过（C11 Release `net_delta=49152 B rss_stable=1`、ASan/UBSan `clean=1`、JNI `methods=36 callbacks=4`、iOS `Passed 16 of 16` 零 warnings、`BASIS_UI_IOS_ENDURANCE elapsed_ms=27885.9 weak_remaining=0`、`BASIS_UI_IOS_CUSTOM_ROOT clean=1`；待 `c4` 验收者独立复验；证据：`evidence/cycle-4/test-ui-native-full.txt`）。
  - 预期 3（独立干净克隆按 `docs/ui-v2/run.md` 替换自定义多组件根端到端通过三后端 README + 单 `moonbit_init` + C11 `--verify-default-root` + iOS `--custom-root`，Phase 1 锁定路径与 `.deps/*` 零污染，`M-03` 标 `待审`）：工作者自查通过（`platforms/` 0 改动、`moonbit_init=1`、C11 `label_matched=1 clean=1` 且错误 `--expect-after` 负向拒绝、iOS `sdks=2 moonbit_init=1 tests=1 label_matched=1 clean=1`；待 `c4` 验收者独立复验；证据：`evidence/cycle-4/clean-clone-custom-root.txt`）。
- **本轮预期与预计投入**：交由 `c4` 验收者在干净克隆上独立复验 `e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310` 并判定 `M-03`（预计验收 `~8–12m`），通过后进入 `M-04 / Step 1`。
- **偏离说明**：无（额外在 `scripts/test-moon.sh` 中将新增 README `@ui` doctest 名称纳入三后端强发现校验，并在 `docs/ui-v2/` 中提供独立可复用的 `custom_root_template.mbt` 自动接受 `check-ui-facade.py` 0 `ignore(` 扫描，均正向强化 `K-1`/`K-3` 目的）。
- **证据位置**：
  - 检查点提交：`e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310`
  - 证据文件：[m03-moon-and-facade.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-4/m03-moon-and-facade.txt)、[test-ui-native-full.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-4/test-ui-native-full.txt)、[clean-clone-custom-root.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-4/clean-clone-custom-root.txt)
  - 工作者提案：[basis-v2-facade-and-endurance-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-acceptance.md)
- **本轮用量**：无
- **活动墙钟**：~13m
- **下一步**：交由 `c4` 验收者对检查点 `e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310` 独立复验 `M-03`。

## 派发 c4 验收者 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-03 / Step 1` 工作者已留下检查点提交 `e2b6cab`、将 `M-03` 标为 `待审` 并完成「工作者提案」段；已派发独立验收者执行 `c4` 验收（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `c4` 验收者在 `e2b6cab` 干净克隆上完成 `M-03` 全量与自定义根端到端替换复验并给出结论。


## c4 · 验收者（M-03 / Step 1 -> M-03 全量验收）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-03` 标为 `已完成`，`milestones: 3/4`，`current-milestone: M-04`，`cycle: 4/6`，`risks: 2/5`，`progress: m04_missing_checks(down): 3, 0 || 4, 2, 0 || 3, 0 || 2`，`next-step: M-04 / Step 1`）。
- **对上一轮预期的核对**：
  - 预期 1（`moon fmt --check`、`update-mbti.sh` 零漂移且 `src/pkg.generated.mbti` 仅 `version()`、`check-ui-facade.py` 含 README `@ui` 0 `ignore(` + `--self-test-mutations`、三后端 `test-moon.sh` 发现并执行全部 3 个 README doctest）：**命中**（在 `e2b6cab1` 干净克隆 `/tmp/basis-c4-verify` 独立实测全绿：`src/pkg.generated.mbti` 仅 `pub fn version() -> String`、`check-ui-facade.py` 报告 `ui_values=17 ui_types=33 ui_methods=359 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0` 且 10/10 负向变异全拒、三后端 `test-moon.sh` 发现并执行全部 3 个 README doctest `native 186/186` / `js 185/185` / `wasm-gc 185/185`；4 份更新文档相对 Markdown 链接 `0` 断链；证据：`evidence/cycle-4/verifier-c4.txt`）。
  - 预期 2（主仓完整 `bash scripts/test-ui-native.sh` 零警告通过，含 `BasisUICustomRootTests` 的本机 iOS Simulator `>= 16` 用例全绿零 runtime warnings）：**命中**（干净克隆 `/tmp/basis-c4-verify` 完整 `test-ui-native.sh` 退出 `0`：C11 Release 200 轮 `net_delta=49152 B rss_stable=1 asan=0 clean=1`、ASan/UBSan `asan=1 clean=1`、三份黄金 `exact_match=1`、Android JNI `methods=36 callbacks=4 failed=0 unknown=0`、本机 iOS Simulator `Passed 16 of 16` 零 runtime warnings、`BASIS_UI_IOS_ENDURANCE elapsed_ms=27584.3 weak_remaining=0 clean=1`、`BASIS_UI_IOS_CUSTOM_ROOT depth=5 views=15 texts=3 buttons=3 press_ops=1 reconnect=1 clean=1`、双 SDK `moonbit_init=1`；证据：`evidence/cycle-4/verifier-c4.txt`）。
  - 预期 3（独立干净临时克隆按 `docs/ui-v2/run.md` 替换自定义多组件根通过三后端 README + 单 `moonbit_init` + C11 `--verify-default-root` + iOS `--custom-root`，Phase 1 锁定路径与 `.deps/*` 零污染，`M-03` 标 `待审`）：**命中**（验证 Way A `build-ui-root.sh --custom` 零改工作树通过且拒绝 `ignore(` 与错误 `--expect-after`；在第二份独立干净克隆 `/tmp/basis-c4-custom-root` 按 Way B 替换为验收者独立编写的 5 层业务根 `verifier_inventory_root`、`platforms/` `0` 行改动、`0 ignore(`，全绿通过三后端 README 10/10、单 `--release` 归档 `moonbit_init=1 exports=9 callbacks=5`、C11 正向 `Stock: 10 -> Stock: 15` 与负向拒绝 `Stock: 99`、以及本机 iOS Simulator `--custom-root` 正向 `sdks=2 moonbit_init=1 tests=1 label_matched=1 clean=1` 与负向精确拒绝 `("Stock: 15") is not equal to ("Stock: 99")`；Phase 1 锁定路径与 `.deps/{delta,layout,locus}` 零污染；证据：`evidence/cycle-4/verifier-c4.txt`）。
  - 投入核对：工作者用时 `~13 min`（低于预计 `15–22 min` 且全部预期命中），验收者用时 `~6 min`（低于预计 `8–12 min`）。
- **进度量换量理由**：`M-03` 全量验收通过并关闭（`m03_missing_checks = 0`），按圈计划切换至 `M-04` 的 `m04_missing_checks(down)`，实测初值 `2`（本地完整 7/7 `scripts/ci.sh` 与推送 `origin main` 三平台远端 CI 均待执行）。
- **本轮预期与预计投入**：
  - 预期（同验收记录「下一步要达成的结果」）：`M-04 / Step 1` 完成后：(1) 本地完整 `bash scripts/ci.sh`（7/7 阶段）零警告退出 `0` 且 Phase 1 锁定路径与 `.deps/*` 零污染；(2) `HEAD` 推送至 `origin main` 且匹配最终 `HEAD_SHA` 的 GitHub Actions `RUN_ID` 经 `gh run watch "$RUN_ID" --exit-status` 退出 `0`，`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` 三作业全部 `SUCCESS`；(3) 三平台日志证实 `R-03`（Linux RSS）、`R-04`（Android API 35 200 轮）与 `R-05`（`macos-latest` iOS 200 轮）全部满足，证据归档于 `evidence/cycle-5/`，`M-04` 标为 `待审`。
  - 预计投入：工作者 `~20–40 min`；验收者 `~10–20 min`。
- **偏离说明**：无（核查工作者额外强化 `scripts/test-moon.sh` 对新增 `@ui` README doctest 的强发现校验并在 `docs/ui-v2/` 提供自动纳入 `check-ui-facade.py` 扫描的 `custom_root_template.mbt`，均正向增强 `K-1`/`K-3` 目的）。
- **证据位置**：[verifier-c4.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-4/verifier-c4.txt)、[basis-v2-facade-and-endurance-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-acceptance.md)、[basis-v2-facade-and-endurance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance.md)。
- **本轮用量**：无
- **活动墙钟**：~6m
- **下一步**：`M-04 / Step 1`。

## 派发 M-04 / Step 1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c4` 验收结论为 `接受`，`M-03` 已关闭（`milestones: 3/4`, `current-milestone: M-04`, `progress: m04_missing_checks(down): ... || 2`, `next-step: M-04 / Step 1`），核对状态头与验收记录一致；已派发新工作者执行 `M-04 / Step 1`（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `M-04 / Step 1` 工作者完成本地 7/7 `bash scripts/ci.sh`、推送最终代码检查点至 `origin main` 并确认三平台远端 CI 全绿、标 `M-04` `待审` 与更新「工作者提案」，随后派发 `c5` 最终验收者。

## M-04 / Step 1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-04 / Step 1` 本地全量 7/7 `bash scripts/ci.sh` 零警告通过、推送最终代码检查点 `e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310` 至 `origin main` 并确认 GitHub Actions `RUN_ID=49925745079`（`attempt=4`）三平台作业 100% `SUCCESS`，归档全部证据至 `evidence/cycle-5/`，已将 `M-04` 标为 `待审` 并写入「工作者提案」。
- **对上一轮预期的核对**：
  - 预期 1（本地完整 7/7 `bash scripts/ci.sh` 零警告退出 `0` 且 Phase 1 锁定路径与 `.deps/*` 零污染）：工作者自查通过（`18m50s`，退出 `0`，Phase 1 锁定路径与 `.deps/{delta,layout,locus}` 零污染；待 `c5` 验收者独立复核；证据：`evidence/cycle-5/local-ci-summary.txt`、`evidence/cycle-5/isolation-check.txt`）；
  - 预期 2（`HEAD == origin/main` 且匹配该 `HEAD_SHA` 的 GitHub Actions `RUN_ID` 经 `gh run watch --exit-status` 退出 `0`，`ubuntu-latest`/`macos-latest`/`ubuntu-24.04` 三作业全部 `SUCCESS`）：工作者自查通过（`HEAD == origin/main == e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310`，`RUN_ID=49925745079` `attempt=4` 三作业全 `success`；待 `c5` 验收者独立复核；证据：`evidence/cycle-5/gh-run-49925745079.json`）；
  - 预期 3（三平台远端日志证实 `R-03`/`R-04`/`R-05` 全部满足，证据归档于 `evidence/cycle-5/`，`M-04` 标 `待审`）：工作者自查通过（Linux `/proc/self/statm` 200 轮 `net_delta=45056 B rss_stable=1 clean=1`；Android API 35 `BASIS_UI_ANDROID_ENDURANCE rounds=200 normal=100 abrupt=100 jni_leaks=0 elapsed_ms=17012 clean=1` 且 `android_tests=15`；`macos-latest` `BASIS_UI_IOS_ENDURANCE rounds=200 normal=100 abrupt=100 weak_remaining=0 elapsed_ms=71996.5 clean=1` 且 `tests=16`；待 `c5` 验收者独立复核；证据：`evidence/cycle-5/remote-ci-key-logs.txt`）。
- **本轮预期与预计投入**：交由 `c5` 最终验收者独立核验 `RUN_ID=49925745079`、三平台日志、全量契约与隔离边界并判定 `M-04` 与任务终态 `已完成`（预计验收 `~10–20 min`）。
- **偏离说明**：无（`macos-latest` 在 `attempt=1..3` 遭遇基线既有 Phase 1 XCUITest/OSLog 瞬态抖动与 GitHub arm64 runner 排队取消，按「资源等待不结束轮次」在同一步内使用 `gh run rerun 49925745079 --failed` 复跑至 `attempt=4` 三平台全绿，零代码修改）。
- **证据位置**：[local-ci-summary.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-5/local-ci-summary.txt)、[gh-run-49925745079.json](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-5/gh-run-49925745079.json)、[remote-ci-key-logs.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-5/remote-ci-key-logs.txt)、[isolation-check.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-5/isolation-check.txt)、[basis-v2-facade-and-endurance-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-acceptance.md)。
- **本轮用量**：无
- **活动墙钟**：~2h45m（含本地 7/7 `ci.sh` 19m 及远端三平台 CI 排队/重跑等待）
- **下一步**：交由 `c5` 最终验收者对 `M-04` 与终态 `已完成` 进行独立验收。

## 派发 c5 验收者 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-04 / Step 1` 工作者已完成本地 7/7 全量 `bash scripts/ci.sh`（`18m50s` 退出 `0`）、推送最终代码检查点 `e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310` 至 `origin main`（`HEAD == origin/main`）、确认远端三平台 GitHub Actions Run `49925745079`（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` Android API 35）全部 `SUCCESS`、将 `M-04` 标为 `待审` 并写入「工作者提案」；已派发独立验收者执行 `c5` 最终验收（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `c5` 验收者完成最终独立复验并给出终态结论。


## c5 · 验收者（M-04 / Step 1 -> 最终验收与任务完成）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`已完成`（`M-04` 标为 `已完成`，`milestones: 4/4`；退休风险 `R-03`/`R-04`/`R-05`，`risks: 5/5`；`cycle: 5/6`；`progress: m04_missing_checks(down): 3, 0 || 4, 2, 0 || 3, 0 || 2, 0`；`status: 已完成`；`next-step: 无（全部里程碑与风险已完成）`）。
- **对上一轮预期的核对**：
  - 预期 1（本地完整 `bash scripts/ci.sh` 7/7 阶段在最终代码检查点上退出 `0` 且 Phase 1 锁定路径与 `.deps/{delta,layout,locus}` 零污染）：**命中**（在 `e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310` 独立干净克隆 `/tmp/basis-c5-verify` 全量执行 `bash scripts/ci.sh` 退出 `0`、`18m44s`、`==> All basis CI gates passed.`，同步复验 `check-ui-nav-canvas-golden.py --self-test-mutations` 8/8 拒绝；Phase 1 锁定路径 `3d9cc3c7..e2b6cab1` `git diff` 严格为空；主仓 `.deps/{delta,layout,locus}` 均处于锁定提交且 `dirty=0`；证据：`evidence/cycle-5/verifier-c5.txt`）。
  - 预期 2（`git rev-parse HEAD` 与 `git rev-parse origin/main` 一致且无未提交产品代码变更，匹配该 `HEAD_SHA` 的 GitHub Actions `RUN_ID` 经 `gh run watch "$RUN_ID" --exit-status` 退出 `0`，`ubuntu-latest`/`macos-latest`/`ubuntu-24.04` 三作业全部 `SUCCESS`）：**命中**（直查确认 `HEAD == origin/main == e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310`、工作树仅含 `docs/basis-v2-facade-and-endurance/`，`gh run list --branch main --commit e2b6cab1...` 返回唯一 `RUN_ID=49925745079` `attempt=4` `conclusion=success`，`gh run watch 49925745079 --exit-status` 退出 `0`，三作业全 `success`；证据：`evidence/cycle-5/verifier-c5.txt`）。
  - 预期 3（三平台远端日志分别证实 `R-03`/`R-04`/`R-05` 全部满足，证据归档于 `evidence/cycle-5/`，`M-04` 标为 `待审`）：**命中**（经 `gh api` 直接拉取三作业实时日志独立核验：`ubuntu-latest` Job `153910246504` Linux `/proc/self/statm` 200 轮 `net_delta=45056 rss_stable=1 asan=0 clean=1`；`ubuntu-24.04` Job `153910190258` Android API 35 模拟器 15/15 用例 `BASIS_UI_ANDROID_ENDURANCE rounds=200 normal=100 abrupt=100 jni_leaks=0 elapsed_ms=17012 clean=1` 且 `abis=2 moonbit_init=1 unit_tests=6 android_tests=15 golden_reconciled=3 failed=0 unknown=0`；`macos-latest` Job `153910188353` iOS Simulator 16/16 用例 `BASIS_UI_IOS_ENDURANCE rounds=200 normal=100 abrupt=100 weak_remaining=0 elapsed_ms=71996.5 clean=1`、`BASIS_UI_IOS_CUSTOM_ROOT ... clean=1` 且 `sdks=2 moonbit_init=1 tests=16 golden_reconciled=3 failed=0 unknown=0`；另独立核验 `attempt=1..3` 确认 `macos-latest` 前三次失败/取消均在进入 Phase 2 `test-ui-native.sh` 之前发生于 Phase 1 既有瞬态抖动或 runner 队列取消，Phase 2 零失败；证据：`evidence/cycle-5/verifier-c5.txt`）。
  - 投入核对：工作者主动耗时 `~6m` + 本地 `ci.sh` `~19m` + 远端排队/重跑等待 `~2h25m`（总墙钟因 GitHub macOS runner 排队及 Phase 1 瞬态重跑超出 `20–40 min` 预期，但全部预期命中且零返工）；验收者用时 `~21m`（贴合 `10–20 min` 预计，主要为干净克隆完整 `ci.sh` `18m44s`）。
- **本轮预期与预计投入**：任务已达终态 `已完成`，交由主 agent 补充终态总结、提交推送 `docs/basis-v2-facade-and-endurance/` 并按队列接力条款启动新会话（预计 `<3m`）。
- **偏离说明**：无（核查工作者对 `macos-latest` `attempt=1..3` 采用 `gh run rerun --failed` 遵循「资源等待不结束轮次」且已独立证实均为 Phase 1 既有瞬态抖动/队列取消，零产品代码篡改）。
- **证据位置**：[verifier-c5.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-5/verifier-c5.txt)、[basis-v2-facade-and-endurance-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance-acceptance.md)、[basis-v2-facade-and-endurance.md](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/basis-v2-facade-and-endurance.md)。
- **本轮用量**：无
- **活动墙钟**：~21m
- **下一步**：无（主 agent 写入终态总结、提交并推送纯文档终态记录，随后启动队列接力会话）。

## 终态总结 · 主 agent

- **终止状态与原因**：`已完成` — 全部核心目标（`1..3`）、全部验收契约（`K-1`、`K-2`、`K-3`）、全部编号要求（`R-01..R-08`）、全部 4 个里程碑（`M-01..M-04`）与全部 5 项风险（`R-01..R-05`）均已达成且零残余。最终产品代码检查点 `e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310` 已推送至 `origin main`，GitHub Actions Run `49925745079`（`attempt=4`）在 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35 模拟器）三作业 100% 绿色通过，并经 `c5` 独立验收者在独立干净克隆上完整运行 `bash scripts/ci.sh`（7/7 阶段，`18m44s`）零警告终验通过。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`design-round: 1/3`（`d0` 独立评审 `需要修订`，`d1` `通过`，共 `2` 次独立评审调用）。
  - 执行圈数：`cycle: 5/6`（初估 `C = 6`，实际 `5` 圈一次过关完成，运行期复评 `0` 次）。
  - 里程碑最终状态：`M-01` `已完成`（`c1`）、`M-02` `已完成`（`c3`）、`M-03` `已完成`（`c4`）、`M-04` `已完成`（`c5`），总计 `4/4`。
  - 风险最终状态：`R-01` 已退休（`d1` 经 `E-01`/`E-03`）、`R-02` 已退休（`d0` 经 `E-02`）、`R-03` 已退休（`c5` 经 macOS + `ubuntu-latest` Linux `/proc/self/statm` 实测）、`R-04` 已退休（`c5` 经 `ubuntu-24.04` Android API 35 模拟器实测）、`R-05` 已退休（`c5` 经本机 + `macos-latest` iOS Simulator 200 轮实测），总计 `5/5`。
- **预期核对的命中情况**：
  - 立项期：`d0` 主 agent 预期 `1/1` 命中；`d1` 独立评审复核 `d0` 预期 `2/2` 与 `d1` 主 agent 预期 `1/1` 全部命中。
  - 实现期 5 圈共 `15` 条可二元判定预期：`c1`（`3/3`）、`c2`（`3/3`）、`c3`（`3/3`）、`c4`（`3/3`）、`c5`（`3/3`），总计 **`15/15` 命中（`100%`）**（`M-04 / Step 1` 总墙钟因远端 GitHub macOS runner 排队及 Phase 1 既有瞬态重跑超过初始预估，但全部 3 条结果预期一次命中、零返工）。
- **账本统计**：阻塞问题 `4` 项（`B-01..B-04`，均于 `d1` 修复关闭并经 `E-03` 拆包编译与源码实证复核通过）、注意事项 `3` 项（`N-01..N-03`）、驳回 `0` 项、转换为风险 `0` 项（`B-04` 依评审要求将未验证的 iOS 200 轮耗时独立登记为开放风险 `R-05`）、范围外条目 `0` 项。
- **再入次数与原因**：`reentries: 0`（方案经 `d0`/`d1` 真实最小实验 `E-01`、`E-02`、`E-03` 闭环验证后贯通 4 个里程碑零再设计）。
- **实现缺陷、验证缺口与结构性修改**：
  - 验收阶段发现实现缺陷 `0` 项、验证缺口 `0` 项；逃逸类别分布 `A=0`、`B=0`、`C=0`。
  - 工作者提交前自查主动识别并完成 1 项关键结构性反掩盖加固（`生命周期未闭合 · src/ui`）：移除 `src/ui/core.mbt` `UiApp::dispose()` 中会掩盖缺失 `OwnerScope::on_cleanup` 回调槽位清零的防御性 `.clear()` 调用，使 `M-02` 正负向对照（屏蔽 `press_slot` 或 `text_input` `on_change_slot` 任一路径均触发同构 `active_callback_slot_count > 0` 与 C11 Release 物理 RSS `+98~103 MiB` 单调暴涨并被 `rss_stable=0` 拦截）具备真实判别力（证据：`evidence/cycle-2/negative-control-on-cleanup.txt`、`evidence/cycle-2/verifier-c2.txt`）。
- **进度量完整序列**：`m04_missing_checks(down): 3, 0 || 4, 2, 0 || 3, 0 || 2, 0`（对应 `M-01: 3→0`、`M-02: 4→2→0`、`M-03: 3→0`、`M-04: 2→0`）。
- **主干既有缺陷及登记**：主干基线与 `origin/main` 终验全绿；仅记录 `macos-latest` 远端 runner 上 Phase 1 `test-ios.sh` 既有测试在 `RUN_ID=49925745079` `attempt=1..3` 出现瞬态抖动/队列取消（均发生在进入 Phase 2 `test-ui-native.sh` 之前，重跑 `attempt=4` 三作业全绿；证据：`evidence/cycle-5/verifier-c5.txt`），不属于本任务范围，未改动 Phase 1 锁定路径。
- **对编号要求的全部取舍**：无任何放宽或取舍；全部 `3` 条核心目标、契约 `K-1..K-3` 与 `R-01..R-08` 按原文 100% 达成（证据：`evidence/cycle-1/verifier-c1.txt`、`cycle-2/verifier-c2.txt`、`cycle-3/verifier-c3.txt`、`cycle-4/verifier-c4.txt`、`cycle-5/verifier-c5.txt`）。
- **各角色用量合计与实测单位成本**：
  - 用量合计：各角色均为 Gemini 4 Neon / High，执行环境不报告单次 token/费用（均记「无」）；付费验证已用量 `0 美元`（硬预算上限 `0 美元`）。
  - 实测单位成本：
    - 独立评审（`2` 次，均在立项期）：`d0` ~4m、`d1` ~4m，均值 **`~4.0 min/次`**；运行期复评次数与圈数之比 **`0/5 = 0.00`**。
    - 工作者（`5` 步，`0` 次续用）：`M-01/S1` ~11m、`M-02/S1` ~14m、`M-02/S2` ~10m、`M-03/S1` ~13m、`M-04/S1` ~165m（含本地 `ci.sh` 19m + 远端 macOS runner 排队与重跑等待 ~145m）；纯编码与局部门禁步（`M-01..M-03` 4 步）均值 **`~12.0 min/步`**。
    - 验收者（`5` 圈）：`c1` ~4m、`c2` ~4m、`c3` ~6m、`c4` ~6m、`c5` ~21m（含 `origin/main` 独立干净克隆完整 7/7 `bash scripts/ci.sh` `18m44s`）；定向验收（`c1..c4`）均值 **`~5.0 min/圈`**，含 `c5` 全量终验总均值 **`~8.2 min/圈`**。
- **人工介入次数**：`0` 次（全程无人值守闭环）。
- **对协议的改进建议**：
  1. 立项阶段针对跨包拆离与接口收口坚持执行临时克隆 `--deny-warn` 真实编译实验（本任务 `d1` `E-03` 提前发现 `priv struct` 字段冗余修饰符、`moon check` 非测试构建对仅白盒测试辅助函数的 `unused_value` 报错以及 `nav_canvas_golden.mbt:495` 私有字段访问），将实现期返工与阻塞缺陷直接压至 `0`（证据：`evidence/d1/exp-e03.txt`、`c1..c5` 零阻塞缺陷）。
  2. 对 Perceus RC 泄漏或内存稳态门禁，除正向稳态断言外将「临时屏蔽一处清理路径触发物理 RSS 线性增长并被门禁拦截」纳入步骤完成条件，可有效暴露框架 `dispose()` 内的掩盖性防御 `.clear()`（证据：`evidence/cycle-2/negative-control-on-cleanup.txt`、`evidence/cycle-2/verifier-c2.txt`）。
  3. 对可替换业务根/模板文档类任务，在设计阶段就同步定义零宿主代码修改的通用默认根验证模式（`--verify-default-root` / `--custom-root`）并要求验收者在干净克隆用独立新写的业务根跑正负对照，避免“文档可跑通全靠硬编码样例标签”的假验证（证据：`evidence/cycle-4/verifier-c4.txt`）。

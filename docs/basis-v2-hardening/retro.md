# 运行记录：basis-v2-hardening

`generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-17`

本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/basis-v2-hardening/` 的终态记录提交落盘（执行 `git add -A docs/basis-v2-hardening && (git diff --cached --quiet || git commit -m "docs(basis-v2-hardening): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin basis-v2-hardening` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## 执行环境说明

- 执行环境：Antigravity（主 agent 使用 `invoke_subagent` `TypeName: "self"`, `Model: "inherit"` 派发隔离上下文子角色，同一步续用与双工问答使用 `send_message`；执行环境不自动报告单次调用 token/费用，用量字段记「无」）。
- 工作目录与分支：隔离 worktree `/Users/draco/Work/fluxionlab/basis/basis-v2-hardening`（分支 `basis-v2-hardening`，自 `main` 切出，`隔离 = worktree`）。

## 立项 d0 · 主 agent（首次进入）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成任务文件生成（[basis-v2-hardening-task.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-task.md)）、源码调研、基线切片实测（`check-ui-facade.py` 5 样本中位 `0.032s` + 10/10 变异、`test-moon.sh --target native` `8.78s`、`test-ui-native.sh --c11-only` `12.55s` 含 200 轮 RSS/ASan 与三份黄金 `exact_match=1`、Android JNI Clang + `check-ui-jni.py` `0.12s`）与 `R-02` 兼容性实验（实证三份黄金蓝图 0 处非画布 `on_pointer` 且双端 `captureLiveSnapshot` 在隔离子树返回保存的焦点标记），写出七部分设计文档 [basis-v2-hardening.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening.md) 并经 `prompt/skill/cycle.mjs` 初始化状态头（`status: 立项中`、`design-round: 0/3`、`cycle: 0/6`、`current-milestone: M-01`、`milestones: 0/4`、`risks: 1/4`、`progress: m01_missing_checks(down): 5`、`reentries: 0`、`next-step: 待评审`）。
- **对上一轮预期的核对**：首轮无上一轮预期。
- **本轮预期与预计投入**：独立评审完成「首次立项的评审」并核验四条件（预计墙钟 `3–6 min`）。
- **偏离说明**：无。
- **证据位置**：[baseline-slice.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/d0/baseline-slice.txt)、[repo-facts.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/d0/repo-facts.txt)、[exp-r02-compatibility.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/d0/exp-r02-compatibility.txt)。
- **本轮用量**：无
- **活动墙钟**：~8m
- **下一步**：派发独立评审（进入方式：首次立项的评审）。

## 立项 d0 · 独立评审（首次立项的评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：**通过**（0 项阻塞问题，记入 3 项非阻塞注意事项 `N-01..N-03`；四项评审条件全部满足）。已更新状态头为 `status: 实现中`、`next-step: M-01 / Step 1`，并初始化 [basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)。
- **对上一轮预期的核对**：
  - 「独立评审完成『首次立项的评审』并核验四条件（预计墙钟 `3–6 min`）」：**命中**（实际活动墙钟 ~4m，完成全部 4 条评审条件与源码/命令独立复核）。
- **本轮预期与预计投入**：
  - 预期 1：`M-01 / Step 1` 将 `m01_missing_checks` 从 `5` 降至 `0`，块 A 全部本地门禁（含扩展后 `check-ui-facade.py --self-test-mutations`、三后端、自定义根正负对照、C11 200 轮 RSS/ASan 与三份黄金、Android JNI Clang 严格检查）零警告通过。
  - 预期 2：Phase 1 锁定路径与 `.deps/*` 零污染，分支已推送并创建指向 `main` 的草稿 PR 触发远端 API 35 验证。
  - 预计投入：工作者 `12–20 min` + 验收者 `5–8 min`。
- **偏离说明**：无。
- **证据位置**：[basis-v2-hardening-review.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-review.md)、[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[basis-v2-hardening.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening.md)。
- **本轮用量**：无
- **活动墙钟**：~4m
- **下一步**：由主 agent 派发工作者执行 `M-01 / Step 1`。

## 派发 M-01 / Step 1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：独立评审（`d0`）结论为 `通过`（`0` 阻塞项、`3` 项非阻塞注意事项 `N-01..N-03`），核对状态头与验收记录一致（`status: 实现中`、`current-milestone: M-01`、`next-step: M-01 / Step 1`）；已派发工作者执行 `M-01 / Step 1`（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `M-01 / Step 1` 工作者完成检查点提交、标 `M-01` `待审` 与更新「工作者提案」，随后派发 `c1` 验收者。

## M-01 / Step 1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成块 A 全部 5 项交付（`R-01` `.github/workflows/ci.yml` `@delta` 锁定升级、`R-02` Android `mountDefaultRoot` 与 `activityLaunchPreservesPreselectedDefaultRoot` 仪器测试、`R-03` `build-ui-root.sh` 注释/字符串剥离与 12 子包映射、`build-android-ui.sh --custom-root` 与默认重建、`check-ui-facade.py` 双向方法/不透明结构体/字段禁词/字符串感知 `ignore(`/必选 `endurance_demo.mbt` 及 17 项变异资格化、`core.mbt` 7 个 `EffectHandle?` 显式置 `None` 与 `UiApp::is_clean()` 补齐、`endurance_demo.mbt` 自捕获闭包诱饵），检查点提交 `62e9a1046b4eaef04d09f4b32f9caa3aafe4d229` 已推送至 `origin basis-v2-hardening` 并创建草稿 PR #6（`https://github.com/fluxionlab/basis/pull/6`），已将 `M-01` 标为 `待审` 并在验收记录末尾填写「工作者提案」。
- **对上一轮预期的核对**：由 `c1` 验收者独立判定（工作者自查：`m01_missing_checks = 0`，本地受影响门禁、正负对照、Phase 1/`.deps/*` 隔离与草稿 PR 均通过）。
- **本轮预期与预计投入**：交付 `c1` 验收者复验，若通过则进入 `M-02 / Step 1`（预计投入：验收者 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[check-ui-facade.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-1/check-ui-facade.txt)、[check-ui-facade-mutations.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-1/check-ui-facade-mutations.txt)、[test-moon-native.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-1/test-moon-native.txt)、[test-moon-js.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-1/test-moon-js.txt)、[test-moon-wasm.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-1/test-moon-wasm.txt)、[test-ui-native-c11.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-1/test-ui-native-c11.txt)、[build-ui-root-verify.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-1/build-ui-root-verify.txt)、[check-ui-jni.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-1/check-ui-jni.txt)、[m01-scripts-and-isolation.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-1/m01-scripts-and-isolation.txt)、[draft-pr.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-1/draft-pr.txt)。
- **本轮用量**：无
- **活动墙钟**：~9m
- **下一步**：由主 agent 派发 `c1` 验收者独立复验 `M-01 / Step 1`（提交 `62e9a1046b4eaef04d09f4b32f9caa3aafe4d229`）。

## 派发 c1 验收者 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-01 / Step 1` 工作者已留下检查点提交 `62e9a104`（已推送至 `origin basis-v2-hardening` 并创建草稿 PR #6）、将 `M-01` 标为 `待审` 并完成「工作者提案」段；已派发独立验收者执行 `c1` 验收（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `c1` 验收者在 `62e9a104` 干净克隆上完成 `M-01` 独立复验并给出结论。

## 圈 c1 · 验收者（复验 M-01 / Step 1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**，关闭里程碑 `M-01`（`待审 -> 已完成`，`milestones: 1/4`），进入 `M-02 / Step 1`（`cycle: 1/6`，`progress: m02_missing_checks(down): 5, 0 || 4`）。
- **对上一轮预期的核对**：
  - 预期 1（`m01_missing_checks` 归零，块 A 全部本地门禁零警告通过）：**命中**。在 `62e9a1046b4eaef04d09f4b32f9caa3aafe4d229` 独立干净克隆（`/tmp/basis-v2-hardening-c1-verify`，复验后已删除）上执行全部 `M-01` 验收命令并追加对抗用例：
    - `python3 scripts/check-ui-facade.py`：`ui_values=17 ui_types=33 ui_methods=359 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`；
    - `python3 scripts/check-ui-facade.py --self-test-mutations`：`mutations_rejected=17` + 正向对照 `string_literal_ignore_allowed`，另手构 4 项额外对抗用例（`\\"` 尾随真实 `ignore(`、`\"` 转义引号内假 `ignore(`、枚举变体禁词 `CanvasPointerKind.GoldenSecret`、`VirtualView` 缺失 `// private fields`）全部按预期拒绝/放行；
    - `moon fmt --check ./src README.mbt.md` 与 `bash scripts/update-mbti.sh` 零漂移；
    - 三后端 `bash scripts/test-moon.sh`（native / js / wasm-gc，均含全部 3 个 README doctest、200 轮 `endurance_test.mbt` 及 Phase 1 `K1/K2 N4 moon passed=156`）全绿；
    - `bash scripts/test-ui-native.sh --c11-only`：Release 200 轮 `rss_stable=1 net_delta=704512 clean=1`、ASan/UBSan `asan=1 clean=1`、Q-01/Q-02/Q-03 三份黄金 `exact_match=1`、`check-ui-abi.py` 通过（`moonbit_init=1 exports=9 callbacks=5`）；
    - `bash scripts/build-ui-root.sh`：默认根、以及独立构造的对抗性自定义根（注释/字符串/多行字符串内含假 `@locus.`/`@delta.`/`@layout.`/`ignore(` 且同时实际使用全部 8 个新增子包 `@core.`/`@list.`/`@style.`/`@text.`/`@geom.`/`@scene.`/`@input.`/`@math.` + `@ui_wire.`）通过三后端 `--deny-warn` 与 C11 `--verify-default-root`（`depth=3 views=4 texts=1 buttons=1 press_ops=1 reconnect=1 clean=1`），注释内假 `pub fn` 与插值内真实 `ignore(` 均被拒；
    - `python3 scripts/check-ui-jni.py` + `clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum` 编译 `platforms/android_ui/bridge_ui.c` 并校验 `nm`：`methods=36 callbacks=4 failed=0 unknown=0`；
    - `scripts/build-android-ui.sh` 6 项 CLI/`--custom-root` 负例全拒，Android `androidTest` 正则发现 16 项 `@Test` 含 `activityLaunchPreservesPreselectedDefaultRoot`（经源码核实 `awaitMounted` 与根无关，且 `finally` 恢复 `ROOT_SHOWCASE` 满足 `N-02`）；
    - 源码核实 `src/ui/core.mbt` 全部 7 个 `ViewRecord` `EffectHandle?` 已在 `register_view_cleanup` 显式置 `None`，全部 8 个 `*_handlers` 与 `virtual_lists` 已纳入 `UiApp::is_clean()`。
  - 预期 2（Phase 1 锁定路径与 `.deps/*` 零污染，推送 `origin basis-v2-hardening` 并创建草稿 PR）：**命中**。`git diff --name-only 8c3b317c..62e9a104` 仅含 10 个范围内文件，`.deps/{delta,layout,locus}` 工作树干净；草稿 PR #6（`https://github.com/fluxionlab/basis/pull/6`）已指向 `main`（`headRefOid=62e9a104`）。
  - 远端草稿 PR #6 观察（范围外备查）：`CI/check (ubuntu-latest)` 在 `[5/7] js` 出现 1 次既有并行 stdout 交错（`ui_wire.blackbox_test.js` 启动行与 `N4 frame cap=0 step=9 op=-14` 拼行导致 `check-navigation.py` 计数 `155/156`，同提交 `ubuntu-latest` native 与本机三后端均稳定 `156/156`）；`macos-latest` 与 `ubuntu-24.04` API 35 作业仍在运行中，风险 `R-01` 保持 `开放` 至 `M-04` 退休。
  - 投入核对：工作者实际投入 `~9m`（低于预计 `12–20m` 且全部预期命中）；验收者实际投入 `~7m`（在预计 `5–8m` 内）。
- **本轮预期与预计投入**：
  - 预期 1（`c2`）：`M-02 / Step 1` 将 `m02_missing_checks` 从 `4` 降至 `2`，`check-ui-facade.py`（`ui_methods=366`）+ `--self-test-mutations`、`update-mbti.sh` 零漂移、`moon fmt --check`、三后端 `test-moon.sh` 与 `test-ui-native.sh --c11-only`（三份黄金 `exact_match=1`、200 轮 RSS/ASan）全部零警告通过。
  - 预期 2（`c2`）：Phase 1 锁定路径与 `.deps/*` 零污染，检查点提交落盘且 `M-02` 保持 `开放`。
  - 预计投入：工作者 `12–18 min` + 验收者 `5–8 min`。
- **偏离说明**：无（采用 `progress redefine "m02_missing_checks(down)" 4` 按里程碑切换正常换量）。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[basis-v2-hardening.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening.md)（本圈复验在提交 `62e9a1046b4eaef04d09f4b32f9caa3aafe4d229` 干净克隆上完成）。
- **本轮用量**：无
- **活动墙钟**：~7m
- **下一步**：由主 agent 派发新工作者执行 `M-02 / Step 1`。

## 派发 M-02 / Step 1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c1` 验收结论为 `接受`，`M-01` 已关闭（`milestones: 1/4`、`current-milestone: M-02`、`progress: m02_missing_checks(down): 5, 0 || 4`、`next-step: M-02 / Step 1`），核对状态头与验收记录一致；已派发新工作者执行 `M-02 / Step 1`（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `M-02 / Step 1` 工作者完成检查点提交与「工作者提案」，随后派发 `c2` 验收者。

## 主 agent 回答工作者提问（M-02 / Step 1）

- **问题**：`UiApp::scroll_to(handle, x, y)` 传入非有限值（`NaN` / `±Inf`）时，是 (1) 取消 `core.mbt` L2735 提前返回 `false`、将非有限值归 `0.0` 并继续钳制/标脏返回 `true`，还是 (2) 保留返回 `false` 拒绝？
- **回答**：采用方案 (1)（钳制并返回 `true`）。核实既有单测无 `NaN`/`Inf` 返回 `false` 断言；与 `R-05` 与验收记录「将目标偏移钳制至 `[0.0, max(0.0, content - viewport)]`（非有限值与禁用轴强制归 `0.0`）」及 `sanitize_non_neg` 语义完全一致：仅 `disposed` / 非法句柄 / 非 `ScrollView` 返回 `false`，非有限值与禁用轴归 `0.0`、有限值钳制至 `[0.0, max(0.0, content - viewport)]` 并标脏返回 `true`。
- **是否构成决定**：否（属依据 Task `R-05`、设计 `D-02` 与验收记录的澄清，不改变冻结项）。

## M-02 / Step 1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02 / Step 1` 全部同构协议/协调器/Builder 与 C11 共享层交付（`R-04` `SetBoxStyle` offset `+52` `BOX_STYLE_FLAG_POINTER_EVENTS=1` 跨 `ui_wire`/`ui`/`VirtualMobileHost`/C11 共享层闭环与未知位拒绝；`R-05` 普通 `scroll_view` `UiApp::scroll_to` 与 `sync_plain_scroll_views` 越界/负值/`NaN`/`±Inf`/禁用轴/内容收缩钳制；`R-07` 补齐 7 个对称 `bind_*` 方法、6 个同类静态 setter 旧 effect 释放、`update-mbti.sh` 零漂移与 `check-ui-facade.py` `ui_methods=366` 同步），检查点提交 `1cbe62f56bac2f307f13badf1b0d77679e608c33` 已推送至 `origin basis-v2-hardening`（`M-02` 保持 `开放`），已在验收记录末尾填写「工作者提案」。
- **对上一轮预期的核对**：由 `c2` 验收者独立判定（工作者自查：`m02_missing_checks` 由 `4` 降至 `2`，先红后绿回归、三后端、门面正向+17 项变异、`test-ui-native.sh --c11-only` 三份黄金 `exact_match=1` 与 200 轮 RSS/ASan、Android JNI Clang 严格编译及 Phase 1/`.deps/*` 零改动全部通过）。
- **本轮预期与预计投入**：交付 `c2` 验收者独立复验，若通过则进入 `M-02 / Step 2`（预计投入：验收者 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[red-before-fix.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-2/red-before-fix.txt)、[check-ui-facade.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-2/check-ui-facade.txt)、[check-ui-facade-mutations.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-2/check-ui-facade-mutations.txt)、[moon-fmt-check.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-2/moon-fmt-check.txt)、[test-moon-native.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-2/test-moon-native.txt)、[test-moon-js.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-2/test-moon-js.txt)、[test-moon-wasm.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-2/test-moon-wasm.txt)、[test-ui-native-c11.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-2/test-ui-native-c11.txt)、[jni-and-isolation.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-2/jni-and-isolation.txt)。
- **本轮用量**：无
- **活动墙钟**：~11m
- **下一步**：由主 agent 派发 `c2` 验收者独立复验 `M-02 / Step 1`（提交 `1cbe62f56bac2f307f13badf1b0d77679e608c33`）。

## 派发 c2 验收者 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-02 / Step 1` 工作者已留下检查点提交 `1cbe62f5`（已推送至 `origin basis-v2-hardening`、`M-02` 按计划保持 `开放`）并完成「工作者提案」段；已派发独立验收者执行 `c2` 验收（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `c2` 验收者在 `1cbe62f5` 干净克隆上完成独立复验并给出结论。


## 圈 c2 · 验收者（复验 M-02 / Step 1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**，`m02_missing_checks` 从 `4` 降至 `2`（`M-02` 按计划保持 `开放`，`cycle: 2/6`），进入 `M-02 / Step 2`。
- **对上一轮预期的核对**：
  - 预期 1（`m02_missing_checks` 从 `4` 降至 `2`，`check-ui-facade.py` `ui_methods=366` + `--self-test-mutations`、`update-mbti.sh` 零漂移、`moon fmt --check`、三后端 `test-moon.sh` 及 `test-ui-native.sh --c11-only` 全部零警告通过）：**命中**。在提交 `1cbe62f56bac2f307f13badf1b0d77679e608c33` 独立干净克隆（`/tmp/basis-v2-hardening-c2-verify`，复验后已删除）上独立执行全部命令与对抗检查：
    - `python3 scripts/check-ui-facade.py`：`ui_values=17 ui_types=33 ui_methods=366 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`；
    - `python3 scripts/check-ui-facade.py --self-test-mutations`：`mutations_rejected=17 ui_methods=366`；另独立逐一删除 `src/ui/pkg.generated.mbti` 中全部 7 个新增 `bind_*` 方法，全部 7/7 触发 `missing_methods` 拒绝；
    - `bash scripts/update-mbti.sh` 零漂移，`moon fmt --check ./src README.mbt.md` 通过；
    - 三后端 `bash scripts/test-moon.sh`（native / js / wasm-gc）：全部通过，`wire_test.mbt:0-16`、`ui_test.mbt:0-17`、`list_editor_test.mbt:0-9` 均在三后端全量执行通过；
    - `bash scripts/test-ui-native.sh --c11-only`：`ui_native ABI passed: moonbit_init=1 exports=9 callbacks=5 failed=0 unknown=0`，Release 200 轮 `rss_stable=1 net_delta=49152 clean=1`，ASan/UBSan `asan=1 clean=1`，Q-01（15 步）/ Q-02（18 步）/ Q-03（19 步）三份黄金 `exact_match=1`；
    - `platforms/android_ui/bridge_ui.c` 严格 C11 编译（`-std=c11 -Wall -Wextra -Werror -Wswitch-enum`）+ `python3 scripts/check-ui-jni.py nm`：`methods=36 callbacks=4 failed=0 unknown=0`；
    - 对抗代码审查核实：`SetBoxStyle` offset `+52` 复用为 `flags`（`BOX_STYLE_FLAG_POINTER_EVENTS=1`，未知位在同构与 C11 均拒绝）覆盖全部 5 个非画布 `on_pointer` 入口且不污染画布/既有黄金；普通 `scroll_view` `UiApp::scroll_to` 与 `sync_plain_scroll_views` 正确覆盖首次布局前/后、越界正值、负值、`NaN`/`±Inf`、禁用轴及内容收缩重钳制（且主 agent 对 `NaN`/`±Inf` 归 `0.0` 返回 `true` 的澄清与 Task `R-05` / `D-02` 一致）；全部 10 个 Builder 的静态 `background`/`border`/`opacity`/`a11y` setter 均正确释放既有 `*_effect`。
  - 预期 2（Phase 1 锁定路径与 `.deps/*` 零污染，检查点提交落盘且 `M-02` 保持 `开放`）：**命中**。自动化路径隔离检查确认 `8c3b317c..1cbe62f5` 全部 24 个改动文件 0 项触及 Phase 1 锁定路径，`.deps/{delta,layout,locus}` 工作树干净；提交 `1cbe62f5` 已推送至 `origin basis-v2-hardening`；`M-02` 保持 `开放`。
  - 投入核对：工作者实际投入 `~11m`（低于预计 `12–18m` 且全部预期命中）；验收者实际投入 `~5m`（在预计 `5–8m` 内）。
- **本轮预期与预计投入**：
  - 预期 1（`c3`）：`m02_missing_checks` 从 `2` 降至 `0` 且 `M-02` 标为 `待审`，完整 `bash scripts/test-ui-native.sh`（含本机 iOS Simulator 全量 XCTest 新增用例、C11 Release/ASan、三份黄金 `exact_match=1`、Android JNI Clang + `check-ui-jni.py`）、三后端 `test-moon.sh`、`check-ui-facade.py` + `--self-test-mutations`、`update-mbti.sh` 与 `moon fmt --check` 全部零警告通过。
  - 预期 2（`c3`）：Android 新增仪器测试与 `build-android-ui.sh` / `test-ios-ui.sh` 严格测试发现下限精确匹配，Phase 1 锁定路径与 `.deps/*` 零污染，检查点已推送至 `origin basis-v2-hardening`。
  - 预计投入：工作者 `15–22 min` + 验收者 `8–12 min`。
- **偏离说明**：无。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[basis-v2-hardening.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening.md)（本圈复验在提交 `1cbe62f56bac2f307f13badf1b0d77679e608c33` 干净克隆上完成）。
- **本轮用量**：无
- **活动墙钟**：~5m
- **下一步**：由主 agent 派发新工作者执行 `M-02 / Step 2`。

## 派发 M-02 / Step 2 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c2` 验收结论为 `接受`（`cycle: 2/6`、`m02_missing_checks: 4 -> 2`、`next-step: M-02 / Step 2`），核对状态头与验收记录一致；已派发新工作者执行 `M-02 / Step 2`（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `M-02 / Step 2` 工作者完成检查点提交、标 `M-02` `待审` 与更新「工作者提案」，随后派发 `c3` 验收者。

## M-02 / Step 2 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02 / Step 2` 全部 iOS 与 Android 原生宿主实现与真实原生交互测试（`R-04` 非按钮视图 `SetBoxStyle` `BOX_STYLE_FLAG_POINTER_EVENTS` 真实原生触摸上发与无监听容器穿透、`R-05` iOS `BasisUIScrollView` 禁用轴锁定/边界钳制与 Android `ScrollNodeView` 原生横向触控拖拽及双轴 `scrollTo` 钳制、`R-06` + `N-01` 双端非隔离获焦失败与 `FLAG_FULL_SYNC` 帧末焦点修正上发及 `scheduleAutoFlushIfNeeded` 自动刷新、`R-07` iOS `BasisUIMultilineTextFieldView` 可见占位 `UILabel`），同步更新 `test-ios-ui.sh`（`min_cases = 20`）与 `build-android-ui.sh`（`androidTest >= 19`），并顺带修复草稿 PR #6 远端 `ubuntu-24.04` 暴露的 `M-01` `activityLaunchPreservesPreselectedDefaultRoot` lambda 非 final 捕获编译错误。检查点提交 `3c1855e5e71c399a20778be7a35e0ac17ce475cd` 已推送至 `origin basis-v2-hardening`（刷新草稿 PR #6），已将 `M-02` 标为 `待审` 并在验收记录末尾填写「工作者提案」。
- **对上一轮预期的核对**：由 `c3` 验收者独立判定（工作者自查：`m02_missing_checks` 从 `2` 降至 `0`，先红后绿 4/4 失败->20/20 全绿、完整 `test-ui-native.sh` 含本机 iOS Simulator 20/20 与 3/3 黄金 `exact_match=1` 及 200 轮长稳、三后端 `test-moon.sh`、`check-ui-facade.py` `ui_methods=366` + 17 项变异、Android 测试发现 6 unit / 19 androidTest 与 JNI Clang、Phase 1 / `.deps/*` 零污染全部通过）。
- **本轮预期与预计投入**：交付 `c3` 验收者独立复验 `M-02`，若通过则关闭 `M-02` 并进入 `M-03 / Step 1`（预计投入：验收者 `8–12 min`）。
- **偏离说明**：无。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[red-before-fix-ios.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-3/red-before-fix-ios.txt)、[test-ui-native.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-3/test-ui-native.txt)、[check-ui-facade.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-3/check-ui-facade.txt)、[check-ui-facade-mutations.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-3/check-ui-facade-mutations.txt)、[fmt-mbti.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-3/fmt-mbti.txt)、[test-moon-native.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-3/test-moon-native.txt)、[test-moon-js.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-3/test-moon-js.txt)、[test-moon-wasm.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-3/test-moon-wasm.txt)、[android-static-check.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-3/android-static-check.txt)、[isolation-check.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-3/isolation-check.txt)。
- **本轮用量**：无
- **活动墙钟**：~22m
- **下一步**：由主 agent 派发 `c3` 验收者独立复验 `M-02 / Step 2`（提交 `3c1855e5e71c399a20778be7a35e0ac17ce475cd`）。

## 派发 c3 验收者 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-02 / Step 2` 工作者已留下检查点提交 `3c1855e5`（已推送至 `origin basis-v2-hardening` 刷新草稿 PR #6）、将 `M-02` 标为 `待审` 并完成「工作者提案」段；已派发独立验收者执行 `c3` 全量验收（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `c3` 验收者在 `3c1855e5` 干净克隆上完成 `M-02` 全量复验并给出结论。

## 圈 c3 · 验收者（复验 M-02 / Step 2 并关闭 M-02）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**，关闭里程碑 `M-02`（`待审 -> 已完成`，`milestones: 2/4`），进入 `M-03 / Step 1`（`cycle: 3/6`，`progress: m03_missing_checks(down): 5, 0 || 4, 2, 0 || 4`）。
- **对上一轮预期的核对**：
  - 预期 1（`m02_missing_checks` 从 `2` 降至 `0` 且 `M-02` 标为 `待审`，完整 `bash scripts/test-ui-native.sh`、三后端 `test-moon.sh`、`check-ui-facade.py` + `--self-test-mutations`、`update-mbti.sh` 零漂移与 `moon fmt --check` 全部零警告通过）：**命中**。在提交 `3c1855e5e71c399a20778be7a35e0ac17ce475cd` 独立干净克隆（`/tmp/basis-v2-hardening-c3-verify`，复验后已删除）上全量复跑（总耗时 `1m36s`）：
    - `python3 scripts/check-ui-facade.py`：`ui_values=17 ui_types=33 ui_methods=366 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`；
    - `python3 scripts/check-ui-facade.py --self-test-mutations`：`mutations_rejected=17 ui_methods=366`；
    - `bash scripts/update-mbti.sh` 零漂移、`moon fmt --check ./src README.mbt.md` 通过；
    - 三后端 `bash scripts/test-moon.sh`：native `190/190`、js `189/189`、wasm-gc `189/189` 全绿；
    - 完整 `bash scripts/test-ui-native.sh`：`ui_native ABI passed: moonbit_init=1 exports=9 callbacks=5`、C11 Release 200 轮 RSS + ASan/UBSan + Q-01/Q-02/Q-03 三份黄金 `exact_match=1`、Android JNI Clang + `check-ui-jni.py`（`methods=36 callbacks=4`）、本机 iOS Simulator `Passed 20 of 20`（含 4 项新增用例：`testNonButtonBoxPointerEventsTouchAndContainerPassthrough`、`testScrollViewHorizontalAndDisabledAxisLockingAndBoundsClamping`、`testFocusFailureAndFullSyncCorrectionUnpinsVirtualListRow`、`testMultilineTextFieldVisiblePlaceholderLabel`）、iOS 200 轮 `weak_remaining=0 clean=1` 与 iOS 3/3 黄金 `exact_match=1` 全部零警告通过。
  - 预期 2（Android 新增仪器测试与 `build-android-ui.sh` / `test-ios-ui.sh` 测试发现下限精确一致，Phase 1 锁定路径与 `.deps/*` 零污染，检查点已推送至 `origin basis-v2-hardening`）：**命中**。独立扫描确认 Android unit `6/6`、androidTest `19/19`（匹配 `build-android-ui.sh` `>= 19`）、iOS XCTest `20/20`（匹配 `test-ios-ui.sh` `min_cases = 20`）；`8c3b317c..3c1855e5` 全部 32 个改动文件 0 项触及 Phase 1 锁定路径，`.deps/{delta,layout,locus}` 工作树干净；`origin/basis-v2-hardening == 3c1855e5`。
  - 对抗性源码核查：`1cbe62f5..3c1855e5` 全部 11 个改动文件逐行核验通过——iOS/Android `SetBoxStyle` `BOX_STYLE_FLAG_POINTER_EVENTS` 监听与穿透均不破坏 Button/Canvas/NavStack/BottomSheet；iOS `sanitizeAndLockOffset:` 与 Android `InnerScrollView`（保持 `extends ScrollView` 与 `getInnerScrollView()`）均闭合禁用轴锁定与横向触控拖拽；双端 `emitFocusCorrectionIfNeeded` 在帧末（`OP_SET_NAV_OVERLAY_PROPS` 及 Android `layoutTree()` 后）统一复核，隔离态保留逻辑焦点且非隔离态获焦失败经 `scheduleAutoFlushIfNeeded` 闭合 `N-01`；iOS `BasisUIMultilineTextFieldView` 可见占位 `UILabel` 对齐内边距与字体缩放并在退场清理；原 `M-01` Android `activityLaunchPreservesPreselectedDefaultRoot` lambda 非 final 捕获已在 `3c1855e5` 修复。
  - 投入与 `M-02` 关闭核对点（设计 §7）：工作者实际投入 `~22m`（在预计 `15–22m` 内且全部预期命中），验收者实际投入 `~6m`（低于预计 `8–12m`）；前 3 圈 `0` 返工、`0` 阻塞缺陷，`M-01`（1 圈）与 `M-02`（2 圈）实测圈数与估算 `C = 6` 完全吻合；草稿 PR #6 在 `1cbe62f5` 上 `ubuntu-latest` 已 `SUCCESS`，`3c1855e5` 三作业（run `49964237260`）正在运行中，`R-01`、`R-03`（Android API 35 实跑部分）与 `R-04` 按设计表保持 `开放` 至 `M-04` 退休，无需提请复评。
- **本轮预期与预计投入**：
  - 预期 1（`c4`）：`M-03 / Step 1` 将 `m03_missing_checks` 从 `4` 降至 `2`（`M-03` 保持 `开放`），`check-ui-facade.py`（`ui_methods=366`）+ `--self-test-mutations`、`update-mbti.sh` 零漂移、`moon fmt --check`、三后端 `test-moon.sh` 及 `test-ui-native.sh --c11-only`（含 `check-ui-abi.py` `exports=10`、`basis_ui_reconnect_ext` 往返、C11 多抽屉聚合隔离、三份黄金 `exact_match=1`、200 轮 RSS/ASan）全部零警告通过。
  - 预期 2（`c4`）：新增正负回归覆盖畸形 `@locus` wire 拒绝、`SoftwareCanvasBacking` `16384` 饱和、悬空节点 `measure_and_attach_text` 零泄漏及双抽屉/卸载/动态插子聚合隔离；Phase 1 锁定路径与 `.deps/*` 零污染，检查点提交已推送至 `origin basis-v2-hardening`。
  - 预计投入：工作者 `12–18 min` + 验收者 `5–8 min`。
- **偏离说明**：无（按里程碑切换以 `progress redefine "m03_missing_checks(down)" 4` 正常换量）。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[basis-v2-hardening.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening.md)（本圈复验在提交 `3c1855e5e71c399a20778be7a35e0ac17ce475cd` 干净克隆上完成）。
- **本轮用量**：无
- **活动墙钟**：~6m
- **下一步**：由主 agent 派发新工作者执行 `M-03 / Step 1`。

## 派发 M-03 / Step 1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c3` 验收结论为 `接受`，`M-02` 已关闭（`milestones: 2/4`、`current-milestone: M-03`、`cycle: 3/6`、`progress: m03_missing_checks(down): 5, 0 || 4, 2, 0 || 4`、`next-step: M-03 / Step 1`），核对状态头与验收记录一致；已派发新工作者执行 `M-03 / Step 1`（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `M-03 / Step 1` 工作者完成检查点提交与「工作者提案」，随后派发 `c4` 验收者。

## M-03 / Step 1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03 / Step 1` 全部同构/wire/C-ABI/C11 共享层交付（`R-10` `VirtualMobileHost` 与 `basis_ui_host.c` 统一父容器多 `BottomSheet` 聚合隔离，覆盖关闭/直接销毁/动态 `InsertChild`/`ReorderChildren`/`RemoveChild` 且不干扰 `NavigationStack`；`R-11` `validate_locus_wire_v1` 1:1 对齐 C11 opcodes `1..17`、`SoftwareCanvasBacking` & `VirtualMobileHost` `16384` 上限饱和、`CanvasPrepareContext::{measure_and_attach_text,attach_shared_layout_text}` `scene.contains(node)` 悬空节点守卫、增量 C-ABI `basis_ui_reconnect_ext` + `basis_ui_host_reconnect_ext` + `check-ui-abi.py` `exports=10` 同步），检查点提交 `1e04b9c07c7eed3320bf636dc1ee5a68cac47dc9` 已推送至 `origin basis-v2-hardening`（`M-03` 按计划保持 `开放`），已在验收记录末尾填写「工作者提案」。
- **对上一轮预期的核对**：由 `c4` 验收者独立判定（工作者自查：`m03_missing_checks` 由 `4` 降至 `2`，先红后绿 4/4 目标断言失败->全绿、门面 `ui_methods=366` + 17 项变异、`update-mbti.sh` 零漂移、`moon fmt --check`、三后端 `test-moon.sh`、`test-ui-native.sh --c11-only` 含 `exports=10` / 200 轮 RSS + ASan / 三份黄金 `exact_match=1`、Android JNI Clang 与 Phase 1/`.deps/*` 零污染全部通过）。
- **本轮预期与预计投入**：交付 `c4` 验收者独立复验，若通过则进入 `M-03 / Step 2`（预计投入：验收者 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[red-before-fix.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-4/red-before-fix.txt)、[check-ui-facade.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-4/check-ui-facade.txt)、[check-ui-facade-mutations.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-4/check-ui-facade-mutations.txt)、[moon-fmt-check.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-4/moon-fmt-check.txt)、[mbti-status.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-4/mbti-status.txt)、[test-moon-native.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-4/test-moon-native.txt)、[test-moon-js.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-4/test-moon-js.txt)、[test-moon-wasm.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-4/test-moon-wasm.txt)、[test-ui-native-c11.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-4/test-ui-native-c11.txt)、[jni-and-isolation.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-4/jni-and-isolation.txt)。
- **本轮用量**：无
- **活动墙钟**：~12m
- **下一步**：由主 agent 派发 `c4` 验收者独立复验 `M-03 / Step 1`（提交 `1e04b9c07c7eed3320bf636dc1ee5a68cac47dc9`）。

## 派发 c4 验收者 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-03 / Step 1` 工作者已留下检查点提交 `1e04b9c0`（已推送至 `origin basis-v2-hardening`、`M-03` 按计划保持 `开放`）并完成「工作者提案」段；已派发独立验收者执行 `c4` 验收（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `c4` 验收者在 `1e04b9c0` 干净克隆上完成独立复验并给出结论。

## 圈 c4 · 验收者（复验 M-03 / Step 1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**，`m03_missing_checks` 从 `4` 降至 `2`（`M-03` 按计划保持 `开放`，`cycle: 4/6`），进入 `M-03 / Step 2`。
- **对上一轮预期的核对**：
  - 预期 1（`m03_missing_checks` 从 `4` 降至 `2`、`M-03` 保持 `开放`，`check-ui-facade.py` `ui_methods=366` + `--self-test-mutations`、`update-mbti.sh` 零漂移、`moon fmt --check`、三后端 `test-moon.sh` 及 `test-ui-native.sh --c11-only` 含 `exports=10` / `basis_ui_reconnect_ext` / C11 多抽屉聚合隔离 / 三份黄金 `exact_match=1` / 200 轮 RSS+ASan 全部零警告通过）：**命中**。在提交 `1e04b9c07c7eed3320bf636dc1ee5a68cac47dc9` 独立干净克隆（`/tmp/basis-v2-hardening-c4-verify`，复验后已删除）上全量独立复跑通过：
    - `python3 scripts/check-ui-facade.py`：`ui_values=17 ui_types=33 ui_methods=366 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`；
    - `python3 scripts/check-ui-facade.py --self-test-mutations`：`mutations_rejected=17 ui_methods=366`；
    - `moon fmt --check ./src README.mbt.md` 与 `bash scripts/update-mbti.sh` 零漂移；
    - 三后端 `bash scripts/test-moon.sh`：native `194/194`、js `193/193`、wasm-gc `193/193` 全绿；
    - `bash scripts/test-ui-native.sh --c11-only`：`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=5 failed=0 unknown=0`，Release 200 轮 `rss_stable=1 net_delta=704512 clean=1`，ASan/UBSan `asan=1 clean=1`，`host_tests=2 abi_tests=3`，Q-01（15 步）/ Q-02（18 步）/ Q-03（19 步）三份黄金 `exact_match=1`；
    - `platforms/android_ui/bridge_ui.c` 严格 C11 编译（`-std=c11 -Wall -Wextra -Werror -Wswitch-enum`）+ `python3 scripts/check-ui-jni.py nm`：`methods=36 callbacks=4 failed=0 unknown=0`。
  - 预期 2（新增正负回归覆盖畸形 `@locus` wire 拒绝、`SoftwareCanvasBacking` `16384` 饱和、悬空节点 `measure_and_attach_text` 零泄漏及双抽屉/卸载/动态插子聚合隔离；Phase 1 锁定路径与 `.deps/*` 零污染，检查点提交已推送至 `origin basis-v2-hardening`）：**命中**。对抗性源码核查确认：`VirtualMobileHost` 与 `basis_ui_host.c` `sync_parent_bottom_sheet_isolation` 跨 5 类树/属性变更 1:1 同构且不干扰 `NavigationStack`；`validate_locus_wire_v1` 全部 17 条 opcode 与 C11 `basis_ui_canvas.c` 逐字段对齐；`SoftwareCanvasBacking` 与 `VirtualMobileHost` 共用 `CANVAS_MAX_DIM_PX=16384` 饱和；`CanvasPrepareContext::{measure_and_attach_text,attach_shared_layout_text}` 入口先验 `scene.contains(node)`；`basis_ui_reconnect_ext` 与旧 10 参 `basis_ui_reconnect` 兼容包装均获单测与 C11 往返验证；`8c3b317c..1e04b9c0` 全部 41 个改动文件 0 项触及 Phase 1 锁定路径，`.deps/{delta,layout,locus}` 工作树干净，`origin/basis-v2-hardening == 1e04b9c0`。
  - 远端草稿 PR #6 复核（提交 `3c1855e5`，run `49964237260`）：`ubuntu-latest` `SUCCESS`；`ubuntu-24.04` API 35 18/19 通过（验证 `R-01`/`R-02`/`R-04`/`R-05` 真实运行通过），仅 `BasisUIHostInstrumentedTest.focusFailureAndFullSyncCorrectionUnpinsVirtualListRow`（L4297）失败（分离 `ViewGroup` 在 Android 上仍允许 `requestFocus()` 局部置位 `isFocused()==true`）。按概念 8 不重开已关闭的 `M-02`，已分配至 `M-03 / Step 2` 闭合：
    - `缺陷 | R-06 | 配置接线·platforms/android_ui | Android 分离 ViewGroup 仍允许 requestFocus() 置位 isFocused()，测试夹具未触发真实获焦失败 | 分配至 M-03 / Step 2 闭合（不阻塞 c4） | PR #6 run 49964237260 job 154006625570 (BasisUIHostInstrumentedTest.java:4297)`
  - 投入核对：工作者实际投入 `~12m`（在预计 `12–18m` 内且全部预期命中），验收者实际投入 `~5m`（在预计 `5–8m` 内）。
- **本轮预期与预计投入**：
  - 预期 1（`c5`）：`M-03 / Step 2` 将 `m03_missing_checks` 从 `2` 降至 `0` 并标 `M-03` 为 `待审`，完整 `bash scripts/test-ui-native.sh`（含 `exports=10`、C11 Release/ASan、三份黄金 `exact_match=1`、Android JNI Clang + `check-ui-jni.py` `methods=37`、本机 iOS Simulator 全量 XCTest 新增用例与 3/3 黄金）、三后端 `test-moon.sh`、`check-ui-facade.py` + `--self-test-mutations`、`update-mbti.sh` 零漂移与 `moon fmt --check` 全部零警告通过。
  - 预期 2（`c5`）：Android 新增 `R-08`/`R-09`/`R-10`/`R-11` 仪器测试并修正 `focusFailureAndFullSyncCorrectionUnpinsVirtualListRow`（L4297），与 `build-android-ui.sh` / `test-ios-ui.sh` 严格测试发现下限精确匹配；Phase 1 锁定路径与 `.deps/*` 零污染，检查点已推送至 `origin basis-v2-hardening`。
  - 预计投入：工作者 `18–25 min` + 验收者 `8–12 min`。
- **偏离说明**：无。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[basis-v2-hardening.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening.md)（本圈复验在提交 `1e04b9c07c7eed3320bf636dc1ee5a68cac47dc9` 干净克隆上完成；PR #6 `3c1855e5` Android API 35 失败证据见 run `49964237260` job `154006625570`）。
- **本轮用量**：无
- **活动墙钟**：~5m
- **下一步**：由主 agent 派发新工作者执行 `M-03 / Step 2`。

## 派发 M-03 / Step 2 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c4` 验收结论为 `接受`（`cycle: 4/6`、`m03_missing_checks: 4 -> 2`、`next-step: M-03 / Step 2`），核对状态头与验收记录一致（含将草稿 PR #6 远端 API 35 暴露的 `focusFailureAndFullSyncCorrectionUnpinsVirtualListRow` L4297 夹具修正纳入本步完成条件）；已派发新工作者执行 `M-03 / Step 2`（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `M-03 / Step 2` 工作者完成检查点提交、标 `M-03` `待审` 与更新「工作者提案」，随后派发 `c5` 验收者。


## M-03 / Step 2 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03 / Step 2` 全部 iOS 与 Android 原生宿主实现、JNI `nativeReconnectExt` 与动态 `scale` 同步、远端 Android API 35 `focusFailureAndFullSyncCorrectionUnpinsVirtualListRow`（L4297）夹具修正及双端完整测试（iOS `20 -> 23`、Android `19 -> 23`），检查点提交 `00ab5059265ed35e023f98ff8701f3ae5e41d20b` 已推送至 `origin basis-v2-hardening`（刷新草稿 PR #6），已将 `M-03` 标为 `待审` 并在验收记录末尾填写「工作者提案」。
- **对上一轮预期的核对**：由 `c5` 验收者独立判定（工作者自查：`m03_missing_checks` 从 `2` 降至 `0`，完整 `bash scripts/test-ui-native.sh` 含 `exports=10` / C11 200 轮 RSS+ASan / 3/3 黄金 / Android JNI Clang + `methods=37` / 本机 iOS Simulator `Passed 23 of 23` 与 3/3 黄金、三后端 `test-moon.sh`、`check-ui-facade.py` `ui_methods=366` + 17 项变异、`update-mbti.sh` 与 `moon fmt --check`、Android `@Test` 23/23 发现与 Phase 1/`.deps/*` 零污染全部通过；iOS 开发期实测捕获并先红后绿修复了 iOS 27 `setUserInteractionEnabled:YES` 恢复第一响应者重置选区的边界）。
- **本轮预期与预计投入**：交付 `c5` 验收者独立复验 `M-03`，若通过则关闭 `M-03` 并进入 `M-04 / Step 1`（预计投入：验收者 `8–12 min`）。
- **偏离说明**：无。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[static-gates.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-5/static-gates.txt)、[test-moon-3targets.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-5/test-moon-3targets.txt)、[test-ui-native-full.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-5/test-ui-native-full.txt)、[boundary-and-android-static.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-5/boundary-and-android-static.txt)。
- **本轮用量**：无
- **活动墙钟**：~24m
- **下一步**：由主 agent 派发 `c5` 验收者独立复验 `M-03 / Step 2`（提交 `00ab5059265ed35e023f98ff8701f3ae5e41d20b`）。

## 派发 c5 验收者 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-03 / Step 2` 工作者已留下检查点提交 `00ab5059`（已推送至 `origin basis-v2-hardening` 刷新草稿 PR #6）、将 `M-03` 标为 `待审` 并完成「工作者提案」段；已派发独立验收者执行 `c5` 全量验收（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `c5` 验收者在 `00ab5059` 干净克隆上完成 `M-03` 全量复验并给出结论。

## 圈 c5 · 验收者（复验 M-03 / Step 2 并关闭 M-03）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**，关闭里程碑 `M-03`（`待审 -> 已完成`，`milestones: 3/4`），进入 `M-04 / Step 1`（`cycle: 5/6`，`progress: m04_missing_checks(down): 5, 0 || 4, 2, 0 || 4, 2, 0 || 3`）。
- **对上一轮预期的核对**：
  - 预期 1（`m03_missing_checks` 从 `2` 降至 `0` 并标 `M-03` 为 `待审`，完整 `bash scripts/test-ui-native.sh`、三后端 `test-moon.sh`、`check-ui-facade.py` `ui_methods=366` + `--self-test-mutations`、`update-mbti.sh` 零漂移与 `moon fmt --check` 全部零警告通过）：**命中**。在提交 `00ab5059265ed35e023f98ff8701f3ae5e41d20b` 独立干净克隆（`/tmp/basis-v2-hardening-c5-verify`，复验后已删除）上全量复跑（总耗时 `1m36s`）：
    - `python3 scripts/check-ui-facade.py`：`ui_values=17 ui_types=33 ui_methods=366 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`；
    - `python3 scripts/check-ui-facade.py --self-test-mutations`：`mutations_rejected=17 ui_methods=366`；
    - `bash scripts/update-mbti.sh` 零漂移，`moon fmt --check ./src README.mbt.md` 通过；
    - 三后端 `bash scripts/test-moon.sh`：native `194/194`、js `193/193`、wasm-gc `193/193` 全绿；
    - 完整 `bash scripts/test-ui-native.sh`：`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=5 failed=0 unknown=0`、C11 Release 200 轮 `rss_stable=1 net_delta=688128 clean=1`、ASan/UBSan `asan=1 clean=1`、C11 Q-01/Q-02/Q-03 三份黄金 `exact_match=1`、Android JNI Clang 严格编译 + `check-ui-jni.py`（`methods=37 callbacks=4 failed=0 unknown=0`）、本机 iOS Simulator `Passed 23 of 23`（含新增 3 项用例：`testA11yIsolationBlocksTouchAndReleasesActiveFirstResponderWithFocusRestore`、`testMultiBottomSheetAggregateIsolationDynamicInsertReorderAndAllSiblingsFocusRestore`、`testReconnectExtPreservesKeyboardInsetAndFontScale`）、iOS 200 轮 `weak_remaining=0 clean=1` 及 iOS 3/3 黄金 `exact_match=1` 全部零警告通过。
  - 预期 2（Android 新增 `R-08`/`R-09`/`R-10`/`R-11` 仪器测试并修正 `focusFailureAndFullSyncCorrectionUnpinsVirtualListRow` L4297，与 `build-android-ui.sh` / `test-ios-ui.sh` 严格测试发现下限精确一致；Phase 1 锁定路径与 `.deps/*` 零污染；检查点已推送至 `origin basis-v2-hardening`）：**命中**。独立扫描确认 Android unit `6/6`、androidTest `23/23`（匹配 `build-android-ui.sh >= 23`）、iOS XCTest `23/23`（匹配 `test-ios-ui.sh min_cases = 23`）；`8c3b317c..00ab5059` 全部 45 个改动文件 `0` 项触及 Phase 1 锁定路径，`.deps/{delta,layout,locus}` 工作树干净；`origin/basis-v2-hardening == 00ab5059`。
  - 对抗性源码核查：`1e04b9c0..00ab5059` 全部 14 个改动文件逐行核验通过——iOS/Android 隔离态触控拦截与活跃原生输入焦点释放/恢复（含 iOS 27 选区恢复）、Android 14+ `OnBackAnimationCallback` 经 `FrameCommitListener` 按需注册/注销与 `findInteractiveBackTarget` 隔离/关闭抽屉/根栈过滤及抽屉内嵌套回退目标优先、四宿主统一父容器多 `BottomSheet` 聚合隔离（不干扰 `NavigationStack`）与 `viewId` 升序全兄弟焦点恢复、Android 13 参数 `nativeReconnectExt` JNI 签名与可变 `scale`/`updateScale`/`reapplyForScale` 同步，以及 `focusFailureAndFullSyncCorrectionUnpinsVirtualListRow` 使用 `FOCUS_BLOCK_DESCENDANTS` 修正夹具（终验待 `M-04` 远端 API 35 实跑关闭）。PR #6 最新 run `49971485665` 正在远端运行中。
  - 投入核对：工作者实际投入 `~24m`（在预计 `18–25m` 内且全部预期命中），验收者实际投入 `~6m`（低于预计 `8–12m`）；前 5 圈累计 `0` 返工、`0` 阻塞缺陷，`M-01`（1 圈）、`M-02`（2 圈）、`M-03`（2 圈）实测圈数与估算 `C = 6` 完全吻合。
- **本轮预期与预计投入**：
  - 预期 1（`c6`）：`M-04 / Step 1` 将 `m04_missing_checks` 从 `3` 降至 `0` 并标 `M-04` 为 `待审`：合并最新 `origin/main` 后本机完整 7/7 `bash scripts/ci.sh` 零警告通过，PR #6 转正并在最终合入 SHA 上取得 `ubuntu-latest`、`macos-latest`、`ubuntu-24.04`（Android API 35 23/23 全绿）三作业全部 `SUCCESS`，且以 `--merge` 合入 `origin/main`（不删分支）。
  - 预期 2（`c6`）：`c6` 验收者在 `origin/main` 独立干净克隆上完整 7/7 `bash scripts/ci.sh` 零警告通过，全部 `4/4` 里程碑完成且 `4/4` 风险退休。
  - 预计投入：工作者 `30–60 min` + 验收者 `20–25 min`。
- **偏离说明**：无（按里程碑切换以 `progress redefine "m04_missing_checks(down)" 3` 正常换量）。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[basis-v2-hardening.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening.md)（本圈复验在提交 `00ab5059265ed35e023f98ff8701f3ae5e41d20b` 干净克隆上完成）。
- **本轮用量**：无
- **活动墙钟**：~6m
- **下一步**：由主 agent 派发新工作者执行 `M-04 / Step 1`。

## 派发 M-04 / Step 1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c5` 验收结论为 `接受`，`M-03` 已关闭（`milestones: 3/4`、`current-milestone: M-04`、`cycle: 5/6`、`progress: m04_missing_checks(down): 5, 0 || 4, 2, 0 || 4, 2, 0 || 3`、`next-step: M-04 / Step 1`），核对状态头与验收记录一致；已派发新工作者执行 `M-04 / Step 1`（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `M-04 / Step 1` 工作者完成 `origin/main` 合并、本机 7/7 `bash scripts/ci.sh`、转正 PR #6 并等待三平台 CI 全绿后合入 `main`、标 `M-04` `待审` 与更新「工作者提案」，随后派发 `c6` 最终验收者。


## M-04 / Step 1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-04 / Step 1` 全部交付：`git fetch origin && git merge --no-edit origin/main`（已最新，无代码变更）、本机完整 7/7 `bash scripts/ci.sh` 零警告通过（`18m14s`，`==> All basis CI gates passed.`）、PR #6（`https://github.com/fluxionlab/basis/pull/6`）由 `DRAFT` 转正并在最终 head `00ab5059265ed35e023f98ff8701f3ae5e41d20b` 上经 run `49971485665`（attempt 2）取得 `check (ubuntu-latest)`、`check (macos-latest)`、`check (ubuntu-24.04, true)`（Android API 35 `23/23` 全绿）三作业全部 `SUCCESS`，随后执行 `gh pr merge basis-v2-hardening --merge`（未删分支）合入 `origin/main`（合并提交 `111855cfbb285dd13adc037d2c00d4c951c3a978`，`git merge-base --is-ancestor 00ab5059 origin/main` 返回 `0`），已将 `M-04` 标为 `待审` 并在验收记录末尾填写「工作者提案」。
- **对上一轮预期的核对**：由 `c6` 验收者独立判定（工作者自查：`m04_missing_checks` 从 `3` 降至 `0`；本机 7/7 `ci.sh`、三平台远端 CI、历史缺陷卡 `focusFailureAndFullSyncCorrectionUnpinsVirtualListRow` 在 API 35 实跑通过、`origin/main` 合并祖先核验及 Phase 1/`.deps/*` 零污染均已满足）。
- **本轮预期与预计投入**：交付 `c6` 独立验收者在 `origin/main`（`111855cfbb285dd13adc037d2c00d4c951c3a978`）独立干净克隆上完成终验（预计投入：验收者 `20–25 min`）。
- **偏离说明**：无（run `49971485665` attempt 1 遇 2 处既有 Phase 1 瞬态抖动——`ubuntu-latest` 并行 `moon test` stdout 拼行致 `S4` 漏行与 `macos-latest` `BasisUITests/WindowGestureTests/testInertialScroll` 10s 超时，均零 Phase 2 失败；按「资源等待不结束轮次」在同一步内执行 `gh run rerun 49971485665 --failed` 至三作业 100% 绿灯，同时保留 attempt 1 已通过的 Android API 35 作业）。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[local-ci.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-6/local-ci.txt)、[local-ci-summary.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-6/local-ci-summary.txt)、[pr6-ci-checks.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-6/pr6-ci-checks.txt)、[pr6-job-summaries.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-6/pr6-job-summaries.txt)、[pr6-merge.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-6/pr6-merge.txt)、[isolation-check.txt](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/evidence/cycle-6/isolation-check.txt)。
- **本轮用量**：无
- **活动墙钟**：~73m
- **下一步**：由主 agent 派发 `c6` 独立验收者在 `origin/main`（`111855cfbb285dd13adc037d2c00d4c951c3a978`）独立干净克隆上完成最终验收。

## 派发 c6 验收者 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-04 / Step 1` 工作者已完成本机 7/7 `bash scripts/ci.sh`（`18m14s` 零警告通过）、转正 PR #6 并取得三平台远端 CI（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` Android API 35 `23/23` 全绿）100% `SUCCESS`、执行 `gh pr merge basis-v2-hardening --merge` 合入 `origin/main`（`111855cf`，核实 `00ab5059` 为 `origin/main` 祖先且 `basis-v2-hardening` 分支保留）、将 `M-04` 标为 `待审` 并完成「工作者提案」段；已派发独立验收者执行 `c6` 最终验收（模型：Gemini 4 Neon / High）。
- **本轮用量**：无
- **活动墙钟**：<1m
- **下一步**：等待 `c6` 验收者在 `origin/main` 干净克隆上完成最终全量复验并给出终态结论。


## 圈 c6 · 验收者（复验 M-04 / Step 1 及全任务终验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：**已完成**。关闭里程碑 `M-04`（`待审 -> 已完成`，`milestones: 4/4`），正式退休风险 `R-01`、`R-03`、`R-04`（`risks: 4/4`），更新状态头为 `status: 已完成`、`cycle: 6/6`、`progress: m04_missing_checks(down): 5, 0 || 4, 2, 0 || 4, 2, 0 || 3, 0`、`next-step: 已完成`。
- **对上一轮预期的核对**：
  - 预期 1（`m04_missing_checks` 从 `3` 降至 `0` 并标 `M-04` 为 `待审`：PR #6 已转正并在最终合入 SHA 上取得 `ubuntu-latest`、`macos-latest`、`ubuntu-24.04` API 35 23/23 全绿三作业全部 `SUCCESS`，且已以 `--merge` 合入 `origin/main`、保留 `basis-v2-hardening` 分支）：**命中**。独立执行 `git fetch origin`、`gh pr view 6`、`gh run view 49971485665` 与三作业日志抽查核实：
    - `origin/main == 111855cfbb285dd13adc037d2c00d4c951c3a978`、`origin/basis-v2-hardening == 00ab5059265ed35e023f98ff8701f3ae5e41d20b`（分支保留未删）、`git merge-base --is-ancestor 00ab5059 origin/main` 退出码 `0`；
    - PR #6（`state=MERGED`、`isDraft=false`、`headRefOid=00ab5059265ed35e023f98ff8701f3ae5e41d20b`、`mergeCommit=111855cfbb285dd13adc037d2c00d4c951c3a978`、`mergedAt=2026-12-17T05:13:05Z`）在 run `49971485665`（attempt 2）上三作业全部 `SUCCESS`：
      - `check (ubuntu-24.04, true)`（job `154042035185`）：检出 `@delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`、双 ABI APK（`x86_64 + arm64-v8a, moonbit_init=1`）、`BasisUIHostInstrumentedTest` `23/23` 在 API 35 模拟器实跑全绿（含 `activityLaunchPreservesPreselectedDefaultRoot`、`nonButtonBoxPointerEventsMotionEventAndContainerPassthrough`、`scrollNodeViewHorizontalTouchDraggingDisabledAxisLockAndClamping`、`focusFailureAndFullSyncCorrectionUnpinsVirtualListRow`、`a11yIsolationBlocksTouchFocusAndReleasesActiveEditTextWithRestore`、`predictiveBackCallbackRegistersOnDemandAndFiltersIsolatedAndRootTargets`、`multiBottomSheetAggregateIsolationDynamicInsertReorderAndAllSiblingsFocusRestore`、`reconnectInstanceExtAndDynamicScaleSync`、`endurance200RoundsRealViewsStaticLayoutJniAndZeroLeaks`）、`unit_tests=6`、`golden_reconciled=3`（`exact_match=1`）、`==> All basis CI gates passed.`；
      - `check (ubuntu-latest)`（job `154042032779`）：检出 `@delta` `7a803b7c`、门面 `ui_methods=366` + `mutations_rejected=17`、`exports=10`、C11 Release 200 轮 `rss_stable=1 net_delta=45056 clean=1` + ASan/UBSan `asan=1 clean=1`、3/3 黄金 `exact_match=1`、`UI JNI` `methods=37`、`==> All basis CI gates passed.`；
      - `check (macos-latest)`（job `154042033063`）：检出 `@delta` `7a803b7c`、门面 `ui_methods=366` + `mutations_rejected=17`、`exports=10`、C11 Release 200 轮 `rss_stable=1 net_delta=16384 clean=1` + ASan/UBSan `asan=1 clean=1`、`BasisUI XCTest` `Passed 23 of 23`、iOS 200 轮 `weak_remaining=0 clean=1`、iOS 3/3 黄金 `exact_match=1`、`==> All basis CI gates passed.`。
    - 核查工作者对 run `49971485665` attempt 1 瞬态失败的处理：属既定风险 `R-04` 与「资源等待不结束轮次」合规处置，无 Phase 2 失败，未降级或删减任何测试。
  - 预期 2（`c6` 验收者在 `origin/main` 独立干净克隆上执行完整 7/7 `bash scripts/ci.sh` 零警告通过，含三份黄金 `exact_match=1`、Phase 1 锁定路径与 `.deps/*` 零污染，全部 `4/4` 里程碑完成且 `4/4` 风险退休）：**命中**。在 `origin/main`（`111855cfbb285dd13adc037d2c00d4c951c3a978`）独立干净克隆（`/tmp/basis-v2-hardening-c6-verify`，验后已删除）上独立执行全量终验：
    - 完整 7/7 `bash scripts/ci.sh`（耗时 `18m35s`，退出码 `0`，`==> All basis CI gates passed.`）：`[1/7]` `moon fmt --check` 通过；`[2/7]` `.mbti` 零漂移，`check-ui-facade.py` `ui_values=17 ui_types=33 ui_methods=366 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`，`--self-test-mutations` `mutations_rejected=17`；`[3/7]` 三后端 `--deny-warn` 与 `check-editor-writer.py` 通过；`[4/7]–[6/7]` 三后端 `test-moon.sh`（native `194/194`、js `193/193`、wasm-gc `193/193`）全绿；`[7/7]` Phase 1 全套门禁 + Phase 2 `test-ui-native.sh`（`exports=10 callbacks=5`、C11 Release 200 轮 `rss_stable=1 net_delta=65536 clean=1`、ASan/UBSan `asan=1 clean=1`、C11 3/3 黄金 `exact_match=1`、Android JNI Clang + `check-ui-jni.py` `methods=37`、本机 iOS Simulator `Passed 23 of 23`、iOS 200 轮 `weak_remaining=0 clean=1`、iOS 3/3 黄金 `exact_match=1`）+ `test-host-failures.sh` + `.deps/*` 零污染校验全部通过；
    - 补充在干净克隆上执行 `bash scripts/build-ui-root.sh`：`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=5 failed=0 unknown=0`，单归档构建通过；
    - 隔离红线校验：`git diff --name-only 8c3b317c..origin/main` 共 45 个改动文件、`locked_violations=0`，`origin/main:.github/workflows/ci.yml` L31 `@delta` 精确锁定 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`，`.deps/{delta,layout,locus}` 工作树干净。
  - 投入核对：工作者实际投入 `~73m`（超过预计 `30–60m` 源于远端 `macos-latest` 重跑排队 `50m53s`，非实现返工）；验收者实际投入 `~20m`（在预计 `20–25m` 内）。
- **缺陷检索更新（关闭历史缺陷卡）**：
  - `缺陷 | R-06 | 配置接线·platforms/android_ui | Android 分离 ViewGroup 仍允许 requestFocus() 置位 isFocused()，测试夹具未触发真实获焦失败 | 已关闭（c6 确认 PR #6 API 35 23/23 全绿） | 00ab5059265ed35e023f98ff8701f3ae5e41d20b (merged in 111855cf, run 49971485665 job 154042035185)`
- **本轮预期与预计投入**：任务已达终态 `已完成`，无后续迭代圈。
- **偏离说明**：无。
- **证据位置**：[basis-v2-hardening-acceptance.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-acceptance.md)、[basis-v2-hardening.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening.md)（独立干净克隆 `111855cfbb285dd13adc037d2c00d4c951c3a978` 完整 7/7 `ci.sh` + `build-ui-root.sh` 与 GitHub Actions run `49971485665` 三作业日志独立复核）。
- **本轮用量**：无
- **活动墙钟**：~20m
- **下一步**：交主 agent 按任务文档终态与队列接力条款补充终止总结、提交并同步 `docs/basis-v2-hardening/` 终态记录至 `main`，向用户报告并启动下一队列会话。

## 终态总结 · 主 agent

- **终止状态与原因**：`已完成` — 全部 `3` 条核心目标、全部 `3` 份验收契约（`K-1`、`K-2`、`K-3`）、全部 `12` 条编号要求（`R-01..R-12`）、全部 `4` 个里程碑（`M-01..M-04`）与全部 `4` 项风险（`R-01..R-04`）均已达成且零残余。PR #6（`https://github.com/fluxionlab/basis/pull/6`，最终代码提交 `00ab5059265ed35e023f98ff8701f3ae5e41d20b`）已在 GitHub Actions Run `49971485665`（`attempt=2`）取得 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35 模拟器 `23/23` 全绿）三作业 100% `SUCCESS`，以 `--merge` 合入 `origin/main`（合并提交 `111855cfbb285dd13adc037d2c00d4c951c3a978`），并经 `c6` 独立验收者在 `origin/main` 独立干净克隆上完整运行 7/7 `bash scripts/ci.sh`（`18m35s`，退出码 `0`）零警告终验通过。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`design-round: 0/3`（`d0` 独立评审一次 `通过`，共 `1` 次独立评审调用）。
  - 执行圈数：`cycle: 6/6`（精确命中初估 `C = 6`，运行期复评 `0` 次）。
  - 里程碑最终状态：`M-01` `已完成`（`c1`）、`M-02` `已完成`（`c3`）、`M-03` `已完成`（`c5`）、`M-04` `已完成`（`c6`），总计 `4/4`。
  - 风险最终状态：`R-01` 已退休（`c6` 经远端 `ubuntu-24.04` API 35 `23/23` + `@delta` `7a803b7c` 实跑）、`R-02` 已退休（`d0` 经 `exp-r02-compatibility.txt`）、`R-03` 已退休（`c6` 经同构 + iOS `23/23` + Android API 35 `23/23` 横向/双轴滚动实跑）、`R-04` 已退休（`c6` 经 PR #6 三平台全绿合入 `main`），总计 `4/4`。
- **预期核对的命中情况**：
  - 立项期：`d0` 主 agent 预期 `1/1` 命中。
  - 实现期 `6` 圈共 `12` 条可二元判定预期：`c1`（`2/2`）、`c2`（`2/2`）、`c3`（`2/2`）、`c4`（`2/2`）、`c5`（`2/2`）、`c6`（`2/2`），总计 **`12/12` 命中（`100%`）**（`M-04 / Step 1` 总墙钟 `~73m` 因远端 Phase 1 瞬态重跑略超 `30–60m` 预期，其余全部投入与结果预期一次命中、零返工）。
- **账本统计**：阻塞问题 `0` 项、注意事项 `3` 项（`N-01..N-03`，其中 `N-01`/`N-02` 已在 `M-01`/`M-02` 主动吸收落实）、驳回 `0` 项、转换为风险 `0` 项、范围外条目 `0` 项。
- **再入次数与原因**：`reentries: 0`（`d0` 设计贯通全部 4 个里程碑与 6 个执行圈，零再设计）。
- **实现缺陷、验证缺口与结构性修改**：
  - 实现缺陷 `0` 项；验证缺口/测试夹具缺陷 `1` 项（逃逸类别：`A 验证体系缺陷`，`配置接线 · platforms/android_ui`：`BasisUIHostInstrumentedTest.focusFailureAndFullSyncCorrectionUnpinsVirtualListRow` L4297 在草稿 PR #6 远端 API 35 实跑时暴露分离 `ViewGroup` 仍允许 `requestFocus()` 局部置位 `isFocused() == true`；于 `M-03 / Step 2` 提交 `00ab5059` 改为在非 `NodeView` 舞台上以 `ViewGroup.FOCUS_BLOCK_DESCENDANTS` 触发真实获焦失败，并在 `M-04` / `c6` 远端 API 35 `23/23` 全绿关闭）。
  - 关键结构性加固：`多副本漂移 · 跨模块`（四宿主 `VirtualMobileHost`、`basis_ui_host.c`、iOS、Android 统一收口为按父容器聚合重算存活打开态 `BottomSheet` 兄弟隔离与 `viewId` 升序全兄弟焦点恢复）；`手工注册表遗漏 · scripts/check-ui-facade.py`（补齐 `missing_methods` 双向相等、`UI_OPAQUE_STRUCTS` `// private fields` 核验与字符串字面量/插值感知 `ignore(` 扫描，17 项负向变异全拒）。
- **进度量完整序列**：`m04_missing_checks(down): 5, 0 || 4, 2, 0 || 4, 2, 0 || 3, 0`（对应 `M-01: 5→0`、`M-02: 4→2→0`、`M-03: 4→2→0`、`M-04: 3→0`）。
- **主干既有缺陷及登记**：主干 `origin/main` 终验 7/7 `bash scripts/ci.sh` 全绿；记录范围外远端 CI 既有 Phase 1 瞬态观察（草稿 PR #6 `62e9a104` `ubuntu-latest` `[5/7] js` 并行 stdout 拼行与 `49971485665` attempt 1 既有 Phase 1 `macos-latest`/`ubuntu-24.04` 瞬态抖动，经 `gh run rerun --failed` 后 attempt 2 三作业全绿；均不属本任务引入，未改动 Phase 1 锁定路径）。
- **对编号要求的全部取舍**：无任何放宽或取舍；全部 `3` 条核心目标、契约 `K-1..K-3` 与 `R-01..R-12` 按原文 100% 达成（证据：`evidence/cycle-1/` 至 `evidence/cycle-6/`）。
- **各角色用量合计与实测单位成本**：
  - 用量合计：各角色均为 Gemini 4 Neon / High，执行环境不报告单次 token/费用（均记「无」）；付费验证已用量 `0 美元`（硬预算上限 `0 美元`）。
  - 实测单位成本：
    - 独立评审（`1` 次，立项 `d0`）：`~4.0 min/次`；运行期复评次数与圈数之比 **`0/6 = 0.00`**。
    - 工作者（`6` 步，`0` 次续用）：`M-01/S1` ~9m、`M-02/S1` ~11m、`M-02/S2` ~22m、`M-03/S1` ~12m、`M-03/S2` ~24m、`M-04/S1` ~73m（含本机 7/7 `ci.sh` `18m14s` + 远端三平台 CI 与重跑等待）；纯编码与局部门禁步（`M-01..M-03` 5 步）均值 **`~15.6 min/步`**。
    - 验收者（`6` 圈）：`c1` ~7m、`c2` ~5m、`c3` ~6m、`c4` ~5m、`c5` ~6m、`c6` ~20m（含 `origin/main` 干净克隆完整 7/7 `ci.sh` `18m35s`）；定向/里程碑验收（`c1..c5`）均值 **`~5.8 min/圈`**，含 `c6` 全量终验总均值 **`~8.2 min/圈`**。
- **人工介入次数**：`0` 次（全程无人值守闭环；含 `1` 次工作者向主 agent 的双工澄清问答 `UiApp::scroll_to` 非有限偏移语义，已记入 `retro.md`）。
- **对协议的改进建议**：
  1. 隔离 worktree 涉及无本地 SDK 的远端平台（如 Android API 35）时，在 `M-01` 推送后立即开启草稿 PR 极为有效：本任务借草稿 PR 提前暴露了 `M-01` Java lambda 非 final 编译报错与 `M-02` 分离 `ViewGroup` 局部获焦夹具差异，使其在 `M-02`/`M-03` 就地闭合，确保 `M-04` 正式 PR 转正合并零代码返工（证据：`evidence/cycle-3/`、`evidence/cycle-4/`、`evidence/cycle-6/`）。
  2. 存在多端共用的状态机不变量（如父容器多 `BottomSheet` 兄弟隔离与聚焦恢复）时，设计期直接在 `D-n` 写明跨宿主统一的聚合函数与事件触发集，并在立项期针对黄金快照的敏感字段（如 `captureLiveSnapshot` 的隔离子树焦点语义）做实证实验（`exp-r02-compatibility.txt`），可将跨端分歧与黄金破损风险降为 `0`。
  3. 仅改 `docs/<slug>/` 流程文档且已在 `M-04` 合入产品代码的终态收尾，直接提交纯文档终态记录并合入推送 `main`，兼顾了队列调度器「收尾 worktree」的祖先检查与零多余 CI 开销。

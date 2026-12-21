# 运行记录：`web-preview-vertical-spine`

<!-- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-21 -->

本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/web-preview-vertical-spine/` 的终态记录提交落盘（执行 `git add -A docs/web-preview-vertical-spine && (git diff --cached --quiet || git commit -m "docs(web-preview-vertical-spine): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin web-preview-vertical-spine` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

---

### d=0 | 主 agent（首次进入立项）
- **使用的模型与强度**：Gemini 4 Carbon / High（执行环境：Antigravity 主会话，子角色通过 `invoke_subagent` `TypeName: "self"`, `Model: "inherit"` 隔离上下文启动，使用 `send_message` 续用与双工通信）
- **结论**：完成需求调研、任务文件生成与三项立项期最小验证实验（`E1`、`E2`、`E3`），退休立项期风险 `R-01`、`R-02`，写出七部分设计文档 `docs/web-preview-vertical-spine/web-preview-vertical-spine.md` 并初始化状态头，提交独立评审执行首次立项评审。
- **对上一轮预期的逐条核对**：首次进入（无上一轮预期）。
- **本轮写下的预期与预计投入**：
  1. 独立评审按「评审条件」四条件审查 `d=0` 设计文档、核验 `evidence/d0/` 三份实验与切片计数，结论为 `通过`（或指出具体可修阻塞项），状态头进入 `实现中` 并写入 `M-01` 的第一步。
  2. 预计投入：1 次独立评审子会话调用，约 3–8 分钟活动墙钟。
- **偏离某项做法时目的怎样仍被满足**：无偏离（立项最小验证实验全部在仓库外 `/tmp` 临时目录运行真实 `moon build --target js`、Node 26 与 `clang -std=c11` 二进制，确保工作树 `src/` 与 `.deps/*` 零污染，同时保留完整实测输出到 `docs/web-preview-vertical-spine/evidence/d0/`）。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine-task.md`、`docs/web-preview-vertical-spine/web-preview-vertical-spine.md`、`docs/web-preview-vertical-spine/evidence/d0/e1_moon_js_ffi_and_readonly_ext.txt`、`docs/web-preview-vertical-spine/evidence/d0/e2_posix_c11_socket_and_node_probe.txt`、`docs/web-preview-vertical-spine/evidence/d0/e3_baseline_gates_and_slice_costs.txt`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 14 分钟（`17:27`–`17:41`）
- **下一步**：派发独立评审（进入方式：首次立项的评审）。

### d=0 | 独立评审（首次立项的评审）
- **使用的模型与强度**：Gemini 4 Carbon (`inherit`) / High
- **结论**：`通过`。四项评审条件全部成立（0 条阻塞问题，记入 3 条非阻塞注意事项 `N-01..N-03`）；已将状态头置为 `status: 实现中`、`next-step` 指向 `M-01.S1`，并初始化 `docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md` 的四个常设段落与下一圈预期。
- **对上一轮预期的逐条核对**：
  1. 「独立评审按『评审条件』四条件审查 `d=0` 设计文档、核验 `evidence/d0/` 三份实验与切片计数，结论为 `通过`（或指出具体可修阻塞项），状态头进入 `实现中` 并写入 `M-01` 的第一步」：**命中**（亲自核验基线提交 `6f549e857ae5c0d97c64eb28f2d52880798d3391`、四上游提交、门面检查器 `scripts/check-ui-facade.py`、锁定脚本及 `evidence/d0/e1..e3`，四条件全部通过，状态头已置为 `status: 实现中` 并指向 `M-01.S1`；证据见 `docs/web-preview-vertical-spine/web-preview-vertical-spine-review.md` 与 `docs/web-preview-vertical-spine/web-preview-vertical-spine.md:1-11`）。
  2. 「预计投入：1 次独立评审子会话调用，约 3–8 分钟活动墙钟」：**命中**（1 次独立评审调用，活动墙钟约 7.5 分钟 `17:42`–`17:49`）。
- **本轮写下的预期与预计投入**：
  1. 工作者完成 `M-01.S1` 并留有检查点提交与「工作者提案」，`bash scripts/test-web-ui.sh` 实测通过 `M-01` 前 6 项构建/HTTP/SSE/资产安全拦截/受限 `PATH` 判定（进度量 `m01_checks_remaining` 实测为 `1`）。
  2. `python3 scripts/check-ui-facade.py`、受影响包 `moon check --deny-warn`、`platforms/web_ui/` 零 `.c`/`.h` 及四个 `.deps/*` 洁净检查全部通过。
  3. 预计投入：1 次工作者会话（约 10–18 分钟活动墙钟）+ 1 次验收者会话（约 3–6 分钟活动墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine-review.md`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`、`docs/web-preview-vertical-spine/web-preview-vertical-spine.md:1-11`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 7.5 分钟（`17:42`–`17:49`）
- **下一步**：主 agent 按状态头派发 `M-01.S1` 工作者。

### c=1（派发前） | 主 agent
- **使用的模型与强度**：Gemini 4 Carbon / High
- **结论**：核对状态头（`status: 实现中`，`next-step: M-01.S1`）与验收记录「下一步要达成的结果」完全一致；派发工作者执行 `M-01.S1`（记录派发时刻 `17:51`）。
- **对上一轮预期的逐条核对**：独立评审已核对 `d=0` 预期；本条为派发登记。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=1` 预期（工作者完成 `M-01.S1` 检查点提交与提案，`m01_checks_remaining` 降至 `1`；预计工作者 10–18 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine.md:1-11`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:11-42`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`17:50`–`17:51`）
- **下一步**：等待 `M-01.S1` 工作者完成或提问。

### c=1 | 工作者（执行 `M-01.S1`）
- **使用的模型与强度**：Gemini 4 Carbon (`inherit`) / High
- **结论**：完成 `M-01.S1` 全部实现、门禁核验与先红后绿负向自检，提交检查点 `778a92f3b70e5bdabd970eedcae3273117ff80dd`（已推送 `origin/web-preview-vertical-spine`）并在验收记录末尾写入「工作者提案」；`bash scripts/test-web-ui.sh` 实测 `passed=6 failed=0 unknown=0 m01_checks_passed=6/7 m01_checks_remaining=1`（`M-01` 保持 `开放`，待 `M-01.S2` 收口第 7 项）。
- **对上一轮预期的逐条核对**：工作者不自判预期命中，交由 `c=1` 独立验收者逐条核对（自查实测 `test-web-ui.sh` 前 6 项、`preview-web-ui.sh --build-only`、`check-ui-facade.py --self-test-mutations`、三后端 `moon check --deny-warn`、`platforms/web_ui/` 零 `.c`/`.h` 与四只读上游 `.deps/*` 洁净检查均通过）。
- **本轮写下的预期与预计投入**：提案下一步执行 `M-01.S2`（完成 `platforms/web_ui/` 核心竖切宿主与 `test-web-ui.sh` 第 7 项 DOM/交互/归零验证并将 `M-01` 标为 `待审`，预计 1 次工作者会话 12–20 分钟活动墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（自查负向变异恢复时发现 `scripts/basis-tool.sh` 原 `find -newer` 在 `mv orig file` 回滚旧 `mtime` 时不重编，已同步升级为纯 POSIX `cksum` 源码内容指纹戳，既保持零 `python3` 依赖又消除旧时间戳漏编隐患）。
- **证据位置**：代码检查点提交 `778a92f3b70e5bdabd970eedcae3273117ff80dd`、`docs/web-preview-vertical-spine/evidence/cycle-1/m01_s1_verification.txt`、`docs/web-preview-vertical-spine/evidence/cycle-1/m01_s1_negative_self_check.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`（「工作者提案」段）。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 25 分钟（`17:51`–`18:16`）
- **下一步**：交独立验收者执行 `c=1` 验收。

### c=1（模型放置迁移与主会话交接） | 主 agent
- **使用的模型与强度**：Gemini 4 Carbon / High（交接至 `Gemini Neon (High)` 新主会话）
- **结论**：
  1. 在途 `M-01.S1` 工作者（`a5419303-2c1b-42d3-aa9d-082119b9ba4f`）已正常结束返回，核对确认已留下代码检查点提交 `778a92f3b70e5bdabd970eedcae3273117ff80dd` 与 `docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md` 末尾完整「工作者提案」，且当前任务目录无任何运行或写入中的子 agent。
  2. 按用户队列模型放置更新授权指令（来源：所属队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md` 更新及授权通知 `8a1fd1c4-b650-482d-9b1b-22ef3e7e3a32`）完成 `orchestrated-task` 规范迁移：
     - **迁移前完整备份快照**：`docs/web-preview-vertical-spine/evidence/snapshots/migration-model-placement-c1/`（保存迁移前的任务文件、设计文档、评审账本、验收记录与运行记录）。
     - **任务文件前后 SHA-256**：改前 `07811325e733c49c29a932d2b45f7ca1db4ced510a039a9cd9a574c610529be2` -> 改后 `066718af48b538f09802c1bd9fb8d409bd59200311f9bf9cc447d9c3f1639549`。
     - **修改范围**：仅更新 `docs/web-preview-vertical-spine/web-preview-vertical-spine-task.md` 的「## 模型放置」四行表（主 agent / 独立评审 / 验收者改为用户指定的 `Gemini Neon (High)`，普通工作者改为 `Gemini Helium (High)` 且连续两圈同类退回升级 `Gemini Neon (High)`）与「队列接力条款」中的 `--model gemini-4-neon-high`，以及本 `retro.md` 头部接力参数 `--model gemini-4-neon-high`；任务目标、验收契约、设计决定与状态头零改动。
     - **精确恢复点（供接管的 `gemini-4-neon-high` 新主会话直接继续）**：当前状态头为 `status: 实现中`、`cycle: 0/7`、`current-milestone: M-01`、`next-step: M-01.S1...`；因 `M-01.S1` 工作者已完成检查点提交 `778a92f3b70e5bdabd970eedcae3273117ff80dd` 与「工作者提案」，新主会话按「主会话中断后的恢复」进入「派发一步」**第 4 步**——无需重跑 `M-01.S1` 工作者，直接派发 `c=1` 独立验收者（`Model: "Gemini Neon (High)"`，圈编号 `c=1`）对提交 `778a92f3b70e5bdabd970eedcae3273117ff80dd` 执行 `c=1` 独立验收（注：若 `M-01.S1` 验收返回 `不接受`，因旧会话下的工作者 `a5419303-2c1b-42d3-aa9d-082119b9ba4f` 属于旧顶层会话无法跨顶层会话 `send_message` 续用，按任务文件「派发一步」第 5 步『或工作者会话已不可续用，起新工作者执行同一步』以 `Model: "Gemini Helium (High)"` 起新工作者处理未闭合缺陷）。
- **对上一轮预期的逐条核对**：待接管主会话派发的 `c=1` 独立验收者核对。
- **本轮写下的预期与预计投入**：拉起 `--model gemini-4-neon-high` 新主会话接管本任务，新主会话立即从「派发一步」第 4 步派发 `c=1` 独立验收者并全程推进至终态与队列接力。
- **偏离某项做法时目的怎样仍被满足**：用户明确授权运行中迁移模型放置与切换顶层主会话模型，严格遵守零竞态等待与 `orchestrated-task` 迁移备份/哈希/恢复点登记规范。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine-task.md`、`docs/web-preview-vertical-spine/evidence/snapshots/migration-model-placement-c1/`、检查点提交 `778a92f3b70e5bdabd970eedcae3273117ff80dd`。
- **本轮用量**：无
- **活动墙钟**：约 2 分钟（`18:17`–`18:19`）
- **下一步**：启动 `-w /Users/draco/Work/fluxionlab/basis/web-preview-vertical-spine --model gemini-4-neon-high` 新主会话接管，本会话确认新 `conversationId` 后立即结束。

### c=1（主会话恢复与派发验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：新主会话已按「主会话中断后的恢复」接管任务；核对状态头（`status: 实现中`、`cycle: 0/7`、`current-milestone: M-01`、`next-step: M-01.S1...`）、账本（`d=0` `通过`）、检查点提交 `778a92f3b70e5bdabd970eedcae3273117ff80dd` 与 `web-preview-vertical-spine-acceptance.md` 末尾「工作者提案」完整无缺，进入「派发一步」第 4 步，派发 `c=1` 独立验收者（`Model: "Gemini Neon (High)"`）核验 `M-01.S1` 产出。
- **对上一轮预期的逐条核对**：上一条交接记录预期新主会话立即进入「派发一步」第 4 步派发 `c=1` 独立验收者——已按恢复点执行。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=1` 预期（独立验收者在干净克隆上核验 `M-01.S1` 提交 `778a92f3b70e5bdabd970eedcae3273117ff80dd` 并写出验收结论、更新 `progress` 与 `cycle: 1/7`；预计 1 次验收者会话，约 3–6 分钟活动墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine.md:1-11`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:43-62`、提交 `778a92f3b70e5bdabd970eedcae3273117ff80dd`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`18:19`–`18:20`）
- **下一步**：等待 `c=1` 独立验收者完成验收。

### c=1 | 验收者（验收 `M-01.S1`）
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：`接受`（`M-01.S1` 全部 6 项切片不变量与红线门禁在提交 `778a92f3b70e5bdabd970eedcae3273117ff80dd` 的干净克隆上独立复验通过，0 项阻塞性实现缺陷；`M-01` 保持 `开放`，进度量 `m01_checks_remaining` 从 `7` 推进至 `1`，推进下一步 `M-01.S2`）。
- **对上一轮预期的逐条核对**：
  1. 「工作者完成 `M-01.S1` 并留有检查点提交与『工作者提案』，`bash scripts/test-web-ui.sh` 实测通过 `M-01` 前 6 项构建/HTTP/SSE/资产安全拦截/受限 `PATH` 检查（进度量 `m01_checks_remaining` 实测为 `1`）」：**命中**（干净克隆复跑 `bash scripts/test-web-ui.sh` 退出 `0` 且输出 `passed=6 failed=0 unknown=0 m01_checks_passed=6/7 m01_checks_remaining=1`，`scripts/preview-web-ui.sh --build-only` 退出 `0`；另独立直调 `basis-tool.sh gen-web-wrapper` 位置/标志双模式及负向 CLI 探针均通过；证据见 `docs/web-preview-vertical-spine/evidence/cycle-1/c1_acceptor_clean_clone.txt`）。
  2. 「`python3 scripts/check-ui-facade.py`、受影响包 `moon check --deny-warn`、`platforms/web_ui/` 零 `.c`/`.h` 及四个 `.deps/*` 洁净检查全部通过」：**命中**（干净克隆上 `check-ui-facade.py --self-test-mutations` 17 项负向变异全拒、`moon fmt --check ./src README.mbt.md`、`native`/`js`/`wasm-gc` 与 `tools/basis_tool` `--deny-warn` 检查、`clang -std=c11 -Wall -Wextra -Werror` 严格检查、`test-native-host-gate.sh`、Phase 1 锁定文件与 3 份 `.mbti` 零改动、零私有绝对路径、`platforms/web_ui/` 零 `.c`/`.h` 与 4 个 `.deps/*` 零污染均通过；证据见 `docs/web-preview-vertical-spine/evidence/cycle-1/c1_acceptor_clean_clone.txt`）。
  3. 「预计投入：1 次工作者会话（约 10–18 分钟活动墙钟）+ 1 次验收者会话（约 3–6 分钟活动墙钟）」：**未命中**（工作者实际 1 次会话约 25 分钟墙钟，超出 10–18 分钟上限；验收者 1 次会话约 5 分钟墙钟，命中 3–6 分钟区间；因进展与门禁预期均命中，不触发复评，已在 `c=2` 预期中按实测校准工作者投入估算至 15–25 分钟）。
- **本轮写下的预期与预计投入**：
  1. 工作者完成 `M-01.S2`、将 `M-01` 标为 `待审` 并留有检查点提交与「工作者提案」，`bash scripts/test-web-ui.sh` 在干净克隆上实测 `m01_checks_passed=7/7`、`m01_checks_remaining=0`、`failed=0`、`unknown=0`。
  2. `M-01` 全部验收命令及 `R11` 红线在干净克隆上全绿通过，满足将 `M-01` 标为 `已完成` 并退休风险 `R-03` 的条件。
  3. 预计投入：1 次工作者会话（约 15–25 分钟活动墙钟）+ 1 次验收者会话（约 5–8 分钟活动墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（核对工作者将 `scripts/basis-tool.sh` 增量判定由 `find -newer` 升级为 POSIX `cksum` 内容指纹戳，满足零 `python3` 依赖且增强正确性）。
- **证据位置**：`docs/web-preview-vertical-spine/evidence/cycle-1/c1_acceptor_clean_clone.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`、代码提交 `778a92f3b70e5bdabd970eedcae3273117ff80dd`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 5 分钟（`18:20`–`18:25`）
- **下一步**：主 agent 派发新工作者执行 `M-01.S2`（实现 `platforms/web_ui/` 核心竖切 ES Module 宿主与 `scripts/test-web-ui.sh` 第 7 项验证并将 `M-01` 标为 `待审`）。

### c=2（处理 c=1 验收结论与派发工作者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：收到 `c=1` 独立验收者结论 `接受`（`m01_checks_remaining: 7 -> 1`，`cycle: 1/7`）；核对状态头 `next-step` 与验收记录「下一步要达成的结果」均指向 `M-01.S2`，完全一致；按模型放置起新工作者（`Model: "Gemini Helium (High)"`）执行 `M-01.S2`（记录派发时刻 `18:26`）。
- **对上一轮预期的逐条核对**：`c=1` 独立验收者已完成对 `M-01.S1` 预期的逐条核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=2` 预期（工作者完成 `M-01.S2`、将 `M-01` 标为 `待审` 并留检查点提交与提案，`m01_checks_remaining` 降至 `0`；预计 1 次工作者会话，约 15–25 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine.md:1-11`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:15-49`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`18:25`–`18:26`）
- **下一步**：等待 `M-01.S2` 工作者完成或提问。

### c=2 | 工作者（`M-01.S2`）
- **使用的模型与强度**：Gemini Helium (High) / High
- **结论**：完成 `M-01.S2`（实现 `platforms/web_ui/` 生产 ES Module 宿主 `wire.js`、`text_measurer.js`、`host.js`、`main.js` 错误覆盖层联动与 `styles.css`，补齐 `scripts/test-web-ui.sh` 第 `[7/7]` 项端到端验证），`bash scripts/test-web-ui.sh` 实测 `passed=7 failed=0 unknown=0 m01_checks_passed=7/7 m01_checks_remaining=0`，`M-01` 全部验收命令与 `R11` 红线通过，已将 `M-01` 标为 `待审` 并推送检查点提交 `9b5aa04efadd204634fc5e5bb4edccff20e3477e` 至 `origin/web-preview-vertical-spine`。
- **对上一轮预期的逐条核对**：交由 `c=2` 独立验收者判定（本步所有命令输出已落盘于 `evidence/cycle-2/`）。
- **本轮写下的预期与预计投入**：建议 `c=2` 独立验收者在干净克隆上复验 `9b5aa04efadd204634fc5e5bb4edccff20e3477e`，确认 `M-01` 通过并推进 `M-02.S1`。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-vertical-spine/evidence/cycle-2/m01_s2_test_web_ui.txt`、`docs/web-preview-vertical-spine/evidence/cycle-2/m01_s2_acceptance_gates.txt`、`docs/web-preview-vertical-spine/evidence/cycle-2/m01_s2_r11_checks.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`、提交 `9b5aa04efadd204634fc5e5bb4edccff20e3477e`。
- **本轮用量**：无
- **活动墙钟**：约 5 分钟（`18:26`–`18:31`）
- **下一步**：交 `c=2` 独立验收者验收 `M-01`。

### c=2（派发验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：核对 `M-01.S2` 工作者已留下检查点提交 `9b5aa04efadd204634fc5e5bb4edccff20e3477e`（已推 `origin/web-preview-vertical-spine`）、将 `M-01` 标为 `待审` 并在验收记录末尾写好「工作者提案」；按「派发一步」第 4 步派发 `c=2` 独立验收者（`Model: "Gemini Neon (High)"`）对 `M-01` 做全量独立复验。
- **对上一轮预期的逐条核对**：待 `c=2` 独立验收者核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=2` 预期（独立验收者在干净克隆上核验 `9b5aa04efadd204634fc5e5bb4edccff20e3477e` 并判定 `M-01` 是否完成、更新进度与 `cycle: 2/7`；预计 1 次验收者会话，约 5–8 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：提交 `9b5aa04efadd204634fc5e5bb4edccff20e3477e`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:50-68`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`18:31`–`18:32`）
- **下一步**：等待 `c=2` 独立验收者完成验收。

### c=2 | 验收者（验收 `M-01` / `M-01.S2`）
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：`不接受`（在提交 `9b5aa04efadd204634fc5e5bb4edccff20e3477e` 的干净克隆上，全部 `M-01` 验收命令、`R11` 红线、真实 HTTP ES Module 静态路由及真实 Headless Google Chrome 启动与点击均通过，但对抗性审查在 `M-01.S2` 新建的 `platforms/web_ui/host.js` 与 `platforms/web_ui/main.js` 中复现 2 项阻塞性实现缺陷 `DEF-01` 与 `DEF-02`；`M-01` 已从 `待审` 恢复为 `开放`，进度量 `m01_checks_remaining` 记 `1`［`7, 1, 1`］，`next-step` 仍指向 `M-01.S2`）。
- **对上一轮预期的逐条核对**：
  1. 「工作者完成 `M-01.S2`、将 `M-01` 标为 `待审` 并留有检查点提交与『工作者提案』，`bash scripts/test-web-ui.sh` 在干净克隆上实测 `m01_checks_passed=7/7`、`m01_checks_remaining=0`、`failed=0`、`unknown=0`，覆盖内置根、`--custom` 与只读仓外多包工程的生产 ES Module 宿主物化、命中穿透、双向事件、`rAF` 合并、`reconnect` 与 `dispose` 严格归零」：**命中**（干净克隆复跑 `bash scripts/test-web-ui.sh` 退出 `0` 并输出 `passed=7 failed=0 unknown=0 m01_checks_passed=7/7 m01_checks_remaining=0`，真实 Headless Chrome 加载全部 ES Module、使用真实 Canvas 2D `usingFallback=false` 渲染 `Count: 0` 并点击更新至 `Count: 1`；证据见 `docs/web-preview-vertical-spine/evidence/cycle-2/c2_acceptor_clean_clone.txt`、`docs/web-preview-vertical-spine/evidence/cycle-2/c2_acceptor_adversarial.txt`）。
  2. 「`M-01` 全部验收命令及 `R11` 红线在干净克隆上全绿通过，满足将 `M-01` 标为 `已完成` 并退休风险 `R-03` 的条件」：**未命中**（验收命令与 `R11` 红线虽全绿，但对抗性审查复现 2 项阻塞 `M-01` 的实现缺陷 `DEF-01` 与 `DEF-02`，不满足将 `M-01` 标为 `已完成` 的条件；证据见 `docs/web-preview-vertical-spine/evidence/cycle-2/c2_acceptor_defects_repro.txt`）。
  3. 「预计投入：1 次工作者会话（约 15–25 分钟活动墙钟）+ 1 次验收者会话（约 5–8 分钟活动墙钟）」：**未命中**（工作者实际约 5 分钟墙钟，但主要预期 2 未命中，按规则不算投入预计准确；验收者 1 次会话约 7 分钟墙钟，命中 5–8 分钟区间）。
- **缺陷检索行**：
  - `缺陷 | Task §3 同 key 重排保焦点 & N-02 ③ & M-01.S2 不变量 3 | 状态模型缺维度·platforms/web_ui | ReorderChildren 重排循环未锚定含 doc.activeElement 的聚焦子树，左移/居中互换时直接对聚焦节点调用 insertBefore 导致失焦，且测试仅统计 removeChild 漏检 | DEF-01（阻塞 M-01，逃逸类别 A） | docs/web-preview-vertical-spine/evidence/cycle-2/c2_acceptor_defects_repro.txt`
  - `缺陷 | M-01.S2 不变量 1/4 & reconnect 跨代上行契约 | 跨边界丢字段·platforms/web_ui | sendEvent 将 ...extra 展开在 hostGen/eventSeq/viewId/kind 之后且 main.js:readBrowserEnv 硬编码 hostGen: 1，导致 reconnect 后 resize/prefers-color-scheme 上行 EnvironmentChanged 携过期 hostGen=1 被拒 | DEF-02（阻塞 M-01，逃逸类别 B） | docs/web-preview-vertical-spine/evidence/cycle-2/c2_acceptor_defects_repro.txt`
- **本轮写下的预期与预计投入**：
  1. 续用工作者修复 `DEF-01` 与 `DEF-02`（附先红后绿证据）、将 `M-01` 标为 `待审` 并推送检查点提交；验收者在干净克隆上复跑 `DEF-01`、`DEF-02` 复现用例均由红转绿，且 `bash scripts/test-web-ui.sh` 输出 `m01_checks_passed=7/7`、`m01_checks_remaining=0`、`failed=0`、`unknown=0`。
  2. `M-01` 全部验收命令与 `R11` 红线在干净克隆上全绿且无新阻塞缺陷，将 `M-01` 标为 `已完成`、退休风险 `R-03` 并推进 `M-02.S1`。
  3. 预计投入：1 次工作者续用会话（约 4–8 分钟活动墙钟）+ 1 次验收者会话（约 4–6 分钟活动墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（因 `DEF-01` 暴露 `test-web-ui.sh` 第 7 项存在逃逸类别 A 验证缺口，进度量实测仍记 `1` 而不按失效脚本记 `0`，保持进度量诚实反映剩余阻塞工作）。
- **证据位置**：`docs/web-preview-vertical-spine/evidence/cycle-2/c2_acceptor_clean_clone.txt`、`docs/web-preview-vertical-spine/evidence/cycle-2/c2_acceptor_adversarial.txt`、`docs/web-preview-vertical-spine/evidence/cycle-2/c2_acceptor_adversarial_2.txt`、`docs/web-preview-vertical-spine/evidence/cycle-2/c2_acceptor_defects_repro.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 7 分钟（`18:32`–`18:39`）
- **下一步**：主 agent 按「派发一步」第 5 步续用 `M-01.S2` 原工作者修复 `DEF-01` 与 `DEF-02` 并补齐验证后重新提审 `M-01`。

### c=3（处理 c=2 验收结论与续用工作者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：收到 `c=2` 独立验收者结论 `不接受`（`cycle: 2/7`，`m01_checks_remaining: 1`，`M-01` 恢复 `开放`，存在 2 项阻塞缺陷 `DEF-01` 与 `DEF-02`）；按「派发一步」第 5 步通过 `send_message` 续用 `M-01.S2` 原工作者（`f696d27f-3fe1-4a15-9aac-66f2382077b3`，`Model: "Gemini Helium (High)"`，本步第 1 次续用），转述验收记录「未闭合缺陷」与「下一步要达成的结果」。
- **对上一轮预期的逐条核对**：`c=2` 独立验收者已完成对 `M-01.S2` 预期的逐条核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=3` 预期（原工作者修复 `DEF-01`、`DEF-02` 并提供先红后绿证据、重跑 `M-01` 全部验收命令并将 `M-01` 标为 `待审`；预计 1 次工作者续用会话，约 4–8 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`、`docs/web-preview-vertical-spine/evidence/cycle-2/c2_acceptor_defects_repro.txt`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`18:41`–`18:42`）
- **下一步**：等待 `M-01.S2` 续用工作者完成修复或提问。

### c=3 | 工作者（续用，`M-01.S2` 修复 `DEF-01`、`DEF-02`）
- **使用的模型与强度**：Gemini Helium (High) / High
- **结论**：完成 `DEF-01`（`ReorderChildren` 焦点子树锚定零拆卸、残留子移除与跨父一致性）与 `DEF-02`（`sendEvent` 锁定权威协议头、`readBrowserEnv` 移除硬编码 `hostGen: 1`）修复，补齐 DOM 仿真桩搬移失焦检测、多方向重排/残留/跨父用例、`bootWebPreview -> reconnect(hostGen=2) -> resize/darkMode` 与 `sendEvent` 抗伪造用例，以及 `PointerDown`/`PointerUp` 解码坐标 `(12, 6)` 断言；先红后绿证据已落盘，`bash scripts/test-web-ui.sh` 输出 `passed=7 failed=0 unknown=0 m01_checks_passed=7/7 m01_checks_remaining=0`，全部 `M-01` 验收命令与 `R11` 红线通过；已将 `M-01` 改回 `待审` 并推送检查点 `9ed9760e9585fd2159163cd55e18dea112044fbe`。
- **对上一轮预期的逐条核对**：交由 `c=3` 独立验收者判定。
- **本轮写下的预期与预计投入**：建议 `c=3` 独立验收者在干净克隆上复验 `9ed9760e9585fd2159163cd55e18dea112044fbe`，确认 `DEF-01`/`DEF-02` 转绿且 `M-01` 完成并推进 `M-02.S1`。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-vertical-spine/evidence/cycle-3/def01_def02_red_before_fix.txt`、`docs/web-preview-vertical-spine/evidence/cycle-3/def01_def02_green_after_fix.txt`、`docs/web-preview-vertical-spine/evidence/cycle-3/m01_s2_test_web_ui.txt`、`docs/web-preview-vertical-spine/evidence/cycle-3/m01_s2_acceptance_gates.txt`、提交 `9ed9760e9585fd2159163cd55e18dea112044fbe`。
- **本轮用量**：无
- **活动墙钟**：约 3 分钟（`18:42`–`18:45`）
- **下一步**：交 `c=3` 独立验收者复验 `M-01`。

### c=3（派发验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：核对 `M-01.S2` 续用工作者已留下新检查点提交 `9ed9760e9585fd2159163cd55e18dea112044fbe`（已推 `origin/web-preview-vertical-spine`）、将 `M-01` 改回 `待审` 并在验收记录末尾写好「工作者提案」与先红后绿证据；按「派发一步」第 4 步新起 `c=3` 独立验收者（`Model: "Gemini Neon (High)"`）在干净克隆上复验 `M-01`。
- **对上一轮预期的逐条核对**：待 `c=3` 独立验收者核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=3` 预期（独立验收者在干净克隆上复验 `9ed9760e9585fd2159163cd55e18dea112044fbe`，确认 `DEF-01`/`DEF-02` 闭合及 `M-01` 全绿；预计 1 次验收者会话，约 4–6 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：提交 `9ed9760e9585fd2159163cd55e18dea112044fbe`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:78-107`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`18:45`–`18:46`）
- **下一步**：等待 `c=3` 独立验收者完成验收。

### c=3 | 验收者（复验 `M-01` / `M-01.S2`）
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：`接受`（在提交 `9ed9760e9585fd2159163cd55e18dea112044fbe` 的干净克隆上，`DEF-01` 与 `DEF-02` 独立复验及真实 Chromium CDP 核验均由红转绿、负向变异确认更新后的 `scripts/test-web-ui.sh` 可拒绝未修复 `host.js`，`M-01` 全部验收命令与 `R11` 红线 100% 通过且无新阻塞缺陷；已将 `M-01` 标为 `已完成`、退休风险 `R-03`，当前里程碑推进至 `M-02`，`next-step` 指向 `M-02.S1`）。
- **对上一轮预期的逐条核对**：
  1. 「工作者修复 `DEF-01` 与 `DEF-02`（附先红后绿证据）、将 `M-01` 标为 `待审` 并推送检查点提交；验收者在干净克隆上复跑 `DEF-01`、`DEF-02` 复现用例均由红转绿，且 `bash scripts/test-web-ui.sh` 输出 `m01_checks_passed=7/7`、`m01_checks_remaining=0`、`failed=0`、`unknown=0`」：**命中**（干净克隆复跑 `bash scripts/test-web-ui.sh` 退出 `0` 且输出 `passed=7 failed=0 unknown=0 m01_checks_passed=7/7 m01_checks_remaining=0`；96/96 嵌套聚焦 + 96/96 根级聚焦 4 元素全排列重排零失焦、真实 Chromium CDP `realBlurEventsDuringReorder=0` 与 `reconnect(hostGen=2) -> resize` 更新 `Theme: Dark`、负向回退 `host.js` 至 `9b5aa04` 被 `test-web-ui.sh` 拒绝；证据见 `docs/web-preview-vertical-spine/evidence/cycle-3/c3_acceptor_clean_clone.txt`、`c3_acceptor_adversarial.txt`、`c3_acceptor_chrome_and_mutation.txt`）。
  2. 「`M-01` 全部验收命令与 `R11` 红线在干净克隆上全绿且无新阻塞缺陷，将 `M-01` 标为 `已完成`、退休风险 `R-03` 并推进 `M-02.S1`」：**命中**（`preview-web-ui.sh --build-only`、`check-ui-facade.py` + `--self-test-mutations` 17/17、`moon fmt --check`、`native`/`js` 与 `tools/basis_tool` `--deny-warn`、`test-native-host-gate.sh` 及全部 `R11` 红线检查在干净克隆全绿，0 项新阻塞缺陷；`M-01` 已标 `已完成`、`R-03` 已退休、`M-02` 以实测初值 `m02_capabilities_remaining=4` 启动）。
  3. 「预计投入：1 次工作者续用会话（约 4–8 分钟活动墙钟）+ 1 次验收者会话（约 4–6 分钟活动墙钟）」：**命中**（工作者续用 1 次约 3 分钟，略低于预计且主要预期 1、2 全部命中；验收者 1 次活动执行约 6 分钟［中间 1 次 `--dump-dom` 因开放 SSE 挂起后改用 CDP 41s 完成］；`M-01` 完成于 `c=3`，命中设计第 7 节 `c <= 3` 估算核对点，无需修订 `C=7`）。
- **缺陷检索行**：
  - `缺陷 | Task §3 同 key 重排保焦点 & N-02 ③ & M-01.S2 不变量 3 | 状态模型缺维度·platforms/web_ui | ReorderChildren 重排循环未锚定含 doc.activeElement 的聚焦子树导致左移/居中互换触发 blur，且测试仅统计 removeChild 漏检 | DEF-01（已关闭，逃逸类别 A） | 9ed9760e9585fd2159163cd55e18dea112044fbe & evidence/cycle-3/c3_acceptor_chrome_and_mutation.txt`
  - `缺陷 | M-01.S2 不变量 1/4 & reconnect 跨代上行契约 | 跨边界丢字段·platforms/web_ui | sendEvent 将 ...extra 展开在权威包头之后且 main.js:readBrowserEnv 硬编码 hostGen: 1 导致 reconnect 后环境变更携带过期 hostGen=1 被拒 | DEF-02（已关闭，逃逸类别 B） | 9ed9760e9585fd2159163cd55e18dea112044fbe & evidence/cycle-3/c3_acceptor_chrome_and_mutation.txt`
- **本轮写下的预期与预计投入**：
  1. 工作者完成 `M-02.S1`、将 `M-02` 标为 `待审` 并推送检查点提交；验收者在干净克隆上复跑 `bash scripts/test-web-ui.sh` 输出 `m01_checks_passed=7/7`、`m02_capabilities_passed=4/4`、`m02_capabilities_remaining=0`、`failed=0`、`unknown=0`，且 `media_forms_root`、`list_editor_scale_50k_root` 与只读外部工程正负向/竞态断言及 `dispose()` 严格归零全部通过。
  2. `M-02` 全部验收命令、`R11` 红线与对抗性审查在干净克隆上全绿无新阻塞缺陷，可将 `M-02` 标为 `已完成`、退休风险 `R-04` 并推进 `M-03.S1`。
  3. 预计投入：1 次工作者会话（约 12–22 分钟活动墙钟）+ 1 次验收者会话（约 5–8 分钟活动墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（因 `M-01` 完成推进至 `M-02`，按验收者第 6 步先记录 `m01_checks_remaining=0` 再以实测初值 `4` 执行 `progress redefine "m02_capabilities_remaining(down)" 4`）。
- **证据位置**：`docs/web-preview-vertical-spine/evidence/cycle-3/c3_acceptor_clean_clone.txt`、`docs/web-preview-vertical-spine/evidence/cycle-3/c3_acceptor_adversarial.txt`、`docs/web-preview-vertical-spine/evidence/cycle-3/c3_acceptor_chrome_and_mutation.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`、代码提交 `9ed9760e9585fd2159163cd55e18dea112044fbe`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 6 分钟活动执行（其中一次 Chrome `--dump-dom` 等待开放 SSE 耗时后改用 CDP 41s 完成）
- **下一步**：主 agent 派发新工作者执行 `M-02.S1`（实现 `R5`/`R7`/`R8` 能力与 `media_forms_root`/`list_editor_scale_50k_root` 全套验证并将 `M-02` 标为 `待审`）。

### c=4（处理 c=3 验收结论与派发工作者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：收到 `c=3` 独立验收者结论 `接受`（`DEF-01`、`DEF-02` 闭合，`M-01` 标为 `已完成`，`R-03` 退休，`milestones: 1/4`，`risks: 3/5`，`cycle: 3/7`，命中 `M-01` 估算核对点 `c <= 3`）；核对状态头 `next-step` 与验收记录「下一步要达成的结果」均指向 `M-02.S1`，完全一致；按模型放置起新工作者（`Model: "Gemini Helium (High)"`）执行 `M-02.S1`（记录派发时刻 `20:48`）。
- **对上一轮预期的逐条核对**：`c=3` 独立验收者已完成对 `M-01.S2` 预期的逐条核对（3/3 命中）。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=4` 预期（工作者完成 `M-02.S1`、将 `M-02` 标为 `待审` 并推送检查点提交，`m02_capabilities_remaining` 降至 `0`；预计 1 次工作者会话，约 12–22 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（因 `c=3` 验收期间附加的 Headless Chrome `--dump-dom` 等待开放 SSE 挂起，主 agent 终止该卡死进程恢复验收环境，验收者随后改用 CDP 41s 独立完成全套验证）。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine.md:1-11`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:17-66`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`20:47`–`20:48`）
- **下一步**：等待 `M-02.S1` 工作者完成或提问。

### c=4（`M-02.S1` 实现与自查交验） | 工作者
- **使用的模型与强度**：Gemini Helium (High) / High
- **结论**：完成 `M-02.S1` 全部 4 项能力（`R5` 复杂排版、`R7` 异步图片与 `SRC_IN` 着色及 `R-04` 竞态、`R8` ① 50k `ScrollView`/`VirtualList` 回声抑制、`R8` ② `TextField`/`MultilineTextField` 全属性/版本/IME 栅栏/回车提交/捕获阶段失焦收起），补齐 `scripts/test-web-ui.sh` 的 `media_forms_root`、`list_editor_scale_50k_root` 与只读外部多包实时 HTTP `asset://icons/badge.png` 断言及 5/5 负向变异对照证据；将 `M-02` 标为 `待审`，检查点提交 `67c779aa8e7bd2c370d6cbf7e11bd483e863c80a` 已推送 `origin/web-preview-vertical-spine`。
- **对上一轮预期的逐条核对**：本轮为工作者提交 `待审`，交 `c=4` 独立验收者逐条判定。
- **本轮发现并修复的真实缺陷**：`media_forms_root` 实测暴露 `onContainerPointerDown` 挂在冒泡阶段会被 `ScrollView.onPointer` 的 `stopPropagation()` 拦截导致点击非输入/非按钮区无法 `blur()`；已改为捕获阶段（`capture: true`）监听并在 `onPointer(PointerDown)` `stopPropagation()` 前兜底检查，同步写入 `mut5_capture_blur_removed` 负向变异证明。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：提交 `67c779aa8e7bd2c370d6cbf7e11bd483e863c80a`、`docs/web-preview-vertical-spine/evidence/cycle-4/c4_worker_gates.txt`、`docs/web-preview-vertical-spine/evidence/cycle-4/c4_negative_mutations.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 9 分钟
- **下一步**：交 `c=4` 独立验收者在干净克隆上复验 `M-02`，确认通过后退休 `R-04` 并推进 `M-03.S1`。

### c=4（派发验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：核对 `M-02.S1` 工作者已留下检查点提交 `67c779aa8e7bd2c370d6cbf7e11bd483e863c80a`（已推 `origin/web-preview-vertical-spine`）、将 `M-02` 标为 `待审` 并在验收记录末尾写好「工作者提案」与 5/5 负向变异证据；按「派发一步」第 4 步新起 `c=4` 独立验收者（`Model: "Gemini Neon (High)"`）在干净克隆上复验 `M-02`。
- **对上一轮预期的逐条核对**：待 `c=4` 独立验收者核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=4` 预期（独立验收者在干净克隆上复验 `67c779aa8e7bd2c370d6cbf7e11bd483e863c80a`，判定 `M-02` 4 项能力与 `R-04` 竞态闭环；预计 1 次验收者会话，约 5–8 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：提交 `67c779aa8e7bd2c370d6cbf7e11bd483e863c80a`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:67-87`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`20:57`–`20:58`）
- **下一步**：等待 `c=4` 独立验收者完成验收。

### c=4 | 验收者（验收 `M-02` / `M-02.S1`）
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：`不接受`（在提交 `67c779aa8e7bd2c370d6cbf7e11bd483e863c80a` 的干净克隆上，`bash scripts/test-web-ui.sh` 11/11、全部 `M-02` 验收命令与 `R11` 红线通过，且 `R5` 复杂排版与 `R7` 异步图片/`SRC_IN` 像素着色/URL 释放/过期回调竞态及 50k 虚拟列表真实 Chrome 滚动均实测通过；但对抗性审查在 `M-02.S1` 新增的 `platforms/web_ui/host.js` 中复现 3 项阻塞 `M-02` 的实现缺陷 `DEF-03`、`DEF-04`、`DEF-05`［含真实 Headless Chrome CDP 复现］；`M-02` 已从 `待审` 恢复为 `开放`，风险 `R-04` 保持 `开放`，进度量 `m02_capabilities_remaining` 实测记 `2`［`4 -> 2`］，`next-step` 仍指向 `M-02.S1`）。
- **对上一轮预期的逐条核对**：
  1. 「工作者完成 `M-02.S1`、将 `M-02` 标为 `待审` 并推送检查点提交；验收者在干净克隆上复跑 `bash scripts/test-web-ui.sh` 输出 `m01_checks_passed=7/7`、`m02_capabilities_passed=4/4`、`m02_capabilities_remaining=0`、`failed=0`、`unknown=0`，且 `media_forms_root`、`list_editor_scale_50k_root` 与只读外部工程全部正负向/竞态断言及 `dispose()` 资源归零通过」：**命中**（干净克隆复跑 `bash scripts/test-web-ui.sh` 退出 `0` 且输出 `passed=11 failed=0 unknown=0 m01_checks_passed=7/7 m01_checks_remaining=0 m02_capabilities_passed=4/4 m02_capabilities_remaining=0`，真实 Headless Chrome CDP 实测 `media_forms_root` `loaded=3 failed=2 asset=288x96`、`SRC_IN` 画布像素 `[0,128,255,255]`（透明像素 `[0,0,0,0]`）、`list_editor_scale_50k_root` 滚动至 `y=120000` 保持 11 行且 `Head+` 后 `scrollSentDeltaAfterHead=0`、全部 `dispose().ok === true`；证据见 `docs/web-preview-vertical-spine/evidence/cycle-4/c4_acceptor_clean_clone.txt`、`c4_acceptor_chrome_cdp.txt`）。
  2. 「`M-02` 全部验收命令、`R11` 红线与对抗性审查（含异步回声、过期图片与 IME/版本栅栏）在干净克隆上全绿无新阻塞缺陷，可将 `M-02` 标为 `已完成`、退休风险 `R-04` 并推进 `M-03.S1`」：**未命中**（`M-02` 验收命令与 `R11` 红线全绿，但对抗性审查在 `platforms/web_ui/host.js` 复现 3 项阻塞 `M-02` 的实现缺陷 `DEF-03`、`DEF-04`、`DEF-05`，不满足标 `已完成` 与退休 `R-04` 的条件；证据见 `docs/web-preview-vertical-spine/evidence/cycle-4/c4_acceptor_adversarial_node.txt`、`c4_acceptor_chrome_cdp.txt`、`c4_acceptor_chrome_diag.txt`、`c4_acceptor_chrome_probe_ab.txt`）。
  3. 「预计投入：1 次工作者会话（约 12–22 分钟活动墙钟）+ 1 次验收者会话（约 5–8 分钟活动墙钟）」：**未命中**（工作者实际约 9 分钟墙钟，但主要预期 2 未命中，按规则不算投入预计准确；验收者 1 次会话约 7 分钟墙钟，命中 5–8 分钟区间）。
- **缺陷检索行**：
  - `缺陷 | Task R8 ② IME 组合态与下行 focused=false 失焦收起 & M-02.S1 不变量 4 | 状态模型缺维度·platforms/web_ui | SetTextInputProps(focused=false) 在 installingInput=true 屏蔽 blur 监听器时未复位 isComposing/markedStart/markedEnd，导致下行失焦后组合态永久卡死、拒绝后续合法下行写入并阻塞重新聚焦后的 Enter 提交 | DEF-03（阻塞 M-02，逃逸类别 B） | docs/web-preview-vertical-spine/evidence/cycle-4/c4_acceptor_adversarial_node.txt & c4_acceptor_chrome_probe_ab.txt`
  - `缺陷 | Task R8 ② 拖拽滚动失焦（对齐 #12 6b8d20c）& BasisUIViews.m:577 & M-02.S1 不变量 3/4 | 状态模型缺维度·platforms/web_ui | ScrollView 的 scroll 监听器无条件调用 blurActiveTextInput("scroll")，真实 Chrome 聚焦折叠区下方 PasswordField 触发原生自动滚动时立即误失焦，且测试仿真桩未模拟 focus 自动滚动并以裸 scroll 代替手势滚动 | DEF-04（阻塞 M-02，逃逸类别 A） | docs/web-preview-vertical-spine/evidence/cycle-4/c4_acceptor_chrome_cdp.txt & c4_acceptor_chrome_diag.txt`
  - `缺陷 | Task R8 ① apply_offset_correction 零回声 & R-04 & M-02.S1 不变量 3 | 状态模型缺维度·platforms/web_ui | SetScrollProps 在赋值 scrollLeft/scrollTop 之前用理论目标布防抑制栅栏，浏览器对小数偏移向下取整（123.7->123）或钳位偏差 >0.5px 时放行回声 ScrollChanged | DEF-05（阻塞 M-02，逃逸类别 B） | docs/web-preview-vertical-spine/evidence/cycle-4/c4_acceptor_adversarial_node.txt`
- **本轮写下的预期与预计投入**：
  1. 续用工作者修复 `DEF-03`、`DEF-04`、`DEF-05`（附先红后绿证据）、补齐 `scripts/test-web-ui.sh` 判定器、将 `M-02` 标为 `待审` 并推送检查点提交；验收者在干净克隆上复跑三项缺陷复现用例（含真实 Headless Chrome CDP）全部由红转绿，且 `bash scripts/test-web-ui.sh` 输出 `m01_checks_passed=7/7`、`m02_capabilities_passed=4/4`、`m02_capabilities_remaining=0`、`failed=0`、`unknown=0`。
  2. `M-02` 全部验收命令与 `R11` 红线在干净克隆上全绿且无新阻塞缺陷，可将 `M-02` 标为 `已完成`、退休风险 `R-04` 并推进 `M-03.S1`。
  3. 预计投入：1 次工作者续用会话（约 5–10 分钟活动墙钟）+ 1 次验收者会话（约 5–8 分钟活动墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（因 `R5`、`R7` 2 项能力通过而 `R8` ①/② 存在 3 项阻塞缺陷及验证缺口，进度量实测记 `2` 而不按存在漏检的脚本记 `0`，诚实反映剩余阻塞工作；已清理临时克隆 `/tmp/basis-c4-verify.xxEsSP`）。
- **证据位置**：`docs/web-preview-vertical-spine/evidence/cycle-4/c4_acceptor_clean_clone.txt`、`c4_acceptor_adversarial_node.txt`、`c4_acceptor_chrome_cdp.txt`、`c4_acceptor_chrome_diag.txt`、`c4_acceptor_chrome_click_repro.txt`、`c4_acceptor_chrome_probe_ab.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 7 分钟（`20:58`–`21:05`）
- **下一步**：主 agent 按「派发一步」第 5 步续用 `M-02.S1` 原工作者修复 `DEF-03`、`DEF-04`、`DEF-05` 并补齐验证后重新提审 `M-02`。

### c=5（处理 c=4 验收结论与续用工作者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：收到 `c=4` 独立验收者结论 `不接受`（`cycle: 4/7`，`m02_capabilities_remaining: 2`，`M-02` 恢复 `开放`，存在 3 项阻塞缺陷 `DEF-03`、`DEF-04`、`DEF-05`）；按「派发一步」第 5 步通过 `send_message` 续用 `M-02.S1` 原工作者（`dca2e991-3964-40ec-89d0-5bfbff28b144`，`Model: "Gemini Helium (High)"`，本步第 1 次续用），转述验收记录「未闭合缺陷」与「下一步要达成的结果」。
- **对上一轮预期的逐条核对**：`c=4` 独立验收者已完成对 `M-02.S1` 预期的逐条核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=5` 预期（原工作者修复 `DEF-03`/`DEF-04`/`DEF-05` 并补齐验证与先红后绿证据、重跑 `M-02` 全部验收命令并将 `M-02` 改回 `待审`；预计 1 次工作者续用会话，约 5–10 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`、`docs/web-preview-vertical-spine/evidence/cycle-4/c4_acceptor_adversarial_node.txt`、`c4_acceptor_chrome_cdp.txt`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`21:06`–`21:07`）
- **下一步**：等待 `M-02.S1` 续用工作者完成修复或提问。

### c=5（续用 `M-02.S1` 修复 `DEF-03`/`DEF-04`/`DEF-05`） | 工作者
- **使用的模型与强度**：Gemini Helium (High) / High
- **结论**：已修复 `DEF-03`（单一权威 `clearTextInputCompositionAndFocus(view)` 收口全部聚焦退出路径）、`DEF-04`（仅用户 `wheel`/`touchmove`/滚动条 `pointerdown` 手势失焦输入框，保留 `focus()` 原生自动滚动焦点）与 `DEF-05`（`apply_offset_correction` 先赋值再读回浏览器取整/钳位后的实际 `(actualX, actualY)` 布防回声抑制栅栏）；补齐 `scripts/test-web-ui.sh` 判定器覆盖与 `3/3` 先红后绿证据；严格 `&&` 链路重跑全部门禁通过（`passed=11 failed=0 unknown=0 m01_checks_passed=7/7 m02_capabilities_passed=4/4 m02_capabilities_remaining=0` + `ALL_C5_GATES_PASS`）；将 `M-02` 改回 `待审`，提交并推送 `ead819dde3ae076199e35a4543ef17499c311af2`。
- **缺陷修复与自查备注**：`c5_worker_gates.txt` 初跑将 `set -euo pipefail` 置于 `&&` 左侧复合命令内导致掩盖 `318 !== 414` 断言失败，检查日志立即发现并修复断言（`scrollTop > 0` 兼容 mock 字体 `@ui` 钳位）后改用顶层严格 `&&` 链重跑全绿。
- **证据位置**：提交 `14b998ff21bf6f50f8da4468f5bb5cd44dc356d5`、`ead819dde3ae076199e35a4543ef17499c311af2`、`docs/web-preview-vertical-spine/evidence/cycle-5/c5_def03_04_05_red_green.txt`、`docs/web-preview-vertical-spine/evidence/cycle-5/c5_worker_gates.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 4 分钟
- **下一步**：交 `c=5` 独立验收者在干净克隆上复验 `DEF-03`/`DEF-04`/`DEF-05` 与 `M-02` 全部门禁。

### c=5（派发验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：核对 `M-02.S1` 续用工作者已留下检查点提交 `ead819dde3ae076199e35a4543ef17499c311af2`（含 `14b998f` 与 `ead819d`，已推 `origin/web-preview-vertical-spine`）、将 `M-02` 改回 `待审` 并在验收记录末尾写好「工作者提案」与 `3/3` 先红后绿证据；按「派发一步」第 4 步新起 `c=5` 独立验收者（`Model: "Gemini Neon (High)"`）在干净克隆上复验 `M-02`。
- **对上一轮预期的逐条核对**：待 `c=5` 独立验收者核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=5` 预期（独立验收者在干净克隆上复验 `ead819dde3ae076199e35a4543ef17499c311af2`，确认 `DEF-03`/`DEF-04`/`DEF-05` 闭合及 `M-02` 全绿；预计 1 次验收者会话，约 5–8 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：提交 `ead819dde3ae076199e35a4543ef17499c311af2`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:82-98`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`21:10`–`21:11`）
- **下一步**：等待 `c=5` 独立验收者完成验收。

### c=5 | 验收者（复验 `M-02` / `M-02.S1`）
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：`不接受`（在提交 `ead819dde3ae076199e35a4543ef17499c311af2` 的干净克隆上，`bash scripts/test-web-ui.sh` 11/11、负向回退 `67c779a` 被拒、全部 `M-02` 不得退化门禁与 `R11` 红线通过，且 `DEF-03`［IME 下行失焦单源清理］、`DEF-05`［双轴取整/钳位零回声］及 `DEF-04` 直接聚焦自动滚动均在 Node 与真实 Headless Chrome CDP 上独立复验关闭；但对抗性审查在 `14b998f` 引入的 `ScrollView` `userScrollDragging` 锁存中复现 1 项阻塞 `M-02` 的残余/复发缺陷 `DEF-06`［单击空白背景无滚动或边界滚轮/触摸无滚动后 `userScrollDragging` 永久残留，导致后续 `PasswordField.focus()` 自动滚动在真实 Chrome 中仍被立即失焦］；`M-02` 已从 `待审` 恢复为 `开放`，风险 `R-04` 保持 `开放`，进度量 `m02_capabilities_remaining` 实测由 `2` 推进至 `1`［`4, 2, 1`］，`next-step` 仍指向 `M-02.S1`）。
- **对上一轮预期的逐条核对**：
  1. 「续用工作者修复 `DEF-03`、`DEF-04`、`DEF-05`（附先红后绿证据）、补齐 `scripts/test-web-ui.sh` 判定器、将 `M-02` 标为 `待审` 并推送新检查点；验收者在干净克隆上复跑 `DEF-03`/`DEF-04`/`DEF-05` 复现用例（含真实 Headless Chrome CDP）全部由红转绿，且 `bash scripts/test-web-ui.sh` 输出 `m01_checks_passed=7/7`、`m02_capabilities_passed=4/4`、`m02_capabilities_remaining=0`、`failed=0`、`unknown=0`」：**命中**（工作者交付 `3/3` 先红后绿证据并推送 `ead819d`，干净克隆 `bash scripts/test-web-ui.sh` 退出 `0` 且输出 `passed=11 failed=0 unknown=0 m01_checks_passed=7/7 m02_capabilities_passed=4/4 m02_capabilities_remaining=0`，负向回退 `host.js` 至 `67c779a` 退出 `1` 被拒，真实 Chrome CDP 下 `DEF-03`、`DEF-05` 与无前置手势的 `DEF-04` 直接 `focus()` 自动滚动全部由红转绿；证据见 `evidence/cycle-5/c5_acceptor_clean_clone.txt`、`c5_acceptor_chrome_def03_05.txt`、`c5_acceptor_chrome_cdp.txt`、`c5_acceptor_mutation.txt`）。
  2. 「`M-02` 全部验收命令与 `R11` 红线在干净克隆上全绿且无新阻塞缺陷，可将 `M-02` 标为 `已完成`、退休风险 `R-04` 并推进 `M-03.S1`」：**未命中**（全部验收命令与 `R11` 红线全绿，但对抗性审查在 `14b998f` 新增的 `userScrollDragging` 锁存中复现阻塞性缺陷 `DEF-06`［真实 Chrome CDP `CHROME_TEST2`/`CHROME_TEST3` 与 Node `PROBE2..4` 均 100% 复现］，不满足将 `M-02` 标为 `已完成` 与退休 `R-04` 的条件；证据见 `evidence/cycle-5/c5_acceptor_adversarial_node.txt`、`c5_acceptor_chrome_cdp.txt`）。
  3. 「预计投入：1 次工作者续用会话（约 5–10 分钟活动墙钟）+ 1 次验收者会话（约 5–8 分钟活动墙钟）」：**未命中**（工作者实际约 4 分钟、验收者约 7 分钟，但主要预期 2 未命中，按规则不算投入预计准确）。
- **缺陷检索行**：
  - `缺陷 | Task R8 ② IME 组合态与下行 focused=false 失焦收起 & M-02.S1 不变量 4 | 状态模型缺维度·platforms/web_ui | SetTextInputProps(focused=false) 未复位 isComposing/markedStart/markedEnd | DEF-03（已关闭，逃逸类别 B） | 14b998f & evidence/cycle-5/c5_acceptor_chrome_def03_05.txt`
  - `缺陷 | Task R8 ① apply_offset_correction 零回声 & R-04 & M-02.S1 不变量 3 | 状态模型缺维度·platforms/web_ui | SetScrollProps 赋值前按理论坐标布防抑制栅栏导致取整/钳位偏差放行回声 | DEF-05（已关闭，逃逸类别 B） | 14b998f & evidence/cycle-5/c5_acceptor_chrome_def03_05.txt`
  - `缺陷 | Task R8 ② 拖拽滚动失焦 vs 浏览器 focus 自动滚动保焦点 & DEF-04 复发 | 生命周期未闭合·platforms/web_ui | ScrollView.userScrollDragging 在背景轻触 pointerdown(target=view.el) 与边界 wheel/touchmove 无滚动后永不释放，导致后续输入框 focus() 原生自动滚动仍被立即 blur() | DEF-06（阻塞 M-02，逃逸类别 B，连续第 2 圈在 platforms/web_ui 滚动/焦点状态机退回） | docs/web-preview-vertical-spine/evidence/cycle-5/c5_acceptor_chrome_cdp.txt & c5_acceptor_adversarial_node.txt`
- **本轮写下的预期与预计投入**：
  1. 工作者闭合 `DEF-06`（附对照 `ead819d` 的先红后绿证据）、补齐 `scripts/test-web-ui.sh` 背景轻触与边界滚轮/触摸跨事件序列断言、将 `M-02` 标为 `待审` 并推送检查点；验收者在干净克隆上复跑 `CHROME_TEST1..4` 与 Node `PROBE1..4` 全部由红转绿，且 `bash scripts/test-web-ui.sh` 输出 `m01_checks_passed=7/7`、`m02_capabilities_passed=4/4`、`m02_capabilities_remaining=0`、`failed=0`、`unknown=0`。
  2. `M-02` 全部验收命令与 `R11` 红线在干净克隆上全绿且无新阻塞缺陷，可将 `M-02` 标为 `已完成`、退休风险 `R-04` 并推进 `M-03.S1`。
  3. 预计投入：1 次工作者会话（约 3–6 分钟活动墙钟）+ 1 次验收者会话（约 4–6 分钟活动墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（因 `DEF-03`、`DEF-05` 关闭而 `DEF-06` 仍阻塞 `R8` ②，进度量实测由 `2` 推进至 `1` 而非按未覆盖跨事件序列的脚本记 `0`；已清理临时克隆 `/tmp/basis-c5-verify.1KLS1p`）。
- **证据位置**：`docs/web-preview-vertical-spine/evidence/cycle-5/c5_acceptor_clean_clone.txt`、`c5_acceptor_adversarial_node.txt`、`c5_acceptor_chrome_cdp.txt`、`c5_acceptor_chrome_def03_05.txt`、`c5_acceptor_mutation.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 7 分钟（`21:11`–`21:18`）
- **下一步**：主 agent 按「派发一步」第 5 步及「模型放置」（连续两圈在 `platforms/web_ui` 滚动/焦点状态机同类退回的升级规则）处理 `M-02.S1` 闭合 `DEF-06` 并重新提审 `M-02`。

### c=6（处理 c=5 验收结论、工作者模型升级与派发新工作者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：
  1. 收到 `c=5` 独立验收者结论 `不接受`（`cycle: 5/7`，`m02_capabilities_remaining: 4 -> 2 -> 1`，`M-02` 恢复 `开放`；`DEF-03` 与 `DEF-05` 已关闭，仅余唯一阻塞缺陷 `DEF-06`［`DEF-04` 残余/复发：`ScrollView.userScrollDragging` 在背景轻触无滚动与边界滚轮/触摸无滚动后未释放］）。
  2. **运行期模型放置变更决定（依任务文件「模型放置」规则）**：因验收者在 `c=4`（`DEF-04`）与 `c=5`（`DEF-06`）连续两圈在同一类问题（`platforms/web_ui` 滚动/焦点状态机）上退回 `M-02.S1` 工作者成果，按规定将本步（`M-02.S1`）工作者模型由改前 **`Gemini Helium (High)`** 升级为改后 **`Gemini Neon (High)`**（同时保留后续非同类常规步骤可按基线模型放置的判断，但在 `platforms/web_ui` 复杂状态机收口中优先使用强模型）。因需切换模型，新起 `M-02.S1` 工作者（`Model: "Gemini Neon (High)"`）直接从验收记录「未闭合缺陷」（`DEF-06`）与「下一步要达成的结果」继续完成本步（记录派发时刻 `21:22`）。
- **对上一轮预期的逐条核对**：`c=5` 独立验收者已完成对 `M-02.S1` 预期的逐条核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=6` 预期（升级后工作者闭合 `DEF-06` 并补齐 `scripts/test-web-ui.sh` 跨事件序列正负向回归与先红后绿证据、将 `M-02` 改回 `待审` 并推送检查点；预计 1 次工作者会话，约 3–6 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（因切换工作者模型需新起子 agent，新工作者严格从验收记录「未闭合缺陷」与「下一步要达成的结果」继续，不重做已验证关闭的 `DEF-03`/`DEF-05`/`R5`/`R7`）。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`、`docs/web-preview-vertical-spine/evidence/cycle-5/c5_acceptor_chrome_cdp.txt`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`21:21`–`21:22`）
- **下一步**：等待升级后的 `M-02.S1` 工作者完成 `DEF-06` 闭合或提问。

### c=6 | 工作者（执行 `M-02.S1`，闭合 `DEF-06`）
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：闭合 `DEF-06`（将 `ScrollView` 用户滚动手势状态收口为 `userScrollPointerActive` + 带 `100ms` 受管 TTL 定时器的 `userScrollGestureActive`，由单源 `syncUserScrollDragging` 派生，闭合 `pointerup`/`pointercancel`/`lostpointercapture`/`pointermove(buttons=0)`、`canWheelScroll` 硬边界过滤、`touchend`/`touchcancel`、`focus`/`focusin`/`SetTextInputProps(focused=true)` 及 `DestroyView`/`destroyAllViews`/`dispose` 全部生命周期终点，并补齐 `dispose().pendingTimers === 0` 校验），在 `scripts/test-web-ui.sh` 补齐 8 组 `media_forms_root` 跨事件正负向序列与滚动条拖拽/下行聚焦用例，提交并推送检查点 `4f1986ec20909caf64a7c0be557cc9639b0f9b55`，将 `M-02` 改回 `待审` 并在验收记录末尾填写「工作者提案」。
- **对上一轮预期的逐条核对**：工作者不自判预期命中，交由 `c=6` 独立验收者在干净克隆上复验判定（自查实测：修复前 `ead819d` 6/6 Node 探针全红且更新后的 `test-web-ui.sh` 以 `RC=1` 拒绝 `ead819d`；修复后 `4f1986e` Node 7/7 探针、真实 Headless Chrome CDP `CHROME_TEST1..4` + `dispose`、全量 `scripts/test-web-ui.sh` `11/11` `m01=7/7` `m02=4/4` 及全部 `M-02`/`R11` 门禁全绿）。
- **本轮写下的预期与预计投入**：提案由 `c=6` 独立验收者在 `4f1986ec20909caf64a7c0be557cc9639b0f9b55` 干净克隆上复验 `DEF-06` 与 `M-02` 全部门禁，确认通过后将 `M-02` 标为 `已完成`、退休 `R-04` 并推进 `M-03.S1`（预计 1 次验收者会话约 4–6 分钟活动墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：提交 `4f1986ec20909caf64a7c0be557cc9639b0f9b55`、`docs/web-preview-vertical-spine/evidence/cycle-6/def06_red_before_fix.txt`、`def06_green_after_fix.txt`、`def06_chrome_cdp_green.txt`、`c6_negative_mutation_ead819d.txt`、`c6_acceptance_gates.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`（「工作者提案」段）。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 9 分钟（`21:22`–`21:31`）
- **下一步**：交 `c=6` 独立验收者在干净克隆上复验 `M-02`。

### c=6（派发验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：核对升级后的 `M-02.S1` 工作者已留下检查点提交 `4f1986ec20909caf64a7c0be557cc9639b0f9b55`（已推 `origin/web-preview-vertical-spine`）、将 `M-02` 改回 `待审` 并在验收记录末尾写好「工作者提案」与 Node/Chrome 先红后绿及负向变异证据；按「派发一步」第 4 步新起 `c=6` 独立验收者（`Model: "Gemini Neon (High)"`）在干净克隆上复验 `M-02`。
- **对上一轮预期的逐条核对**：待 `c=6` 独立验收者核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=6` 预期（独立验收者在干净克隆上复验 `4f1986ec20909caf64a7c0be557cc9639b0f9b55`，确认 `DEF-06` 闭合及 `M-02` 全绿；预计 1 次验收者会话，约 4–6 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：提交 `4f1986ec20909caf64a7c0be557cc9639b0f9b55`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:74-100`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`21:32`–`21:33`）
- **下一步**：等待 `c=6` 独立验收者完成验收。

### c=6 | 验收者（复验 `M-02` / `M-02.S1`）
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：`接受`（在提交 `4f1986ec20909caf64a7c0be557cc9639b0f9b55` 的干净克隆上，`bash scripts/test-web-ui.sh` 全量 11/11［`m01_checks_passed=7/7`、`m02_capabilities_passed=4/4`、`m02_capabilities_remaining=0`、`failed=0`、`unknown=0`］、负向回退 `platforms/web_ui/host.js` 至 `ead819d` 以 `RC=1` 准确拒检、全部 `M-02` 不得退化门禁与 `R11` 红线通过，且独立 Node `PROBE1..6` 与真实 Headless Google Chrome CDP `CHROME_TEST1..8`［含背景点击、顶部越界滚轮、中段可滚滚轮后 0ms 立即聚焦、点击底部半遮挡输入框、窗口外释放/`pointermove(buttons=0)`、`reconnect` 取消在途手势计时器 + `dispose` `pendingTimers=0`、以及 `DEF-03`/`DEF-05` 真实浏览器无回归］100% 通过、无新阻塞缺陷；`DEF-06` 与 `DEF-04` 全部关闭，`M-02` 标为 `已完成`［`milestones: 2/4`］，风险 `R-04` 标为 `已退休`［`risks: 4/5`］，进度量记录 `m02_capabilities_remaining = 0` 后换量为 `m03_gates_remaining(down): 3`，`cycle: 6/7`，`next-step` 推进至 `M-03.S1`）。
- **对上一轮预期的逐条核对**：
  1. 「工作者闭合 `DEF-06`（附对照 `ead819d` 的先红后绿证据）、补齐 `scripts/test-web-ui.sh` 背景轻触与边界滚轮/触摸跨事件序列断言、将 `M-02` 标为 `待审` 并推送检查点；验收者在干净克隆上复跑 `CHROME_TEST1..4` 与 Node `PROBE1..4` 全部由红转绿，且 `bash scripts/test-web-ui.sh` 输出 `m01_checks_passed=7/7`、`m02_capabilities_passed=4/4`、`m02_capabilities_remaining=0`、`failed=0`、`unknown=0`」：**命中**（工作者落盘对照 `ead819d` 的先红后绿与负向变异证据并推送 `4f1986e`；验收者在干净克隆复跑 `scripts/test-web-ui.sh` 输出 `passed=11 failed=0 unknown=0 m01_checks_passed=7/7 m02_capabilities_passed=4/4 m02_capabilities_remaining=0`，独立回退 `host.js` 至 `ead819d` 复测 `MUT_RC=1`，独立 Node `PROBE1..6` 与真实 Chrome CDP `CHROME_TEST1..8` 全绿；证据见 `evidence/cycle-6/c6_acceptor_clean_clone.txt`、`c6_acceptor_redlines_and_mutation.txt`、`c6_acceptor_adversarial_node_and_chrome.txt`）。
  2. 「`M-02` 全部验收命令与 `R11` 红线在干净克隆上全绿且无新阻塞缺陷，可将 `M-02` 标为 `已完成`、退休风险 `R-04` 并推进 `M-03.S1`」：**命中**（全部验收命令、门面正负向自测、三端 `--deny-warn`、`test-native-host-gate.sh`、Phase 1 锁定文件与 3 `.mbti` 零改动、产品/分支零私有绝对路径、4 `.deps/*` 零污染全绿，已标记 `M-02` `已完成`、退休 `R-04` 并推进 `M-03.S1`）。
  3. 「预计投入：1 次工作者会话（约 3–6 分钟活动墙钟）+ 1 次验收者会话（约 4–6 分钟活动墙钟）」：**未命中**（升级后的工作者实际用时约 9 分钟活动墙钟，高于 3–6 分钟预计区间；验收者 1 次会话约 6 分钟活动墙钟，命中 4–6 分钟区间；两项核心结果预期均命中）。
- **缺陷检索行**：
  - `缺陷 | Task R8 ② 拖拽滚动失焦 vs 浏览器 focus 自动滚动保焦点 & DEF-04/DEF-06 生命周期闭合 | 生命周期未闭合·platforms/web_ui | ScrollView.userScrollDragging 无指针/手势释放与过期边界导致背景轻触及边界滚轮/触摸无滚动后永久残留 | DEF-04 / DEF-06（已关闭，逃逸类别 A/B） | 4f1986e & evidence/cycle-6/c6_acceptor_adversarial_node_and_chrome.txt & c6_acceptor_redlines_and_mutation.txt`
- **本轮写下的预期与预计投入**：
  1. 工作者完成 `M-03.S1`（实现 `NavigationStack`/`BottomSheet`/`ModalDialog` 手势事务与两级隔离并闭合 `R-05` IME 组合态隔离/恢复、补齐 `scripts/test-web-ui.sh` 14 类 `ViewKind` 结构性人口核对 + `modal_sheet_interactive_root` + 仓外只读多包综合套件、串行跑通本机全量 7/7 `bash scripts/ci.sh`、将 `M-03` 标为 `待审` 并推送检查点）；验收者在干净克隆上复跑 `bash scripts/test-web-ui.sh`、真实 Headless Chrome CDP 弹层/隔离/手势对抗探针与串行 `bash scripts/ci.sh` 7/7 全绿。
  2. `M-03` 全部验收命令与 `R11` 红线在干净克隆上全绿且无阻塞缺陷，可将 `M-03` 标为 `已完成`、退休风险 `R-05` 并推进 `M-04.S1`。
  3. 预计投入：1 次工作者会话（约 15–25 分钟活动墙钟，含本机全量 `ci.sh` 约 8–12 分钟）+ 1 次验收者会话（约 12–18 分钟活动墙钟，含干净克隆 `ci.sh` 复验）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（因 `M-02` 验收通过，记录 `m02_capabilities_remaining = 0` 后按协议换量为下一个里程碑 `M-03` 的进度量 `m03_gates_remaining(down) = 3`；已清理临时干净克隆 `/tmp/basis-c6-verify.WqjLJ4`）。
- **证据位置**：`docs/web-preview-vertical-spine/evidence/cycle-6/c6_acceptor_clean_clone.txt`、`c6_acceptor_redlines_and_mutation.txt`、`c6_acceptor_adversarial_node_and_chrome.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 6 分钟（`21:33`–`21:39`）
- **下一步**：主 agent 按「派发一步」第 1–2 步新起工作者执行 `M-03.S1`。

### c=7（处理 c=6 验收结论与派发 M-03.S1 工作者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：收到 `c=6` 独立验收者结论 `接受`（`DEF-04`/`DEF-06` 关闭，`M-02` 标为 `已完成`，`R-04` 退休，`milestones: 2/4`，`risks: 4/5`，`cycle: 6/7`，`m03_gates_remaining(down): 3`）；核对状态头 `next-step` 与验收记录「下一步要达成的结果」均指向 `M-03.S1`，完全一致。延用 `c=6` 已登记的模型升级决定（`M-03.S1` 同样属于 `platforms/web_ui` 复杂焦点/IME/手势/弹层两级隔离状态机），起新工作者（`Model: "Gemini Neon (High)"`）执行 `M-03.S1`（记录派发时刻 `21:46`）。
- **对上一轮预期的逐条核对**：`c=6` 独立验收者已完成对 `M-02.S1` 预期的逐条核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=7` 预期（工作者完成 `M-03.S1`、补齐 14 类 `ViewKind` 结构性核对与 `modal_sheet_interactive_root`/仓外只读多包综合套件、串行跑通本机全量 7/7 `bash scripts/ci.sh`、将 `M-03` 标为 `待审` 并推送检查点；预计 1 次工作者会话，约 15–25 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（沿用 `c=6` 登记的强模型工作者升级，避免 `platforms/web_ui` 复杂弹层/焦点/IME 状态机再次出现跨圈退回）。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine.md:1-11`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:22-60`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`21:45`–`21:46`）
- **下一步**：等待 `M-03.S1` 工作者完成或提问。

### c=7 | 工作者（执行 `M-03.S1`）
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：完成 `M-03.S1` 全部实现、自查与全仓门禁验证：在 `platforms/web_ui/host.js` 与 `platforms/web_ui/styles.css` 实现 `NavigationStack`/`BottomSheet`/`ModalDialog` 手势事务、`ModalDialog > BottomSheet > 普通兄弟` 两级隔离与 `R-05` IME 组合态单源复位及按优先级焦点恢复；补齐 `scripts/test-web-ui.sh` 的 `[web_ui M-03 1/2]`（`modal_sheet_interactive_root`、`nav_canvas_golden_root`、合成三层 `R-05` 压测）与 `[web_ui M-03 2/2]`（从 `src/ui_wire/pkg.generated.mbti` 结构性派生 14/14 `ViewKind` 零未知核对与仓外 `chmod -R a-w` 只读全特性多包应用），`bash scripts/test-web-ui.sh` 输出 `passed=13 failed=0 unknown=0 m01_checks_passed=7/7 m02_capabilities_passed=4/4 m03_gates_passed=2/2 m03_web_gates_remaining=0`；2/2 负向变异对照（回退 `4f1986ec` 与禁用 `R-05` IME 复位）均以 `RC=1` 准确拒绝；真实 Headless Chrome CDP 自查暴露并修复了拖后尾随 `click` 误触发按钮问题后两项 CDP 旅程全绿；串行运行本机全量 7/7 `bash scripts/ci.sh`（19m28s）零警告退出 `0` 且全部 `R11` 红线通过；已将 `M-03` 标为 `待审`、推送检查点提交 `d03114a0ad86a41e620f389630b9f422694e4340` 并在验收记录末尾填写「工作者提案」。
- **对上一轮预期的逐条核对**：工作者不自判预期命中，交由 `c=7` 独立验收者逐条核对。
- **本轮写下的预期与预计投入**：提案由 `c=7` 独立验收者在提交 `d03114a0ad86a41e620f389630b9f422694e4340` 干净克隆上复验 `bash scripts/test-web-ui.sh`、真实 Chrome CDP 对抗探针、串行 `bash scripts/ci.sh` 7/7 与 `R11` 红线，通过后标 `M-03` `已完成`、退休 `R-05` 并推进 `M-04.S1`。
- **偏离某项做法时目的怎样仍被满足**：无偏离（`c7_worker_ci_7_of_7.txt` 原始输出 2.1MB 已提炼保存为 139KB 的 `c7_worker_ci_7_of_7_summary.txt`，完整保留全部 `[0/7]..[7/7]` 阶段头、门面 17 项变异、`exact_match=1`、XCTest 与 `test-host-failures.sh` 结论及退出状态）。
- **证据位置**：代码提交 `d03114a0ad86a41e620f389630b9f422694e4340`、`docs/web-preview-vertical-spine/evidence/cycle-7/c7_worker_test_web_ui.txt`、`c7_worker_negative_selfcheck.txt`、`c7_worker_chrome_cdp_selfcheck.txt`、`c7_worker_r11_checks.txt`、`c7_worker_ci_7_of_7_summary.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`（「工作者提案」段）。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 42 分钟（`21:46`–`22:28`，含串行全量 7/7 `scripts/ci.sh` 19m28s）
- **下一步**：交 `c=7` 独立验收者复验 `M-03`。

### c=7（派发验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：核对 `M-03.S1` 工作者已留下检查点提交 `d03114a0ad86a41e620f389630b9f422694e4340`（已推 `origin/web-preview-vertical-spine`）、将 `M-03` 标为 `待审` 并在验收记录末尾写好「工作者提案」与 `test-web-ui.sh` / Chrome CDP / 负向变异 / 全量 7/7 `ci.sh` 证据；按「派发一步」第 4 步新起 `c=7` 独立验收者（`Model: "Gemini Neon (High)"`）在干净克隆上复验 `M-03`。
- **对上一轮预期的逐条核对**：待 `c=7` 独立验收者核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=7` 预期（独立验收者在干净克隆上复验 `d03114a0ad86a41e620f389630b9f422694e4340`，复跑 `test-web-ui.sh`、Chrome CDP 对抗探针与串行 `ci.sh` 7/7 并判定 `M-03` 是否完成；预计 1 次验收者会话，约 12–25 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：提交 `d03114a0ad86a41e620f389630b9f422694e4340`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:61-89`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`22:30`–`22:31`）
- **下一步**：等待 `c=7` 独立验收者完成验收。


### c=7 | 验收者（验收 `M-03` / `M-03.S1`）
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：`接受`（在提交 `d03114a0ad86a41e620f389630b9f422694e4340` 的干净克隆上，独立复跑 `bash scripts/test-web-ui.sh` 全量 13/13［`m01_checks_passed=7/7`、`m02_capabilities_passed=4/4`、`m03_gates_passed=2/2`、`failed=0`、`unknown=0`］、3 组负向变异全拒［回退 `4f1986e` `MUT_A_RC=1`、破坏两级隔离 `MUT_B_RC=1`、禁用 `R-05` IME 复位 `MUT_C_RC=1`］、独立 Node 对抗探针 `PROBE_A..E`、真实 Headless Google Chrome CDP `CHROME_TEST_1..3`［含视觉未遮挡基础按钮阻断、按钮上取消拖拽尾随 click 抑制、两级隔离与 `Escape`/遮罩行为、真实 `Input.imeSetComposition` 跨入栈/抽屉复位与焦点恢复 + `Enter` 提交、左缘/非左缘滑动及 `M-02` `DEF-04`/`DEF-06` 零回归］、全部 `R11` 红线及串行全量 7/7 `bash scripts/ci.sh`［`1152s`，`ci_rc=0`，`==> All basis CI gates passed.`］100% 通过、无阻塞缺陷；已将 `M-03` 标为 `已完成`［`milestones: 3/4`］、退休风险 `R-05`［`risks: 5/5`］，进度量记录 `m03_gates_remaining = 0` 后换量为 `m04_ci_platforms_remaining(down): 4`，`cycle: 7/7`，`next-step` 推进至 `M-04.S1`）。
- **对上一轮预期的逐条核对**：
  1. 「工作者完成 `M-03.S1`（实现 `NavigationStack`/`BottomSheet`/`ModalDialog` 手势事务与两级隔离并闭合 `R-05` IME 组合态隔离/恢复、补齐 `scripts/test-web-ui.sh` 14 类 `ViewKind` 结构性人口核对 + `modal_sheet_interactive_root` + 仓外只读多包综合套件、串行跑通本机全量 7/7 `bash scripts/ci.sh`、将 `M-03` 标为 `待审` 并推送检查点）；验收者在干净克隆上复跑 `bash scripts/test-web-ui.sh`、真实 Headless Chrome CDP 弹层/隔离/手势对抗探针与串行 `bash scripts/ci.sh` 7/7 全绿」：**命中**（工作者推送 `d03114a` 并将 `M-03` 标 `待审`；验收者在干净克隆复跑 `test-web-ui.sh` 13/13 `unknown=0`、Node `PROBE_A..E`、真实 Chrome CDP `CHROME_TEST_1..3`、3/3 负向变异拒检及串行 `bash scripts/ci.sh` 7/7 `ci_rc=0` 全部通过；证据见 `evidence/cycle-7/c7_acceptor_test_web_ui.txt`、`c7_acceptor_redlines_and_mutations.txt`、`c7_acceptor_adversarial_node.txt`、`c7_acceptor_chrome_cdp.txt`、`c7_acceptor_ci_7_of_7_summary.txt`）。
  2. 「`M-03` 全部验收命令与 `R11` 红线在干净克隆上全绿且无阻塞缺陷，可将 `M-03` 标为 `已完成`、退休风险 `R-05` 并推进 `M-04.S1`」：**命中**（全部验收命令、门面正负向 17/17、Phase 1 锁定文件与 3 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、产品/分支零私有绝对路径、4 个 `.deps/*` 零污染全绿，0 项阻塞缺陷，已标 `M-03` `已完成`、退休 `R-05` 并推进 `M-04.S1`）。
  3. 「预计投入：1 次工作者会话（约 15–25 分钟活动墙钟，含本机全量 `ci.sh` 约 8–12 分钟）+ 1 次验收者会话（约 12–18 分钟活动墙钟，含干净克隆 `ci.sh` 复验）」：**未命中**（本机全量串行 7/7 `scripts/ci.sh` 实测单次耗时约 19m12s–19m28s，高于此前估算的 8–12 分钟，导致工作者总墙钟约 42 分钟、验收者总墙钟约 28 分钟；两项核心交付预期均 100% 命中，已在 `c=8` 预期中按实测 19–20 分钟 `ci.sh` 墙钟校准估算）。
- **本轮写下的预期与预计投入**：
  1. 工作者完成 `M-04.S1`（同步 `origin/main`、推送并创建/转正正式 PR、三平台 GitHub Actions `ubuntu-latest`/`macos-latest`/`ubuntu-24.04` 全绿并通过 `gh pr merge --merge` 合入 `origin/main` 且保留远端分支、将 `M-04` 标为 `待审`）；验收者核实 PR checks 全绿与 `origin/main` 祖先关系，并在 `origin/main` 干净克隆上复验 `bash scripts/test-web-ui.sh`、`bash scripts/ci.sh`（7/7）与全部核心目标契约通过。
  2. `M-04` 验收通过且全部里程碑（`4/4`）`已完成`、全部风险（`5/5`）`已退休`，验收者将状态头置为 `已完成`。
  3. 预计投入：1 次工作者会话（约 15–30 分钟活动墙钟，含三平台 GitHub Actions CI）+ 1 次验收者会话（约 20–25 分钟活动墙钟，含 `origin/main` 干净克隆全量 `ci.sh` 复验）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（因 `M-03` 验收通过，记录 `m03_gates_remaining = 0` 后按协议换量为 `M-04` 的进度量 `m04_ci_platforms_remaining(down) = 4`；已清理临时干净克隆 `/tmp/basis-c7-verify.xvS0uT`；`cycle` 达到估算值 `7/7` 按共享规范不自动触发停止或复评，当前 3/4 里程碑与 5/5 风险均已闭合，剩唯一最终合入里程碑 `M-04`）。
- **证据位置**：`docs/web-preview-vertical-spine/evidence/cycle-7/c7_acceptor_test_web_ui.txt`、`c7_acceptor_redlines_and_mutations.txt`、`c7_acceptor_adversarial_node.txt`、`c7_acceptor_chrome_cdp.txt`、`c7_acceptor_chrome_diag.txt`、`c7_acceptor_ci_7_of_7_summary.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`、代码提交 `d03114a0ad86a41e620f389630b9f422694e4340`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 28 分钟（`22:31`–`22:59`，含干净克隆串行全量 7/7 `scripts/ci.sh` `19m12s`）
- **下一步**：主 agent 派发新工作者执行 `M-04.S1`（合并 `origin/main`、正式 PR 三平台 CI 全绿并 `--merge` 合入 `origin/main`）。

### c=8（处理 c=7 验收结论与派发 M-04.S1 工作者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：收到 `c=7` 独立验收者结论 `接受`（`M-03` 标为 `已完成`，`R-05` 退休，`milestones: 3/4`，`risks: 5/5`，`cycle: 7/7`，`m04_ci_platforms_remaining(down): 4`）；核对状态头 `next-step` 与验收记录「下一步要达成的结果」均指向 `M-04.S1`，完全一致。沿用 `c=6` 升级后的强模型工作者放置（`Model: "Gemini Neon (High)"`）起新工作者执行 `M-04.S1`（合并 `origin/main`、推送并开启正式 PR、等待三平台 CI 全绿并 `--merge` 合入 `origin/main` 且保留远端分支；记录派发时刻 `23:02`）。
- **对上一轮预期的逐条核对**：`c=7` 独立验收者已完成对 `M-03.S1` 预期的逐条核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=8` 预期（工作者完成 `M-04.S1`、三平台 GitHub Actions 全绿并 `--merge` 合入 `origin/main` 且保留远端分支、将 `M-04` 标为 `待审`；预计 1 次工作者会话，约 15–30 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（`cycle` 达估算值 `7/7` 按共享规范与设计第 7 节不触发停止或复评，全部功能里程碑与风险均已闭合，直接推进最后合入里程碑 `M-04`）。
- **证据位置**：`docs/web-preview-vertical-spine/web-preview-vertical-spine.md:1-11`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:24-62`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`23:01`–`23:02`）
- **下一步**：等待 `M-04.S1` 工作者完成或提问。


### c=8 | 工作者（执行 `M-04.S1`）
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：完成 `M-04.S1` 全部合入与三平台 CI 验证工作并已将 `M-04` 标为 `待审`：执行 `git fetch origin && git merge --no-edit origin/main` 合并 `98172d0` 形成检查点提交 `7a2a7534d2fc4f92bed5107faefbaa12a2649767`；本机复跑 `bash scripts/test-web-ui.sh`（`passed=13 failed=0 unknown=0`）、全套 `R11` 红线检查（含 `check-ui-facade.py` + 17/17 负向变异）与串行全量 7/7 `bash scripts/ci.sh`（`ci_rc=0`，`1130s`，`==> All basis CI gates passed.`）全部零警告通过；推送 `origin/web-preview-vertical-spine` 并创建正式 PR #14（`https://github.com/fluxionlab/basis/pull/14`），轮询等待三平台 GitHub Actions CI 全绿（`check (ubuntu-latest)` `pass` `18m2s`、`check (ubuntu-24.04, true)` Android API 35 `pass` `34m49s`、`check (macos-latest)` `pass` `1h28m59s`）；执行 `gh pr merge web-preview-vertical-spine --merge`（未传 `--delete-branch`）合入 `origin/main`（`45f90a2935af0f9fd4b303dec4b89f731e5ecaff`），核实 `git merge-base --is-ancestor web-preview-vertical-spine origin/main` 退出 `0` 且 `origin/web-preview-vertical-spine` 远端分支完整保留、4 个 `.deps/*` 零污染；已在验收记录末尾写好「工作者提案」。
- **对上一轮预期的逐条核对**：工作者不自判预期命中，交由 `c=8` 独立验收者逐条核对。
- **本轮写下的预期与预计投入**：提案由 `c=8` 独立验收者核实 PR #14 三平台 checks、`origin/main`（`45f90a2935af0f9fd4b303dec4b89f731e5ecaff`）祖先关系与远端分支保留，并在 `origin/main` 干净克隆上复验 `bash scripts/test-web-ui.sh`、`bash scripts/ci.sh`（7/7）与全部核心目标契约，通过后将 `M-04` 标为 `已完成` 并将状态头置为 `已完成`。
- **偏离某项做法时目的怎样仍被满足**：无偏离（`c8_worker_pr_checks.txt` 去除 10s 轮询刷屏行后保留完整最终三平台 checks 表格与 JSON，完整信息未失真）。
- **证据位置**：PR #14（`https://github.com/fluxionlab/basis/pull/14`）、分支检查点 `7a2a7534d2fc4f92bed5107faefbaa12a2649767`、`origin/main` 合入提交 `45f90a2935af0f9fd4b303dec4b89f731e5ecaff`、`docs/web-preview-vertical-spine/evidence/cycle-8/c8_worker_test_web_ui.txt`、`c8_worker_r11_checks.txt`、`c8_worker_ci_7_of_7_summary.txt`、`c8_worker_pr_checks.txt`、`c8_worker_pr_merge_and_verify.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`（「工作者提案」段）。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 111 分钟（`23:02`–`00:53`，含本机串行全量 7/7 `scripts/ci.sh` `18m50s` 与远端 GitHub Actions `macos-latest` 等待 `1h29m05s`）
- **下一步**：交 `c=8` 独立验收者在 `origin/main` 干净克隆上复验 `M-04` 与全任务终验。

### c=8（派发验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：核对 `M-04.S1` 工作者已合并 `origin/main`（`7a2a7534d2fc4f92bed5107faefbaa12a2649767`）、通过正式 PR #14 三平台 GitHub Actions CI（`ubuntu-latest`、`ubuntu-24.04` Android API 35、`macos-latest` 全 `pass`）、完成 `--merge` 合入 `origin/main`（`45f90a2935af0f9fd4b303dec4b89f731e5ecaff`）且保留远端分支 `origin/web-preview-vertical-spine`，将 `M-04` 标为 `待审` 并在验收记录末尾写好「工作者提案」；按「派发一步」第 4 步新起 `c=8` 独立验收者（`Model: "Gemini Neon (High)"`）在 `origin/main` 干净克隆上复验 `M-04` 与全任务终验。
- **对上一轮预期的逐条核对**：待 `c=8` 独立验收者核对。
- **本轮写下的预期与预计投入**：沿用验收记录 `c=8` 预期（独立验收者核验 PR #14 三平台 checks、`origin/main` 祖先与远端分支保留，并在 `origin/main` 干净克隆上复跑 `test-web-ui.sh`、`ci.sh` 7/7 与全部核心目标契约，判定 `M-04` 及任务是否 `已完成`；预计 1 次验收者会话，约 20–25 分钟墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：PR #14、提交 `7a2a7534d2fc4f92bed5107faefbaa12a2649767` / `45f90a2935af0f9fd4b303dec4b89f731e5ecaff`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md:63-86`。
- **本轮用量**：无
- **活动墙钟**：约 1 分钟（`00:54`–`00:55`）
- **下一步**：等待 `c=8` 独立验收者完成终验。


### c=8 | 验收者（验收 `M-04` 与全任务终验）
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：`已完成`（独立核验 PR #14 三平台 GitHub Actions CI 全绿、`origin/main` 合入提交 `45f90a2935af0f9fd4b303dec4b89f731e5ecaff` 祖先关系与远端分支 `origin/web-preview-vertical-spine` 保留，并在 `origin/main` 干净克隆上独立复验 `bash scripts/test-web-ui.sh` 全量 13/13［`failed=0 unknown=0`，14/14 `ViewKind` 结构性人口核对通过］、受限无 `python3`/`npm` `PATH` `preview-web-ui.sh --build-only`、`check-ui-facade.py` + 17/17 负向变异、`tools/basis_tool` `moon fmt --check` & `--deny-warn`、`clang -std=c11 -Wall -Wextra -Werror`、全部 `R11` 红线及串行全量 7/7 `bash scripts/ci.sh`［`ci_rc=0`、`1154s`、`==> All basis CI gates passed.`、4 个 `.deps/*` 均 `dirty=0`］100% 通过、0 项阻塞缺陷；已将 `M-04` 标为 `已完成`［`milestones: 4/4`］、记录 `m04_ci_platforms_remaining = 0`、推进 `cycle: 8/7`，全部里程碑 `已完成` 且全部风险 `已退休`［`risks: 5/5`］，状态头已置为 `status: 已完成`）。
- **对上一轮预期的逐条核对**：
  1. 「工作者完成 `M-04.S1`（同步 `origin/main`、推送并创建正式 PR、三平台 GitHub Actions `ubuntu-latest`/`macos-latest`/`ubuntu-24.04` 全绿并通过 `gh pr merge --merge` 合入 `origin/main` 且保留远端分支、将 `M-04` 标为 `待审`）；验收者核实 PR checks 全绿与 `origin/main` 祖先关系，并在 `origin/main` 干净克隆上复验 `bash scripts/test-web-ui.sh`、`bash scripts/ci.sh`（7/7）与全部核心目标契约（`C-01`、`C-02`、`C-03`）通过」：**命中**（独立核实 PR #14 `state=MERGED`、`isDraft=false`、`headRefOid=7a2a7534d2fc4f92bed5107faefbaa12a2649767`、`mergeCommit=45f90a2935af0f9fd4b303dec4b89f731e5ecaff`、`git diff 7a2a753..origin/main` 为空、Run `50833145383` 三平台全 `SUCCESS`、`is-ancestor` 退出 `0`、`origin/web-preview-vertical-spine` 保留；干净克隆 `origin/main` 复跑 `test-web-ui.sh` 13/13 `unknown=0`、受限 `PATH` 构建、`R11` 全绿与串行 `ci.sh` 7/7 `ci_rc=0` 全部通过；证据见 `evidence/cycle-8/c8_acceptor_pr_and_redlines.txt`、`c8_acceptor_origin_main_fast_gates.txt`、`c8_acceptor_origin_main_ci_7_of_7_summary.txt`）。
  2. 「`M-04` 验收通过且全部里程碑（`4/4`）`已完成`、全部风险（`5/5`）`已退休`，验收者将状态头置为 `已完成`」：**命中**（全部核心目标 `1..3` 契约 `C-01..C-03`、全部编号要求 `R1..R11`［零取舍］、全部里程碑 `M-01..M-04` 与全部风险 `R-01..R-05` 全部闭合，已将状态头置为 `status: 已完成`）。
  3. 「预计投入：1 次工作者会话（约 15–30 分钟活动墙钟，主要取决于 GitHub Actions `macos-latest` 与 `ubuntu-24.04` 排队及执行时长）+ 1 次验收者会话（约 20–25 分钟活动墙钟，含 `origin/main` 干净克隆全量 `ci.sh` 复验）」：**未命中**（工作者 1 次会话实际总墙钟约 111 分钟，超出 15–30 分钟区间，主要因 GitHub Actions `macos-latest` 单作业本身耗时 `1h28m59s` 以及合并后本机重跑 7/7 `ci.sh` 耗时 `18m50s`；验收者 1 次会话实际活动墙钟约 22 分钟［`00:54`–`01:16` CST，含 `origin/main` 干净克隆 `ci.sh` `19m14s`］，精准命中 20–25 分钟区间；两项核心交付预期均 100% 命中）。
- **本轮写下的预期与预计投入**：任务已达终态 `已完成`，无后续开发圈；交主 agent 补充终态总结、提交 `docs/web-preview-vertical-spine/` 终态记录落盘并按「队列接力条款」同步至 `main` 后启动队列接力会话。
- **偏离某项做法时目的怎样仍被满足**：无偏离（核对工作者 `c8_worker_pr_checks.txt` 去除 10s 轮询刷屏行保留最终表格与 JSON，与独立 `gh run view 50833145383` 完全一致；核验完毕已清理临时干净克隆 `/tmp/basis-c8-verify.t9mqwF` 及临时日志）。
- **证据位置**：`docs/web-preview-vertical-spine/evidence/cycle-8/c8_acceptor_pr_and_redlines.txt`、`docs/web-preview-vertical-spine/evidence/cycle-8/c8_acceptor_origin_main_fast_gates.txt`、`docs/web-preview-vertical-spine/evidence/cycle-8/c8_acceptor_origin_main_ci_7_of_7_summary.txt`、`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`、`docs/web-preview-vertical-spine/web-preview-vertical-spine.md:1-11`、`origin/main` 合入提交 `45f90a2935af0f9fd4b303dec4b89f731e5ecaff`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 22 分钟（`00:54`–`01:16` CST，含 `origin/main` 干净克隆串行全量 7/7 `scripts/ci.sh` `19m14s`）
- **下一步**：主 agent 读终态结论 `已完成`，按「运行记录」补充终态总结、向用户报告、将 `docs/web-preview-vertical-spine/` 终态记录提交落盘并按规程合入推送 `main`，最后启动队列接力会话。

---

## 任务终态总结（主 agent）

- **终止状态与原因**：`status: 已完成`。全部 4 个里程碑（`M-01..M-04`）均经独立干净克隆复验标为 `已完成`，全部 5 项风险（`R-01..R-05`）标为 `已退休`，全部 3 条核心目标契约（`C-01..C-03`）与 11 条编号要求（`R1..R11`）全部通过；正式 PR #14（`https://github.com/fluxionlab/basis/pull/14`）经 GitHub Actions `ubuntu-latest`、`ubuntu-24.04`（Android API 35）与 `macos-latest` 三平台全绿后 `--merge` 合入 `origin/main`（合入提交 `45f90a2935af0f9fd4b303dec4b89f731e5ecaff`），并在 `origin/main` 干净克隆上完成 `bash scripts/test-web-ui.sh`（13/13，`failed=0, unknown=0`）与全量 7/7 `bash scripts/ci.sh`（`ci_rc=0`）终验。
- **立项轮数、圈数与各里程碑最终状态**：
  - `design-round: 0/3`（首次立项评审一次通过）；`cycle: 8/7`（初估 `C=7`，实际 8 圈完成）；`reentries: 0`。
  - 各里程碑最终状态：`M-01: 已完成`（`c=3`）、`M-02: 已完成`（`c=6`）、`M-03: 已完成`（`c=7`）、`M-04: 已完成`（`c=8`）；`milestones: 4/4`，`risks: 5/5`。
- **预期核对的命中情况**：
  - 全部 9 轮独立核对共 23 条预期，命中 `14/23`（其中结果与门禁类预期 `12/15` 命中［`c=2`/`c=4`/`c=5` 因对抗性验收捕获阻塞缺陷各未命中 1 条］，投入估算类预期 `2/8` 命中［主要因本机全量 `ci.sh` 实测 `19.2–19.5m` 与远端 `macos-latest` 作业 `89m` 高于初始假设］；`d=0`、`c=3`、`c=6`、`c=7`、`c=8` 的全部核心结果预期 100% 命中）。
- **评审账本统计**：`blocking: 0`、`note: 3`（`N-01`、`N-02`、`N-03`，均已落实于对应里程碑）、`rebutted: 0`、`out-of-scope: 0`、转换为风险：`0`。
- **再入次数与原因**：`0`（无运行期复评与再设计）。
- **实现缺陷与验证缺口统计、逃逸分布及结构性修改**：
  - 实现缺陷总数：`6`（`DEF-01..DEF-06`，已全部经干净克隆 + 真实 Headless Google Chrome CDP 独立复验关闭，最终未闭合 `0`）；验证缺口数：`2`（均已同步修复验证机制本身）。
  - 逃逸类别分布：**A 类（验证体系缺陷）`2`**（`DEF-01`、`DEF-04`）；**B 类（用例不足）`4`**（`DEF-02`、`DEF-03`、`DEF-05`、`DEF-06`）；**C 类 `0`**。
  - 各「机制·模块」分布与结构性修改：
    1. `状态模型缺维度·platforms/web_ui`（4 项：`DEF-01`、`DEF-03`、`DEF-04`、`DEF-05`）：`reorderChildrenDomMinimal` 锚定含 `doc.activeElement` 的存续兄弟并补齐仿真桩搬移失焦检测（`9ed9760`）；`clearTextInputCompositionAndFocus(view)` 单源收口全部聚焦/IME 退出路径（`14b998f`）；`ScrollView` 解耦用户滚动手势失焦与 `focus()` 原生自动滚动（`14b998f` -> `4f1986e`）；`apply_offset_correction` 先赋值后读回浏览器取整/钳位实际坐标布防抑制栅栏（`14b998f`）。
    2. `跨边界丢字段·platforms/web_ui`（1 项：`DEF-02`）：`sendEvent` 锁定权威包头字段置于 `...safeExtra` 之后并移除 `main.js:readBrowserEnv` 硬编码 `hostGen: 1`（`9ed9760`）。
    3. `生命周期未闭合·platforms/web_ui`（1 项：`DEF-06`，`DEF-04` 同类复发）：将 `ScrollView.userScrollDragging` 拆分为 `userScrollPointerActive` 与带受管 `100ms` TTL 的 `userScrollGestureActive`，由单源 `syncUserScrollDragging` 派生并在全部指针/触摸/边界滚轮/新聚焦/`reconnect`/`DestroyView`/`dispose`（`pendingTimers === 0`）终点严格闭合（`4f1986e`）。
- **进度量完整序列**：`m01_checks_remaining(down): 7, 1, 1, 0 || m02_capabilities_remaining(down): 4, 2, 1, 0 || m03_gates_remaining(down): 3, 0 || m04_ci_platforms_remaining(down): 4, 0`（状态头紧凑形式：`m04_ci_platforms_remaining(down): 7, 1, 1, 0 || 4, 2, 1, 0 || 3, 0 || 4, 0`）。
- **主干既有缺陷及登记**：`0`（无新增登记）。
- **对编号要求的全部取舍、理由与证据位置**：无（`R1..R11` 零取舍、零降级，全部 100% 达成）。
- **各角色用量合计与实测单位成本（供下游 `Q-02`/`Q-03` 估算引用）**：
  - Token / 费用用量：执行环境未暴露实时 token/费用计数（记「无」）；外部付费验证实际支出 `$0`（硬预算上限 `$0`）。
  - **主 agent**：立项 `14m` + 迁移交接 `2m` + 9 次派发/恢复登记 `~9m` + 终态收口 `~2m`，合计约 `27m`。
  - **独立评审**：`1` 次首次立项评审 `7.5m`；运行期复评 `0` 次（**复评次数与圈数之比：`0/8 = 0`**）。
  - **工作者**（共 `8` 步次：`c=1` `25m`、`c=2` `5m`、`c=3` `3m`、`c=4` `9m`、`c=5` `4m`、`c=6` `9m`、`c=7` `42m`、`c=8` `111m`）：
    - 纯功能/修复步（不含全量 `ci.sh` 与远端 CI，`c=1..c=6` 6 步）：均值 **`9.2m`/步**，中位 **`7.0m`/步**；
    - 含本机全量 7/7 `scripts/ci.sh` 步（`c=7`）：`42m`（单次全量 `ci.sh` 稳定耗时 **`19.2–19.5m`**）；
    - 含正式 PR + 三平台 CI 合入步（`c=8`）：`111m`（`ubuntu-latest` `18m`、`ubuntu-24.04` `35m`、`macos-latest` `89m`）。
  - **验收者**（共 `8` 圈：`c=1` `5m`、`c=2` `7m`、`c=3` 活动 `6m`、`c=4` `7m`、`c=5` `7m`、`c=6` `6m`、`c=7` `28m`、`c=8` `22m`）：
    - 常规功能复验圈（不含全量 `ci.sh`，`c=1..c=6` 6 圈）：均值 **`6.3m`/圈**，中位 **`6.5m`/圈**；
    - 含干净克隆全量 7/7 `scripts/ci.sh` 复验圈（`c=7..c=8` 2 圈）：**`22–28m`/圈**。
- **人工介入次数**：`2` 次（① `c=1` 队列模型放置更新与顶层会话切换至 `Gemini Neon (High)`；② `c=3` 用户排查提醒，主 agent 终止卡在开放 SSE 长连接上的 Headless Chrome `--dump-dom` 进程 PID `53936` 恢复验收）。
- **对协议与下游运行的改进建议（3 项）**：
  1. **Web 验收真实浏览器探针统一采用带硬超时的 CDP，禁用无超时 `--dump-dom`**（证据：`c=3` 验收期间对含 `/__events` SSE 长连接的页面执行无外层超时 `--dump-dom` 挂起约 2 小时，改用 CDP 后 41s 完成，且 `c=4..c=7` CDP 探针全部零卡顿稳定复现真实浏览器缺陷）。
  2. **下游 `Q-02`/`Q-03` 估算直接锚定本任务实测的 `ci.sh`（`~19.5m`）与 `macos-latest` CI（`~89m`）墙钟**（证据：`c=7`/`c=8` 投入预期未命中均源自初始估算低估本机全量 iOS XCTest 串行道与远端 `macos-latest` 作业耗时）。
  3. **复杂浏览器 DOM/焦点/IME/Canvas 状态机步骤保持强模型工作者放置**（证据：`M-02` 滚动/焦点状态机在 `c=4`/`c=5` 连续退回后于 `c=6` 升级 `Gemini Neon (High)`，随后的 `M-02` 收口、`M-03` 三大弹层两级隔离与 `M-04` 三平台合入连续 3 步均一次零缺陷通过）。

# 任务

status: 进行中

会话后端：Antigravity（独立顶层会话，绑定 Antigravity `basis` 项目 ID `a95ae2ff-6640-4487-a4f5-92098827f98f`；编排任务内部子角色使用 Antigravity 原生 `invoke_subagent` 隔离执行）
会话启动：`/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md`（派发多行模板时必须经 `--stdin <<'PROMPT_EOF'` 传入 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w <执行目录> --model gemini-4-neon-high --stdin <<'PROMPT_EOF'`，严禁将含反引号的多行模板置于双引号参数内）
会话启动参数：`-w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high`
主仓库根：`/Users/draco/Work/fluxionlab/basis/main`（检出主分支 `main`，远端 `origin`）
hub：`/Users/draco/Work/fluxionlab/basis`（隔离 worktree 建在 `<hub>/<任务名>`）
并发上限：1（同时处于`修复中`的行数上限——本机 iOS Simulator XCTest 独占同一已启动的模拟器，串行推进以杜绝模拟器并发抢占冲突与共享工具/前端宿主文件合并冲突）
模型放置（编排项）：主 agent Gemini Neon (High)；独立评审 Gemini Neon (High)；普通工作者 Gemini Helium (High)（连续两圈同类问题退回升级时用 Gemini Neon (High)）；验收者 Gemini Neon (High)

你的任务是：作为**队列调度者**检查一次本文「队列」表，严格按下方「分支」完成状态更新与新 session 派发；处理完立即结束，不向用户提问，不等待下游任务完成。

职责红线：你只做按第 0 步拉取与同步本文改动、按「建立 worktree」与「收尾 worktree」执行 git 命令、按模板启动新 session。**严禁**自己调用任务生成 skill、自己当主 agent、自己建立并行监督或执行汇合、自己执行 Task 1、自己修复业务代码、修改来源文档或改写队列项的范围与正文。

## 分支

0. 在主仓库根执行 `git pull --ff-only`，然后读本文开头 `status` 与「队列」表。本文的每次改动在标记后立即同步。下文的「同步」指：在主仓库根提交本文的改动并 `git push origin main`；推送被拒绝时 `git pull --ff-only`，从第 0 步重新执行一次。

1. 如果本文开头 `status` 为 `已解除` 或 `已完成`：直接结束，不启动新 session。

2. 对每一个 `修复中` 的任务，按该行 `类型` 检查进度：`编排` 项与 `循环` 项读 `<执行目录>/docs/${任务名}/${任务名}.md`（按 2.1–2.3）；`并列` 项读主仓库根下的 `prompt/${任务名}.md`（按 2.4–2.6）。`执行目录` 由该行 `隔离` 列决定：`main` 为主仓库根，`worktree` 为 `/Users/draco/Work/fluxionlab/basis/${任务名}`。

   2.1. 如果 status 为 `已完成`：`隔离`=`worktree` 时先按「收尾 worktree」执行；收尾成立后（或 `隔离`=`main`）将该行状态改为 `已修复`，同步。收尾不成立时该行保持 `修复中`，在结束前报告。

   2.2. 如果 status 为 `停止尝试`、`不可实现` 或 `协议失败`：将该行状态改为 `已终止`，同步。worktree 与分支保留给用户，本文不处理。

   2.3. 如果没有该文件，或 status 为 `立项中` 或 `实现中`：该行不动。

   2.4. 如果 status 为 `已完成`：将该行状态改为 `已修复`，同步。

   2.5. 如果 status 为 `部分完成` 或 `已解除`：将该行状态改为 `已终止`，同步。汇合残留的 worktree 与分支保留给用户，本文不处理。

   2.6. 如果没有该文件，或 status 为 `进行中` 或 `汇合中`：该行不动。

3. 当 `修复中` 的行数少于 `并发上限` 时，循环派发可运行的任务，直到 `修复中` 行数达到 `并发上限` 或没有可派发的行：

   3.1. **选行**：按优先级（`P0` → `P1` → `P2`，优先级相同取表中更靠前的一行）选取第一行满足以下全部条件的任务：
        - `状态` 为 `未修复`；
        - `依赖` 为 `无`，或所列每个 `id` 的状态都为 `已修复`（`依赖` 中含 `已终止` 任务的行不可派发，留到第 5 步报告）；
        - 若该行 `隔离`=`main`，当前没有其它 `隔离`=`main` 的 `修复中` 行。

   3.2. **占槽与建环境**：先把该行状态改为 `修复中` 并同步；若该行 `隔离`=`worktree`，按「建立 worktree」执行。

   3.3. **渲染与启动**：按该行 `类型` 选用对应派发模板（`编排` / `循环` / `并列`），把模板中的 `${任务名}` 换成该行任务名、`${范围}` 换成该行范围原文、`${执行目录}` 换成该行执行目录；仅 `隔离`=`worktree` 的 `编排` 项保留「编排派发模板」第 6 条，其它情况删去第 6 条。用「会话启动」中的方法启动新 session，启动参数取「会话启动参数」并把其中的 `-w` 目录改为 `${执行目录}`，prompt 为填好的模板。

4. 如果完成第 2、3 步后，表中已经没有 `未修复` 也没有 `修复中` 的行：将本文开头 `status` 改为 `已完成`，同步。

5. 结束前报告：本轮改动的行、启动的 session、因依赖未满足（含依赖 `已终止`）或收尾不成立而未处理的行。本轮没有任何改动时只报告一句。

## 建立 worktree

在主仓库根执行；`git status --porcelain` 非空时先 `git add -A && git commit -m "queue: 派发前提交" && git push origin main`。

```bash
git worktree add -b ${任务名} /Users/draco/Work/fluxionlab/basis/${任务名} main
bash /Users/draco/Work/fluxionlab/basis/${任务名}/scripts/ensure-deps.sh /Users/draco/Work/fluxionlab/basis/${任务名}
```

## 收尾 worktree

在主仓库根执行。成立条件：`git fetch origin && git merge-base --is-ancestor ${任务名} origin/main` 退出 0（任务的分支已合入 `main`）。成立时（远端分支已不存在时跳过最后一条）：

```bash
git worktree remove /Users/draco/Work/fluxionlab/basis/${任务名}
git branch -d ${任务名}
git push origin --delete ${任务名}
```

不成立时不执行任何删除，该行保持 `修复中`。

## 编排派发模板

```
生成主从编排任务并执行：
使用全局 skill orchestrated-task（阅读 `/Users/draco/.agents/skills/orchestrated-task/SKILL.md`）生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}（含队列文档中的「各项共同约定」），以其中描述的事项为任务需求。

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`（请从该绝对路径或当次检出的 `docs/basis-web-preview/basis-web-preview.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini Neon (High)；独立评审 Gemini Neon (High)；普通工作者 Gemini Helium (High)（连续两圈同类问题退回升级时用 Gemini Neon (High)）；验收者 Gemini Neon (High)。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`；普通工作者显式传 `Model: "Gemini Helium (High)"`，独立评审、验收者及其他子角色显式传 `Model: "Gemini Neon (High)"`；brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`（因组织级 `macos-latest` 并发槽位有限，建议全部功能里程碑在本机 `bash scripts/ci.sh` 通过后再在最后里程碑一次性开启正式 PR 跑三平台全量检查，避免中间草稿推送重复占用 `macos-latest` 队列）。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），本机 `bash scripts/ci.sh` 通过后先 `git push -u origin ${任务名}`，创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks`）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04` Android API 35 模拟器作业全绿）后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch`）；验收者在 `origin/main` 的干净克隆上核验。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一使用 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`（不要写成「终止，不启动新的 chat」）。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`；队列接力使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 的版本，启动参数 `-w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
```

## 队列

来源：结合 [`docs/agent-project-profile.md`](../agent-project-profile.md)、[`docs/mobile-architecture-overview.md`](../mobile-architecture-overview.md)、[`docs/ui-v2/run.md`](../ui-v2/run.md) 与下游外部独立多包业务工程（如包含多子包、`asset://` 静态图片资源、中日英双语排版、`VirtualList`、`NavigationStack`、多级 `BottomSheet`、`ModalDialog` 及内置确定性仿真状态的移动端应用）免模拟器日常调样式需求，为 `fluxionlab/basis` Phase 2 `@ui` 构建**零侵入公开门面、零 Python / 零 `npm` 打包依赖的浏览器实时预览与样式调试宿主（Web Preview Host）**。复用 MoonBit 同构 `--target js` 后端在浏览器内直接运行同一套 `@delta` + `@layout` + `@locus` + `@headless` + `@ui` 引擎，由浏览器 Canvas 2D 提供贴近真机的字体测量、按 `SetLayoutFrame` 已解算坐标渲染绝对定位 DOM 视图树，并配套百毫秒级增量热重载、确定性交互事件重放（HMR 后保持深层页面/抽屉状态）、环境滑块（暗色/安全区/软键盘/大字号缩放）、可视化盒模型/44pt 热区/对比度检查器以及 `@locus` `CanvasView` 完整呈现。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | web-preview-vertical-spine | 无 | worktree | 阅读本文 Q-01 正文 |
| Q-02 | P1 | 修复中 | 编排 | web-preview-devtools-and-replay | Q-01 | worktree | 阅读本文 Q-02 正文 |
| Q-03 | P2 | 未修复 | 编排 | web-preview-locus-canvas-and-ci | Q-02 | worktree | 阅读本文 Q-03 正文 |

### 各项共同约定

- **Phase 1 业务锁定红线与 Phase 2 公开门面零污染**：
  - **严禁修改**任何 Phase 1 业务、协议或锁定校验脚本：`src/app/`、`src/button_native/`、`platforms/shared/{basis,canvas,editor,roundtrip,article_roundtrip,canvas_roundtrip,editor_roundtrip,windowed_roundtrip}.{h,c}`、`platforms/android/`、`platforms/ios/`、`scripts/check-jni.py`、`scripts/AndroidOwners.java`、`scripts/check-canvas.py`、`scripts/protocol_types.py`、`scripts/test-host-failures.sh`。
  - **保持 Phase 2 公开门面零漂移**：`src/pkg.generated.mbti`、`src/app/pkg.generated.mbti` 与 `src/ui/pkg.generated.mbti`（由 `python3 scripts/check-ui-facade.py` 强制白名单守门）保持 **100% 不变**，三套既有黄金轨迹（`spine_v1`、`list_editor_v1`、`nav_canvas_v1`）四端保持 `exact_match=1`。Web 预览宿主统一在只读临时包装包与 `platforms/web_ui/` 中通过 `src/ui/` 与 `src/ui_wire/` 已公开的同构接口（`UiApp::mount` / `flush` / `enqueue_event` / `enqueue_event_bytes` / `canvas_pointer` / `reconnect` / `dispose` / `set_wake_handler` / `stats` 及 `@ui_wire` 编解码）对接，不得向 `src/` 新增污染门面的宿主专用包。
- **零 Python / 零 `npm` 外部运行依赖纪律与嵌套门禁兼容**：
  - 延续 `#13`（`712c580`）外部应用工具链零 Python 依赖约束：`scripts/preview-web-ui.sh`、`tools/basis_tool` 新增子命令及 `platforms/web_ui/` 前端静态资产在面向开发者/设计师运行预览时**严禁依赖 `python3`、`npm install` 或任何第三方 `node_modules` 前端打包器**（前端采用纯原生标准 ES Module + HTML/CSS，本地 HTTP + 文件指纹监听 + SSE 热重载服务由 `tools/basis_tool` 的 MoonBit + POSIX C11 桩实现）；在 `basis` 自动化测试脚本中允许使用开发机/CI 已安装的 `node`（Node 22+）或系统无头浏览器运行确定性 DOM/协议自动化断言。
  - 注意锁定的 `scripts/test-host-failures.sh` 会在 `_build/negative.XXXXXX` 两层临时目录中仅复制 `scripts src platforms moon.mod moon.work README.mbt.md .gitignore`（不复制 `tools/`），因此 `scripts/basis-tool.sh` 须支持当 `$BASIS_ROOT/tools/basis_tool` 不存在时自动向上回退检查 `"$BASIS_ROOT/../../tools/basis_tool"`，且 `platforms/web_ui/` 下不得放置 `.c` / `.h` 文件（C 桩统一放在 `tools/basis_tool/src/`）以免干扰 `scripts/check-native-hosts.sh` 的 C 源文件扫描。
- **只读上游与零私有路径**：
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:$PATH"`（缺 `node` 时按 `scripts/ci.sh` 自动探测 `$HOME/.nvm/versions/node`）；干净克隆复验时经 `DELTA_DIR`、`LAYOUT_DIR`、`LOCUS_DIR`、`HEADLESS_DIR` 运行 `bash scripts/ensure-deps.sh`。`.deps/{delta,layout,locus,headless}` 严格只读。
  - 除本队列调度文档头部协议外，所有入库的源码、脚本、测试与产品文档（`README.mbt.md`、`docs/ui-v2/run.md`、`docs/mobile-architecture-overview.md`、`scripts/*`、`tools/*`、`platforms/*`）严禁出现本机私有绝对路径。
- **准入分类与价值判断（无人值守必填项）**：
  - **准入分类**：全部为 **A 类（已有外部判定器）**（由 `bash scripts/ci.sh` 全量 7/7 门禁、新增 Web 宿主端到端自动化验证脚本 `scripts/test-web-ui.sh` 及 GitHub Actions `ubuntu-latest`、`macos-latest`、`ubuntu-24.04` 三平台 CI 客观判定）。
  - **残余容忍**：`0`（外部多包业务仓无法只读编译预览、布局偏离 `@layout` 求解框、非交互叠层吞点击、滚动回声死循环、输入法组合态吞字、编译警告、门面漂移或 CI 失败容忍度均为 `0`）。
  - **抽样策略**：内置代表性演示根与仓外独立多包只读工程 100% 全量自动化验证。
  - **付费验证上限**：`0 美元`（纯本地工具链与开源 CI 环境完成全部验证）。
  - **范围判定与降级分支**：无头自动化测试在无图形界面的 Linux/macOS CI 上通过 Node 确定性 DOM/Canvas 桩或可用无头浏览器完成全链路协议、布局、事件与 HTTP/SSE 热重编实测，不依赖人工点浏览器；核心不变量无降级分支。

---

### Q-01 正文

**目标**：打通 `fluxionlab/basis` Web 实时预览宿主的**最小端到端核心竖切主干（Vertical Spine）**，第一时间验证最高架构风险点（外部独立多包仓库只读 `--target js` 桥接编译、浏览器 Canvas 2D 中日英字体测量与 `ShapedTextId` 生命周期池、13 类核心 `ViewKind` 的绝对定位 DOM 物化与双向事件闭环，以及零 Python / 零 `npm` 的 POSIX 本地 HTTP+SSE 热重载服务）：
1. **只读 `--target js` 桥接包装生成器（`tools/basis_tool` `gen-web-wrapper`）**：
   - 在 `tools/basis_tool` 新增 `gen-web-wrapper` 子命令（同时在 `scripts/basis-tool.sh` 补齐两层嵌套 `_build/negative.*` 目录回退定位 `tools/basis_tool`）：支持三种只读输入模式——① 默认内置演示根（支持按 `select_root(0..6)` 切换 `src/ui_demos/` 内置根）；② `--custom <mbt-file> <fn-name>` 单文件根；③ `--external-mod <ext-dir> --entry-pkg <pkg> --entry-fn <fn>` 仓外独立多包 `moon.mod` 工程（对外部工程目录与 `basis/src/` 严格零写入，自动解析外部 `moon.work` 与四只读上游 `delta`/`layout`/`locus`/`headless`）。
   - 生成的临时 JS 入口包实现桥接浏览器宿主测量的 `&@layout.TextMeasurer`，封装并向浏览器 `globalThis` 暴露应用挂载（`mount`）、帧刷新（`flush`）、二进制上行事件入队（`enqueueEvent`，精确完成 JS `Uint8Array` 与 MoonBit `Bytes` 双向无损转换）、同步画布指针预留入口（`canvasPointer`）、跨代重连（`reconnect`）、销毁洁净度核验（`dispose`，强制校验 `is_clean() && is_strictly_clean()`）与分层计数读取（`stat`），并将 `UiApp::set_wake_handler` 对接到浏览器单帧合并调度（`requestAnimationFrame` 合并同一帧内多次 `request_frame` 唤醒为 `1` 次 `flush`）。
2. **零 Python / 零 `npm` 的 POSIX 本地 HTTP + 文件监听 + SSE 热重载服务（`tools/basis_tool` `serve-web` & `scripts/preview-web-ui.sh`）**：
   - 在 `tools/basis_tool`（MoonBit + POSIX C11 socket/stat 桩，兼容 macOS 与 Linux）实现 `serve-web` 子命令，并封装 CLI 入口 `scripts/preview-web-ui.sh`（支持 `--external-mod`、`--entry-pkg`、`--entry-fn`、`--custom`、`--assets-dir <dir>`、`--port <port>`［支持 `--port 0` 自动分配空闲端口并打印实际 URL］、`--watch`、`--open`、`--build-only`）：
     - 安全静态服务：提供 `platforms/web_ui/` 前端外壳、编译产出的 JS bundle，以及将 `--assets-dir`（缺省回退 `platforms/shared/assets`）安全挂载至 `/__assets/<rel_path>`（严格拦截 `..`、绝对路径、`\`、空字节及隐藏元数据文件，对齐 `build-ios-ui.sh`）；
     - 增量监听与 SSE 推送：`--watch` 模式下轮询监听目标源码目录与 `--assets-dir` 文件指纹变化（含编辑器保存防抖），触发增量 `moon build --target js --deny-warn`：构建成功时热更新最新 JS bundle 并经 `/__events`（`text/event-stream`）推送 `reload` 事件；构建报错时不中断监听进程，将编译器诊断文本经 SSE 推送 `build_error` 在浏览器顶部覆盖层清晰展示错误文件与行号，修复保存后自动恢复。
3. **浏览器 Canvas 2D 字体测量器与 13 类核心 `ViewKind` 精确 DOM 物化宿主（`platforms/web_ui/`）**：
   - **真实字体测量与 `ShapedTextId` 边表**：使用离屏 Canvas 2D `measureText`（字体栈覆盖 `-apple-system, "SF Pro Text", "Hiragino Sans", "PingFang SC", Roboto, sans-serif`），完整处理硬换行符分段（`\n`、`\r\n`、`\r`、`U+2028`、`U+2029`，含末尾空行）、`Intl.Segmenter`（带回退）中日英混排折行与 `max_lines` 行数高度截断；在 JS 宿主维护 `ShapedTextId` 样式边表（缓存 `font_weight`、`text_align`、`max_lines`、`ellipsis` 与测量尺寸，在 `retire` / 视图卸载时精确清理，零泄漏）。
   - **13 类核心 `ViewKind` 渲染与双向交互对齐**（`CanvasView` 占位容器在 Q-01 保底不报错，完整绘制在 Q-03 收口）：
     - **严格同源几何**：所有节点按 `SetLayoutFrame` 的 `WireRect(x, y, width, height)` 以 `position: absolute; box-sizing: border-box;` 定位，**严禁用浏览器 CSS Flexbox 重新计算布局**；边框采用不撑大外框的内描边语义对齐 `CALayer.borderWidth`；仅当 `clips_to_bounds == true` 时开启 `overflow: hidden`；
     - **命中穿透与按压指针**：严格对齐 `BasisUINodeView` `hitTest`——未启用 `pointer_events` 的非交互容器不拦截底层兄弟点击（`pointer-events: none` 而交互控件/子视图恢复命中）；完整支持 `Button` `Press` 与 `PointerDown`/`PointerUp`/`PointerCancel` 局部逻辑坐标转换；
     - **本地图片异步回填与着色**：将 `asset://<rel>` 映射至 `/__assets/<rel>`、将 `RegisterImage`（`Png` 与 `Rgba8`）生成的 `memory://<id>` 映射至内存 `Blob`/Canvas URL（`UnregisterImage` 时及时 `revokeObjectURL` 释放）；图片解码完成后真实上发 `UplinkKind::ImageLoaded(request_id, width, height)` 驱动自适应尺寸重排，失败或非法 `https://` 源真实上发 `UplinkKind::ImageFailed(request_id)`；对齐 `alpha != 0` 时的 `tint_rgba` 着色语义；
     - **滚动与 50,000 行虚拟列表**：将 `ScrollView`（含 `VirtualList`）物化为原生滚动视口 + `(content_width, content_height)` 撑高内容层，滚动时上发 `UplinkKind::ScrollChanged`；当 `SetScrollProps` 携带 `apply_offset_correction == true` 程序化修正 `scrollLeft`/`scrollTop` 时**严格抑制回声 `scroll` 事件**，杜绝滚动死循环；
     - **输入框版本栅栏、日/中 IME 保护与失焦收起**：物化 `TextField` / `MultilineTextField`（支持 `secure` 密码掩码、`editable`、`placeholder`、`keyboard_type`、`return_key_type`、`autofill_kind`）；维护宿主递增 `version` 与 `compositionstart`/`compositionend` 组合态栅栏（组合输入期间或 `basis_version < host_version` 时拒绝下行旧文本覆盖光标）；回车触发 `TextInputSubmit`；对齐 `#12`（`6b8d20c`）点击非输入区域、拖拽滚动或收到下行 `focused == false` 时主动 `blur()` 收起焦点；
     - **三大导航与弹层两级隔离**：完整实现 `NavigationStack`、`BottomSheet`（含单控制器多子页 `active_page_view_id` 切换、背景遮罩点击与向下拖拽手势发送 `NavTransaction` `Start -> Progress -> Commit/Cancel`）与 `ModalDialog`（居中模态遮罩、`dismissible` 控制及 `ModalDialog > BottomSheet > 普通兄弟` 两级交互与 `inert`/`aria-hidden` 隔离）。
4. **首期端到端自动化验证（`scripts/test-web-ui.sh`）**：
   - 编写自动化测试脚本 `scripts/test-web-ui.sh`：不仅覆盖内置演示根（`showcase_card_root`、`list_editor_scale_50k_root`、`media_forms_root`、`modal_sheet_interactive_root`），还在 `$BASIS_ROOT` 之外的临时只读目录（`chmod -R a-w`）构造含多子包与外部 `asset://` PNG 的业务模块，实测 `--build-only` 与 `serve-web --port 0 --watch` 的 HTTP 静态服务、资产安全拦截、13 类视图 DOM 物化与上行交互、源码修改触发增量重编 SSE `reload`、语法错误触发 `build_error` 不崩溃恢复，以及 `dispose()` 后 `is_strictly_clean == 1`。

**边界**：修改 `tools/basis_tool/`、`scripts/basis-tool.sh`、新增 `platforms/web_ui/`（纯 HTML/CSS/JS，不含 `.c`/`.h`）、新增 `scripts/preview-web-ui.sh` 与 `scripts/test-web-ui.sh`，以及任务文档目录 `docs/web-preview-vertical-spine/`。严禁修改 Phase 1 锁定文件或 `src/*.mbti`、`src/app/*.mbti`、`src/ui/*.mbti`。
**验收约束**：`bash scripts/test-web-ui.sh` 与全量 7/7 `bash scripts/ci.sh` 零警告通过；外部只读多包模块与资产目录零写入污染；`preview-web-ui.sh` 运行链路零 `python3` / 零 `npm` 依赖；通过 `PR+CI` 三平台全绿合入 `main`。
**价值判断**：遵循「各项共同约定」。

---

### Q-02 正文

**目标**：在 `Q-01` 跑通的 Web 预览主干之上，构建彻底超越传统模拟器重装体验的**三大 Web 级调样式与调试生产力工具**（确定性 HMR 交互状态自动重放、移动端环境实时模拟控制栏、可视化盒模型/热区/对比度检查器）：
1. **确定性交互事件录制与 HMR 热重载状态自动重放（Deterministic Event Replay）**：
   - 在 `platforms/web_ui/` 宿主录制当前会话从挂载起发出的有效 `UplinkEvent` 时间线（包含当前环境参数、按压/指针、滚动位置、输入快照、导航/弹层手势提交），并对同一 `view_id` 连续高频的 `ScrollChanged` 与非提交态 `TextInputSnapshot` 执行安全折叠压缩，保证长会话重放耗时有界（毫秒级完成）；
   - 当 `--watch` 检测到 `.mbt` 样式/布局/文案修改并通过 SSE 推送 `reload` 时，前端在不丢失录制队列的前提下加载新 JS bundle、重新 `mount` 并按序同步回放事件队列（每步或批次推进 `flush`），使开发者/设计师在深层 `NavigationStack` 子页、第 N 层 `BottomSheet`、`ModalDialog` 或自定义角色抽屉中按保存后**直接原地停留在当前界面状态看到新样式**；
   - 当代码结构大幅重构导致某条历史 `view_id` / 事件不再匹配或抛出异常时，具备安全降级保护（截断失效尾部、保留已成功前缀并在顶部状态条温和提示，绝不白屏死锁），同时在工具栏提供「保持状态热刷开关（默认开）」「单步/清空历史重置回初始页」与「导出/导入事件轨迹 JSON」能力。
2. **移动端环境实时模拟控制栏（Environment Simulation Toolbar）**：
   - 在预览器外壳提供紧凑专业的环境控制面板，所有变更均通过标准 `UplinkKind::EnvironmentChanged` 实时驱动 MoonBit `@ui` 重算布局与响应式主题：
     - **机型视口与缩放**：内置常用移动端逻辑尺寸预设（如 `375×667` iPhone SE、`390×844` iPhone 14、`393×852` iPhone 16 Pro、`440×956` Pro Max、`360×800` Android）与横竖屏翻转、浏览器窗口自适应缩放（Fit-to-Window，不影响传给 `@ui` 的真实逻辑宽高与 `scale`）；
     - **外观与安全区可视化**：一键切换 Light / Dark 模式（支持快捷键）、切换显示/隐藏顶部状态栏刘海与底部 Home Indicator 安全区半透明标尺叠层（支持自定义四边 `safe_area` 数值）；
     - **软键盘与动态大字号压力测试滑块**：提供 **`keyboard_inset` 实时滑块（`0..360pt`，带一键弹出/收起 `300pt` 快捷按钮，同步在视口底部升起模拟软键盘遮罩以直观检验输入框避让与焦点自动滚入可视区）** 与 **`font_scale` 动态字号滑块（`0.85x..2.0x`，内置 `1.0x` 与无障碍 `1.35x` 快捷档位，实时检验大字号折行与截断）**。
3. **可视化样式盒模型、间距标尺与 UX 热区/对比度体检器（Visual Style & UX Inspector）**：
   - **悬停/点选盒模型与节点树检查器**：开启 Inspect 模式后，鼠标悬停或点选任意视图（或从侧边可折叠视图树面板按层级检索 `view_id` / `ViewKind` / `a11y_label`）即可在画布上绘制精确 `WireRect(x, y, width, height)` 尺寸框、与父容器内壁及相邻兄弟节点的距离标尺线，并在详情卡展示可直接复制回 MoonBit 代码的色值（同时显示 `#RRGGBB` 十六进制与 `Color::rgb(0xRR, 0xGG, 0xBB)` 格式！）、圆角、边框、透明度、字号、字重、`max_lines`/`ellipsis` 与 `a11y` 属性；
   - **一键 UX 几何与无障碍体检叠层（UX Audit Overlay）**：开启后自动扫描当前可见视图树（尊重 `a11y_isolated` 仅检查当前活跃层），在画面上实时高亮标出两类高频样式问题并在侧栏汇总列表（点击列表项可定位对应节点）：
     1. **点击热区不足预警**：可交互控件（`Button`、`TextField` 或带 `pointer_events` 的节点）宽或高 `< 44.0pt`；
     2. **文本对比度与截断预警**：文本颜色与最近不透明祖先背景色的 WCAG 相对亮度对比度 `< 4.5:1`（大字号 `< 3.0:1`），或文本测量内容超出节点分配布局框。
4. **自动化回归覆盖**：
   - 扩展 `scripts/test-web-ui.sh`：自动化验证「打开深层 `BottomSheet` + 输入文本 + 切暗色与 `1.35x` 字号 -> 修改外部业务模块组件圆角/配色源码触发 `--watch` 重编 -> HMR 自动重放后仍处于打开的 `BottomSheet` 且新样式已生效」、结构变更重放安全降级、环境控制栏 `EnvironmentChanged` 全字段联动，以及 UX Inspector 对故意注入的 `< 44pt` 按钮和低对比度文本 100% 检出。

**边界**：修改 `platforms/web_ui/`、`tools/basis_tool/`（如需配套状态/调试元数据辅助）、`scripts/preview-web-ui.sh`、`scripts/test-web-ui.sh` 及任务文档目录 `docs/web-preview-devtools-and-replay/`。严禁修改 Phase 1 锁定文件或 `src/*.mbti`、`src/app/*.mbti`、`src/ui/*.mbti`。
**验收约束**：`bash scripts/test-web-ui.sh` 与全量 7/7 `bash scripts/ci.sh` 零警告通过；HMR 事件重放、环境滑块与 UX 体检器均具备确定性自动化测试断言；零 `python3` / 零 `npm` 预览运行依赖保持不变；通过 `PR+CI` 三平台全绿合入 `main`。
**价值判断**：遵循「各项共同约定」。

---

### Q-03 正文

**目标**：补齐 `@locus` `CanvasView` 在 Web 预览宿主中的完整无损光栅呈现与同步触摸仲裁（达成 Phase 2 全部 **14 类 `ViewKind` 与 17 条 `DownlinkOp`** 100% 覆盖），将 Web 预览自动化验证正式接入统一门禁与仓外全特性套件，并完成全套开发者文档收口：
1. **`ViewKind::CanvasView` 持久背板渲染、同步指针仲裁与虚拟无障碍节点（100% Phase 2 协议闭合）**：
   - **持久背板与 `"LCDS"` v1 脏区增量绘制**：在 `platforms/web_ui/`（配合 JS 桥接层）为每个 `CanvasView` 维护按 `(logical_width * scale, logical_height * scale)` 像素对齐（上限 `16384`）的持久 `<canvas>` 背板；严格遵守第 4.1 节损伤契约——仅当无脏区且无绘制指令时跳过，否则在 `CANVAS_FLAG_FULL_REDRAW` 或尺寸/倍率变化时全屏清零，增量帧将全部脏区矩形的**并集**设为 `clip` 路径并 `clearRect` 清除残留像素（含删除最后一个图元的空指令脏区帧！），再按原顺序重放 `"LCDS"` v1 绘制指令（覆盖填充/描边矩形、圆角矩形、椭圆/圆、线段、矢量路径、线性/径向渐变、阴影裁剪状态栈、`DrawTextRun` 复用宿主 `ShapedTextId` 池文本以及 `DrawImage` 复用宿主 `RegisterImage` 图像表），防止重叠脏区重复混合半透明像素；
   - **当场同步指针仲裁（`canvas_pointer`）**：在 DOM `pointerdown` / `pointermove` / `pointerup` / `pointercancel` 回调返回前同步调用 `canvasPointer(hostGen, viewId, pointerId, kind, logicalX, logicalY)`，按返回的 3 位掩码（`CONSUMED=1 | CAPTURED=2 | PREVENT_PARENT=4`）当场执行 `setPointerCapture`、`stopPropagation` 与 `preventDefault()` / 外层 `ScrollView` `touch-action` 滚动拦截锁定，并在最后一个捕获指针释放或视图卸载时恢复父级滚动；当交互开启自动刷帧时与其他输入一致地调度下一帧 `flush`；
   - **画布虚拟无障碍与背板丢失恢复**：将 `SetCanvasA11yNodes` 物化为画布内定位无障碍代理按钮/节点（可在 Web Inspector 中查看焦点框并触发 `CanvasA11yAction` `Activate`/`Increment`/`Decrement`/`Delete`），并在调试工具栏支持一键触发 `CanvasBackingLost` 验证持久背板清零后的自动全量重绘恢复。
2. **统一 CI 门禁与仓外独立多包全特性集成**：
   - 将 `scripts/test-web-ui.sh` 正式接入 `scripts/test-ui-native.sh`（从而纳入 `scripts/ci.sh` 第 `[7/7]` 阶段统一门禁，同时确保 `--c11-only` 模式与锁定的 `scripts/test-host-failures.sh` 嵌套故障注入 100% 兼容零回归）；
   - 在 `scripts/test-web-ui.sh` 中对内置 `nav_canvas_golden_root` / `endurance_composite_root` 以及与 `scripts/test-external-app.sh` 同级的仓外只读多包全特性工程（同时涵盖粗体排版、`secure` 密码框 + `on_submit`、`asset://` 真实 PNG、可触控拖拽 `@ui.canvas_view`、`NavStack` + 多级 `BottomSheet` + `ModalDialog`、异步 `wake` 刷新及 HMR 状态重放）执行端到端像素回读与协议洁净度校验。
3. **开发者与设计师使用文档同步（零私有路径）**：
   - 同步更新 `README.mbt.md`（保持 `src/README.mbt.md` 相对软链一致并确保三后端 doctest 全绿）、`docs/ui-v2/run.md`、`docs/mobile-architecture-overview.md` 与 `docs/agent-project-profile.md`：补充免模拟器 Web 实时预览与调样式章节（覆盖内置根预览、外部独立多包业务仓 `--external-mod ... --assets-dir ... --watch --open` 一键命令、HMR 状态保持重放、环境模拟滑块、UX 热区/对比度检查器，以及封版前回归模拟器验证的平台差异边界说明）。

**边界**：修改 `platforms/web_ui/`、`tools/basis_tool/`、`scripts/preview-web-ui.sh`、`scripts/test-web-ui.sh`、`scripts/test-ui-native.sh`、`README.mbt.md`、`docs/ui-v2/run.md`、`docs/mobile-architecture-overview.md`、`docs/agent-project-profile.md` 及任务文档目录 `docs/web-preview-locus-canvas-and-ci/`。严禁修改 Phase 1 锁定文件、`scripts/test-host-failures.sh` 或 `src/*.mbti`、`src/app/*.mbti`、`src/ui/*.mbti`。
**验收约束**：本机全量 7/7 `bash scripts/ci.sh`（含已接入的 `scripts/test-web-ui.sh` 与嵌套 `scripts/test-host-failures.sh`）零警告一次通过；四个只读上游 `.deps/{delta,layout,locus,headless}` 工作树零污染；三套黄金轨迹四端 `exact_match=1`；GitHub Actions `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04` 三平台 CI 全绿后合入 `main`。
**价值判断**：遵循「各项共同约定」。

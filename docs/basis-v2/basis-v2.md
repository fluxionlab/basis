# 任务

status: 已完成

会话后端：Antigravity（独立顶层会话，绑定 Antigravity `basis` 项目 ID `a95ae2ff-6640-4487-a4f5-92098827f98f`；编排任务内部子角色使用 Antigravity 原生 `invoke_subagent` 隔离执行）
会话启动：`/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md`（派发多行模板时必须经 `--stdin <<'PROMPT_EOF'` 传入 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w <执行目录> --model gemini-4-neon-high --stdin <<'PROMPT_EOF'`，严禁将含反引号的多行模板置于双引号参数内）
会话启动参数：`-w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high`
主仓库根：`/Users/draco/Work/fluxionlab/basis/main`（检出主分支 `main`，远端 `origin`）
hub：`/Users/draco/Work/fluxionlab/basis`（隔离 worktree 建在 `<hub>/<任务名>`）
并发上限：1（同时处于`修复中`的行数上限——本机 `scripts/test-ios.sh` 独占同一已启动的 iPhone 模拟器运行 `BasisUITests`，限制本仓并发为 1 以杜绝模拟器抢占冲突，同时与 `delta`、`headless`、`prism` 跨仓全速并行）
模型放置（编排项）：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High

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

   3.3. **渲染与启动**：按该行 `类型` 选用对应派发模板（`编排` / `循环` / `并列`），把模板中的 `${任务名}` 换成该行任务名、`${范围}` 换成该行范围原文、`${执行目录}` 换成该行执行目录；仅 `隔离`=`worktree` 的 `编排` 项保留「编排派发模板」第 6 条，其它情况删去第 6 条。用「会话启动」中的方法启动新 session（必须执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w "${执行目录}" --model gemini-4-neon-high --stdin <<'PROMPT_EOF'` 原样传入填好的多行模板，严禁用当前会话的 `invoke_subagent` 代替独立顶层会话）。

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
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`（请从该绝对路径或当次检出的 `docs/basis-v2/basis-v2.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`（涉及 Android JNI/Java 或 iOS 原生代码时，可在首个里程碑推送后开启草稿 PR `gh pr create --draft --base main --head ${任务名} --fill` 尽早验证远端 `ubuntu-24.04` Android API 35 模拟器 CI）。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），本机 `bash scripts/ci.sh` 通过后先 `git push -u origin ${任务名}`，创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until gh pr checks ${任务名} >/dev/null 2>&1; do sleep 3; done`）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04` Android API 35 模拟器作业全绿）后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch`）；验收者在 `origin/main` 的干净克隆上核验。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一使用 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
```

## 队列

来源：依据更新后的权威画像 [`docs/agent-project-profile.md`](../agent-project-profile.md)、[`docs/mobile-architecture-overview.md`](../mobile-architecture-overview.md) 与桌面端成熟实现参考（只读对照 `/Users/draco/Work/fluxionlab/prism/main/src/app/blueprint.mbt` 与 `/Users/draco/Work/fluxionlab/prism/main/platforms/shared/prism_text_pool.{h,c}`），将 `fluxionlab/basis` 从首期固定槽位样板 `Column` 全面升级为可直接支撑真实移动端商业产品开发的**任意深度递归可组合 `ViewCtx` 组件树框架**（配备零 `ignore(...)` 噪音的 `.mount()` 级联构建器、通用原生视图树突变二进制协议、四方引用计数共享 `ShapedTextId` 资源池，以及 Perceus RC 闭包自清零防泄漏机制）。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | composable-viewctx-spine | 无 | worktree | 阅读本文 Q-01 正文 |
| Q-02 | P0 | 已修复 | 编排 | composable-list-and-editor | Q-01 | worktree | 阅读本文 Q-02 正文 |
| Q-03 | P1 | 已修复 | 编排 | composable-nav-and-canvas | Q-02 | worktree | 阅读本文 Q-03 正文 |
| Q-04 | P2 | 已修复 | 编排 | basis-v2-facade-and-endurance | Q-03 | main | 阅读本文 Q-04 正文 |
| Q-05 | P1 | 已修复 | 编排 | basis-v2-hardening | Q-04 | worktree | 阅读本文 Q-05 正文 |

### 各项共同约定

- **既有回归 100% 保全与与白名单门禁无冲突隔离策略**：
  - 本仓库 `scripts/ci.sh` 已挂载 20 余项严格闭环（fail-closed）的 Phase 1 校验脚本（包括对 `platforms/android/bridge.c` 与 `Native.java` 做精确符号集合比对的 `scripts/check-jni.py`、对 `platforms/android/app/src/main/java` 全量字节码字段做白名单检查的 `scripts/AndroidOwners.java`、对 `BasisTests`/`BasisUITests` 编译符号做精确集合相等断言的 `scripts/test-ios.sh` 与 `scripts/check-canvas.py`、负向变异回归 `scripts/test-host-failures.sh`，以及校验 `platforms/shared/basis.h` 的 `protocol_types.py`）。
  - 为确保既有门禁零冲突全绿：Phase 2 共享 C11 代码独立放在 `platforms/shared/basis_ui_*.{h,c}` 与 `basis_text_pool.{h,c}`（不改动 `basis.h`/`canvas.h`/`editor.h`）；Phase 2 iOS 宿主与测试独立放在专用目录/编译宏 `#if BASIS_UI_V2` 或独立测试脚本入口（不向既有 Phase 1 `BasisTests`/`BasisUITests` 无条件注入新 `test*` 符号）；Phase 2 Android JNI 与 Java 视图注册表放在独立工程目录（如 `platforms/android_ui/`，位于 `platforms/android/app/src/main/java` 与 `platforms/android/bridge.c` 之外），统一从 `scripts/test-native-hosts.sh` 末尾追加调用 Phase 2 的 C11、iOS Simulator XCTest 与 Android API 35 测试。严禁破坏任何既有 `src/app/*` 或 `scripts/check-*.py` / `test-host-failures.sh` 门禁。
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:/Users/draco/.nvm/versions/node/v26.13.0/bin:$PATH"`；干净克隆复验时设置 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh`。
  - `.deps/{delta,layout,locus}` 及同级参考仓库 `/Users/draco/Work/fluxionlab/prism/main` 严格只读，严禁修改本仓外任何文件。
- **准入分类与价值判断（无人值守必填项）**：
  - **准入分类**：全部为 **A 类**（完全由三后端同构测试、C11 往返、本机与 `macos-latest` iOS Simulator XCTest，以及 GitHub Actions `ubuntu-24.04` Android API 35 模拟器真库加载与 View 操作测试客观判定，**不要求未插线的外部实体手机或真实短信/Apple Developer 付费证书**）。
  - **残余容忍**：`0`（固定槽位硬编码限制、`ignore(...)` 构建器编译警告噪音、Perceus RC 回调闭包泄漏、四方塑形句柄提前释放或泄漏、编译警告与三平台 CI 失败容忍度均为 `0`）。
  - **抽样策略**：同构三后端 100% 全量执行；多步手势/编辑/拒帧交互固定确定性回放轨迹跨内存宿主、iOS 与 Android 三方对账。
  - **付费验证上限**：`0 美元`。
  - **范围判定与降级分支**：本机缺 Android SDK/NDK 时在本地执行 Clang JNI/C11 严格语法与符号检查，并通过 `PR+CI` 在 GitHub Actions `ubuntu-24.04` Android API 35 模拟器作业完成真实 `.so` 构建与 View 自动化测试核验；核心架构不变量无降级分支。

### Q-01 正文

**目标**：打通 `fluxionlab/basis` 通用递归可组合组件树核心竖切主干（`src/ui_wire/` + `src/ui/` + `src/ui_native/` + 双端通用 `ViewRegistry` + 四方 C11 `ShapedTextId` 资源池），让业务开发者无需 `ignore(...)` 即可自由嵌套任意层级的 `column` / `row` / `stack` / `box` / `text` / `button` / `image` / `mount_dynamic`（例如在圆角阴影卡片内横排头像、纵向双行响应式文字与交互按钮），同时在同构 `VirtualMobileHost`、C11、iOS UIKit（Simulator XCTest）和 Android Views（API 35 CI）上完成增量挂载、局部样式/文本/动态分支更新、拒帧重同步与零泄漏卸载。

**边界**：
- 新建 `src/ui_wire/`（8 字节对齐小端通用视图树突变帧协议：`CreateView`、`InsertChild`、`RemoveChild`、`ReorderChildren`、`SetLayoutFrame`、`SetBoxStyle`[背景/圆角/边框/不透明度/无障碍标签与角色]、`SetShapedText`、`SetImage`、`DestroyView`，以及上行按压/手势/异步图片尺寸回填/环境安全区与深色模式事件）。
- 新建 `src/ui/`：实现 `ViewCtx` 上下文穿线 Run-Once 构建器，所有 Builder 提供**返回 `Unit` 的 `.mount()` 终结方法**（容器 `.children(c => { ... })` 直接返回 `Unit`，需要命令式句柄时调 `.handle()`，彻底消灭 `ignore(...)`！）；每个组件与 `mount_dynamic` 条件分支经 `rt.try_create_child_scope(owner~)` 获取独立子作用域，且**所有用户事件回调槽位在 `OwnerScope::on_cleanup` 中自动置 `None` 切断 Perceus RC 闭包环**；配套同构确定性 `VirtualMobileHost`。
- 新建 `src/ui_native/`（单一 `foreign_library` 可替换业务根入口）与 `platforms/shared/basis_text_pool.{h,c}`（借鉴 `prism` 的四方 `1..2147483647` `ShapedTextId` 引用账本：`layout_held`、`view_or_scene_held`、`candidate_held`、`draw_in_flight`），并在 `platforms/ios/`（通用 `UIView` 注册表 + CoreText 采纳段落直接绘制）与 `platforms/android/`（JNI + 自定义精确布局 `ViewGroup` 注册表 + `StaticLayout` 采纳复用）接入 `scripts/test-native-hosts.sh`。

**验收约束**：
1. 任意三层以上嵌套卡片组件树（含响应式颜色切换、按钮点击递增文本、`mount_dynamic` 显隐子树切换、异步图片尺寸回填）在 `VirtualMobileHost`、C11、iOS Simulator XCTest 与 Android API 35 模拟器上回读真实原生 `UIView` / Android `View` 层级、frame 坐标与显示文本 100% 一致；纯背景色变化 `0` 次布局求解与 `0` 次文本重测量，空闲帧 `0` 下行突变指令。
2. 完整验证宿主拒收候选帧回退重同步、宿主重连按当前响应式状态全量重物化、共享 `ShapedTextId` 分帧删除与同帧 `A -> B -> A` 零提前释放，以及无下一帧直接销毁后 `is_clean()` 与原生字形池/视图表 `0` 残留。
3. 通过 `PR+CI`（`ubuntu-latest`、`macos-latest` iOS Simulator、`ubuntu-24.04` Android API 35 全绿）合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-02 正文

**目标**：在 `Q-01` 通用 `ViewCtx` 组件树中集成任意位置可嵌套的原生滚动容器（`scroll_view`）、五万行级可变行高键控虚拟列表（`virtual_list`）以及防回声/防断词的可组合原生输入框（`text_field` / `multiline_text_field`）。

**边界**：
- 扩展 `src/ui_wire/`、`src/ui/`、`src/ui_native/` 及 `platforms/{shared,ios,android}/`。
- `virtual_list` 支持任意自定义行子树模板 `render_row : (ViewCtx, RowItemCtx[T, K]) -> Unit`（行内可自由组合头像、多行文本、按钮与 `text_field`！），内部采用 `O(log N)` Fenwick 动态高度前缀索引 + 二叉区间最大宽度树 + 同批先删后插保活 `OwnerScope` 对账 + `departing` 待确认卸载握手 + 焦点/组合输入行离屏 `pinned` 保活 + 累积边缘物理像素对齐。
- `text_field` 在通用 `ViewCtx` 树内封装版本号围栏快照对账（UTF-16 选区、iOS `markedTextRange` / Android `ComposingSpan` 保护、回写去回声、OTP 验证码 `textContentType` / `autofillHints` 属性声明，以及 `on_cleanup` 回调清零）。

**验收约束**：
1. 在 `1,000` 行与 `50,000` 行可变高度图文+输入框混合卡片列表中滚动、头插、重排：断言存活 `OwnerScope`、布局节点与原生 `UIView`/`View` 数量严格受 `window + overscan + pinned + departing` 常数上界约束；iOS `UIScrollView` `bounds.origin` 不被误重置，Android `EditText` 精确测量与最小化 `requestLayout` 遍历计数达标。
2. 中文拼音组合输入进行中触发同业务 key `Reorder`、上方行变高以及焦点行滚出视口再滚回：在 `VirtualMobileHost`、iOS Simulator XCTest 与 Android API 35 模拟器上均验证原生焦点、正在拼写的组合串与 UTF-16 选区零丢失、零覆盖。
3. 通过 `PR+CI` 三平台全绿合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-03 正文

**目标**：在通用 `ViewCtx` 组件树中集成可组合的交互式导航栈（`navigation_stack`）、可拖拽取消底部抽屉（`bottom_sheet`）、响应式环境信号（安全区、软键盘避让边距、动态字号缩放、深色模式、触觉反馈）以及任意容器内可嵌入的多实例 `@locus` 2D 矢量画布组件（`canvas_view`）。

**边界**：
- 扩展 `src/ui_wire/`、`src/ui/`、`src/ui_native/` 及 `platforms/{shared,ios,android}/`。
- `navigation_stack` 与 `bottom_sheet` 支持任意 `ViewCtx` 页面子树压栈/弹栈与事务号关联的交互式侧滑返回 / Android Predictive Back（`Start -> Progress -> Cancel | Commit`，半途取消 100% 保活页面作用域与未提交输入，确认提交精确销毁一次并恢复下层读屏可达性与焦点）。
- `canvas_view` 在任意 `scroll_view` 或卡片内挂载独立 `@locus.SceneGraph` + `@locus.PointerRouter`，在原生触摸回调返回前同步完成消费/指针捕获/父级 `UIScrollView` 或 `ViewGroup.requestDisallowInterceptTouchEvent` 滚动抢占仲裁，采用持久背板单次脏区并集裁剪重放 `@locus` 绘制流（覆盖 `is_noop()` 跳过与 `has_damage() && !has_ops()` 末图元擦除），并同步暴露画布虚拟无障碍子元素给 VoiceOver 与 TalkBack。

**验收约束**：
1. 构造「主列表页（含可编辑搜索框 + 虚拟卡片列表）→ 点击推入详情页（含内嵌可拖拽 `@locus` 矢量图表 + 打开底部操作抽屉）」完整多页面复合蓝图，同一份交错轨迹（编辑 → 滚动 → 侧滑返回半途取消 → 拖拽图表触发多指与父滚动抢占 → 删除图表末个图元 → 旋转屏幕/软键盘弹出安全区同变 → 确认返回卸载详情页）在 `VirtualMobileHost`、C11、iOS Simulator XCTest 与 Android API 35 模拟器上状态与像素/几何完全一致。
2. 详情页与内嵌画布卸载后（含无下一帧直接退出路径）验证 `@delta`、`@layout` `is_clean()`、`@locus` `SceneGraph` 与 `PointerRouter` `is_strictly_clean()`，且原生视图、字形池与 JNI 引用全部回到挂载前基线。
3. 通过 `PR+CI` 三平台全绿合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-04 正文

**目标**：收口 `fluxionlab/basis` 面向新业务项目开箱即用的公开门面、可替换应用入口模板、200 轮跨页面 Perceus RC 零泄漏高压长稳门禁与开发文档。

**边界**：整理公开 API（保持根包 `src/` 仅导出 `version()`，保持 `src/app/` 既有 8 个根函数不动以满足 `check-canvas.py`，在 `src/ui/` 提供清晰正交的移动端通用构建器门面，零内部协议偏移或测试钩子泄漏）、增补 200 轮高压长稳套件并同步更新 `README.mbt.md`（**必须保留 `scripts/test-moon.sh` 强制校验的两个既有 doctest 名称 `'readme: workspace baseline'` 与 `'readme: press and close three business roots'`**，在其后增补 `src/ui/` 零 `ignore(...)` `.mount()` 示例）、`docs/agent-project-profile.md` 与 `docs/mobile-architecture-overview.md`。
**验收约束**：
1. **Perceus RC 闭包自捕获与原生资源 200 轮长稳压测**：在业务回调中故意捕获组件句柄 `Ref` 的真实复合页面（嵌套卡片 + 50,000 行虚拟编辑列表 + 导航推入弹出 + `@locus` 画布 + 拒帧恢复）上连续执行 `200` 轮挂载/交互/销毁，断言三后端同构测试、C11（RSS 稳态无单调线性增长）、iOS Simulator XCTest 与 Android API 35 CI 全部 `is_clean()` / `is_strictly_clean()` 且原生视图/字形/JNI 存活计数严格归零。
2. **独立干净克隆端到端核验**：从干净临时克隆按文档替换自定义多组件业务根（零 `ignore(...)` `.mount()` 风格），编译单一 `--release` 归档（核验恰好 `1` 个 `moonbit_init`），跑通三后端 `README.mbt.md` 示例、C11 与本机 iOS 模拟器测试。
3. 推送最终代码检查点至 `origin main`，按 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status` 确认 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35）三作业 100% 绿色通过，随后提交归档终态记录。
**价值判断**：遵循「各项共同约定」。

### Q-05 正文

**目标**：一次性闭合 `fluxionlab/basis` Phase 2（`Q-01`–`Q-04`）完工后独立对抗性代码审计汇总的全部跨端交互边界、自定义根启动覆盖、隔离层触控/焦点与门禁完备性缺陷（共 `9` 项 `P1` 与配套 `P2`），并同步升级 `.github/workflows/ci.yml` 的 `@delta` 锁定提交至最新主干 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`。

**边界**：更新 `.github/workflows/ci.yml`、`src/ui/`、`src/ui_wire/`、`src/ui_native/`、`src/ui_demos/`、`platforms/shared/basis_ui_*.{h,c}`、`platforms/ios_ui/`、`platforms/android_ui/`、`scripts/{check-ui-facade.py,check-ui-jni.py,check-ui-abi.py,build-ui-root.sh,build-android-ui.sh}` 及 `docs/basis-v2-hardening/`（**严禁触碰任何 Phase 1 锁定路径**如 `src/app/`、`platforms/ios/`、`platforms/android/`、`platforms/shared/{basis,canvas,editor}.h` 或既有 Phase 1 `scripts/check-*.py` / `test-host-failures.sh`，并保持 Q-01/Q-02/Q-03 三份黄金轨迹 `exact_match=1` 100% 兼容）。
- 具体实现：
  1. **块 A — 上游 `@delta` 锁定升级、`Q-04` 自定义根启动修复与门禁/清理加固（`Q-04-P1-01`、`Q-04-P2-01..03`、`Q-01/02 P2`）**：
     - 将 `.github/workflows/ci.yml` 中 `fluxionlab/delta` 的默认 `ref` 从 `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03` 升级为 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`。
     - **闭合 `[Q-04-P1-01]`**：在 `BasisUIHost.java` 新增不调用 `nativeSelectRoot` 的 `mountDefaultRoot(...)`，并在 `BasisUIActivity.mountIfNeeded()` 中改为调用 `host.mountDefaultRoot(...)`（修复 Android APK 启动时 `mountShowcase` 无条件调用 `nativeSelectRoot(0)` 覆盖用户编译替换的自定义业务根的缺陷），新增 Android API 35 仪器测试验证预选/默认 `active_root` 在 Activity 启动挂载时不被重置为 Showcase。
     - **闭合 `[Q-04-P2-01..03]` 与 `[Q-01/02 P2]`**：在 `scripts/build-ui-root.sh` 检测 `@<alias>.` 依赖前先剥离注释与字符串字面量并补全 `@style.`/`@text.`/`@geom.`/`@scene.`/`@input.`/`@math.`/`@list.`/`@core.` 子包映射，为 `scripts/build-android-ui.sh` 增加 `--custom-root <c-file>` 支持并在未传参时确保默认 `ui_native.c` 随源码最新重建；在 `scripts/check-ui-facade.py` 补齐方法集合双向相等校验（检出 `missing_methods`）、不透明结构体 `// private fields` 与字段禁词校验、字符串字面量感知的 `ignore(` 扫描，并将 `src/ui_demos/endurance_demo.mbt` 移入 `required`（同步扩展 `--self-test-mutations`）；在 `src/ui/core.mbt` 的 `register_view_cleanup` 中将 `ViewRecord` 的 7 个 `EffectHandle?` 字段显式置 `None`，在 `UiApp::is_clean()` 增补 `virtual_lists.is_empty()` 与全部 8 个 `*_handlers.is_empty()` 校验，并在 `src/ui_demos/endurance_demo.mbt` 为 `bottom_sheet` / `navigation_stack` / `scroll_view` 挂上自捕获 `.on_dismiss` / `.on_transaction_{cancel,commit}` / `.on_scroll` 闭包诱饵。
  2. **块 B — 闭合 `Q-01` / `Q-02` 原生交互与 Builder 对称性缺陷（`Q01/02-P1-1..5`）**：
     - **`[Q01/02-P1-1]` 非 `Button` 视图 `.on_pointer(...)` 原生触摸接通**：通过 `SetBoxStyle` 标志位将容器/盒视图是否挂载 `on_pointer` 监听同步至宿主，使 iOS `BasisUINodeView`（`touchesBegan:/Moved:/Ended:/Cancelled:`）与 Android `NodeView`（`onTouchEvent`）在标志位开启时采集并上发真实原生触摸指针事件（未开启标志位的普通容器保持原有事件穿透），在 iOS XCTest 与 Android API 35 测试中以真实原生触摸事件（非仅直接调 `enqueuePointer`）验证普通 `box.on_pointer(...)` 触发。
     - **`[Q01/02-P1-2]` & `[Q01/02-P1-4]` `scroll_view` 横向滚动原生适配与命令式 `scroll_to` 钳制**：在普通 `scroll_view` 的 `UiApp::scroll_to` 路径对非有限与越界偏移统一钳制至 `[0.0, max(0.0, content - viewport)]`；在 iOS `BasisUIScrollView` 按 `horizontal`/`vertical` 轴开关精确锁定禁用轴偏移，在 Android `ScrollNodeView` 支持 `horizontal(true)` 原生横向触控与程序化滚动（并在双端补充横向滚动与越界 `scroll_to` 测试）。
     - **`[Q01/02-P1-3]` 原生获焦失败或未入窗重同步时的焦点修正上发**：当 MoonBit 侧乐观置 `focused = true` 而原生侧 `becomeFirstResponder` / `requestFocus` 失败或 `FLAG_FULL_SYNC` 后实际未持有原生焦点时，宿主在安装保护期结束后主动上发焦点修正状态，防止失焦行在 `virtual_list` 中滞留 `pinned`。
     - **`[Q01/02-P1-5]` & Builder 响应式方法对称性**：为 iOS `BasisUIMultilineTextFieldView`（`UITextView`）增加可见占位 `UILabel`（随文本非空自动显隐并对齐内边距/字号）；在 `src/ui/builders.mbt` 补齐 7 个对称响应式绑定方法（`ButtonBuilder::bind_opacity`、`ButtonBuilder::bind_border`、`TextBuilder::bind_opacity`、`ImageBuilder::bind_opacity`、`ImageBuilder::bind_background`、`CanvasViewBuilder::bind_opacity`、`CanvasViewBuilder::bind_border`），同步更新 `scripts/check-ui-facade.py` 的 `UI_ALLOWED_METHODS` 与 `bash scripts/update-mbti.sh`。
  3. **块 C — 闭合 `Q-03` 导航/抽屉/画布跨端一致性缺陷（`Q03-P1-01..03` & `Q03-P2-01..03`）**：
     - **`[Q03-P1-01]` `a11yIsolated` 背景子树触控阻断与活跃原生输入解绑**：iOS `setA11yIsolated:YES` 同步置 `userInteractionEnabled = NO`（解封时 `BasisUIBottomSheetView` 恢复为 `isOpen`），Android `NodeView` 在 `a11yIsolated` 为真时于 `dispatchTouchEvent` 返回 `false` 并置 `FOCUS_BLOCK_DESCENDANTS`（杜绝点击压栈页空白处穿透触发下层隐藏按钮或半高抽屉背景穿透）；进入隔离态（`false -> true`）时释放被隔离子树内的活跃原生 `firstResponder` / 重定向 Android `EditText` 焦点，同时保留逻辑保存焦点标记以供弹栈/关抽屉恢复且保持 Q-03 19 步黄金快照 100% 逐字节一致。
     - **`[Q03-P1-02]` Android 14+ 系统返回键按需注册与嵌套 `NavigationStack` 目标选择**：`findInteractiveBackTarget` 跳过 `isA11yIsolated()` 背景子树且仅选取 `canPop()`（`depth > 1`）的 `NavStackNodeView` 或打开态 `BottomSheetNodeView`；`BasisUIActivity` 仅在存在可回退/可关闭目标时注册 `OnBackAnimationCallback`，根态无弹窗时自动注销以恢复系统默认返回退出。
     - **`[Q03-P1-03]` 四宿主统一父级 `BottomSheet` 兄弟隔离同步与多兄弟焦点恢复**：在 `VirtualMobileHost`、`platforms/shared/basis_ui_host.c`、iOS 与 Android 四端统一按父容器下所有存活打开态 `BottomSheet` 聚合重算兄弟 `a11y_isolated`（覆盖打开态 `BottomSheet` 卸载、同父双 `BottomSheet` 之一关闭、以及抽屉打开期间动态 `InsertChild`/`ReorderChildren` 新兄弟），且关闭抽屉恢复焦点时按 `viewId` 升序遍历父容器下**全部**解封兄弟子树。
     - **`[Q03-P2-01..03]`**：增量新增支持 `(keyboard_inset, font_scale)` 的 `basis_ui_reconnect_ext`（保留原 `basis_ui_reconnect` 兼容包装，所有新增 C-ABI/JNI 符号必须同步在 C11 共享层引用并更新 `scripts/check-ui-abi.py` / `scripts/check-ui-jni.py` 白名单）及 Android `BasisUIHost` 动态密度 `scale` 同步；在 `src/ui_wire/codec.mbt` `validate_locus_wire_v1` 与 `SoftwareCanvasBacking` 补齐内部 `@locus` 指令校验和 `16384` 物理尺寸上限饱和（对齐 C11 `DEF-06`）；在 `CanvasPrepareContext::measure_and_attach_text` 入口先检查 `self.canvas.scene.contains(node)` 再调用测量，杜绝悬空节点泄漏 `Party 1` `ShapedTextId`。

**验收约束**：
1. 本机 `python3 scripts/check-ui-facade.py --self-test-mutations`、`python3 scripts/check-ui-jni.py`、`bash scripts/test-ui-native.sh`（C11 Release 200 轮 RSS + ASan/UBSan + iOS 双 SDK + 三份黄金 `exact_match=1` + 自定义根验证）及完整 7/7 `bash scripts/ci.sh` 全部零警告通过，Phase 1 锁定路径与 `.deps/*` 零污染。
2. 通过 `PR+CI`（`ubuntu-latest`、`macos-latest` iOS Simulator、`ubuntu-24.04` Android API 35 模拟器三作业全绿）合入 `main`，验收者在 `origin/main` 干净克隆上完成终验。
**价值判断**：遵循「各项共同约定」。

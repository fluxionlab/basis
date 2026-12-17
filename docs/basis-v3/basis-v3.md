# 任务

status: 进行中

会话后端：Antigravity（独立顶层会话，绑定 Antigravity `basis` 项目 ID `a95ae2ff-6640-4487-a4f5-92098827f98f`；编排任务内部子角色使用 Antigravity 原生 `invoke_subagent` 隔离执行）
会话启动：`/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md`（派发多行模板时必须经 `--stdin <<'PROMPT_EOF'` 传入 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w <执行目录> --model gemini-4-neon-high --stdin <<'PROMPT_EOF'`，严禁将含反引号的多行模板置于双引号参数内）
会话启动参数：`-w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high`
主仓库根：`/Users/draco/Work/fluxionlab/basis/main`（检出主分支 `main`，远端 `origin`）
hub：`/Users/draco/Work/fluxionlab/basis`（隔离 worktree 建在 `<hub>/<任务名>`）
并发上限：1（同时处于`修复中`的行数上限——本机 iOS Simulator XCTest 独占同一已启动的模拟器，本仓串行推进以杜绝模拟器抢占冲突，同时与 `layout`、`locus`、`headless`、`prism` 跨仓全速并行）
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
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`（请从该绝对路径或当次检出的 `docs/basis-v3/basis-v3.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`（涉及 Android JNI/Java 或 iOS 原生代码时，可在首个里程碑推送后开启草稿 PR `gh pr create --draft --base main --head ${任务名} --fill` 尽早验证远端 `ubuntu-24.04` Android API 35 模拟器 CI）。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），本机 `bash scripts/ci.sh` 通过后先 `git push -u origin ${任务名}`，创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04` Android API 35 模拟器作业全绿）后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch`）；验收者在 `origin/main` 的干净克隆上核验。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一使用 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
```

## 队列

来源：依据 [`docs/agent-project-profile.md`](../agent-project-profile.md)、[`docs/mobile-architecture-overview.md`](../mobile-architecture-overview.md) 与六仓完工后穿透审计结论，全面打通 `fluxionlab/basis` 面向首个真实移动端业务项目的 Day-1 真机产品化闭环：根治两处 CI 并发竞态、接通 `@ui.canvas` 真机触控自动刷帧与线程安全异步 `wake` 宿主唤醒钩子、修复 Android API 30–35 真机系统返回/沉浸式安全区/配置变更热重连与 `BottomSheet` 触控拦截、落地双端原生异步图片解码与画布 `DrawImage`、修复 iOS CoreText `\n` 换行分段与控制器重绑 RC 清理、补齐核心文本排版与登录/表单输入属性，以及提供支持任意独立外部多包 `moon.mod` 业务仓库的 iOS `.app` 与 Android `.apk` 工程化打包链路。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | mobile-interactive-wake-back-and-ci | 无 | worktree | 阅读本文 Q-01 正文 |
| Q-02 | P0 | 已修复 | 编排 | native-image-typography-and-forms | Q-01 | worktree | 阅读本文 Q-02 正文 |
| Q-03 | P1 | 未修复 | 编排 | external-app-packaging-and-ios-build | Q-02 | worktree | 阅读本文 Q-03 正文 |

### 各项共同约定

- **Phase 1 业务锁定红线与精准局部授权例外**：
  - **严禁修改** Phase 1 业务与协议代码：`src/app/`、`platforms/shared/{basis,canvas,editor,roundtrip,article_roundtrip,canvas_roundtrip,editor_roundtrip,windowed_roundtrip}.{h,c}`、`platforms/android/`、`platforms/ios/{Counter,Editor,Passkey,Chart,main}.{h,m}` 及对应的 Phase 1 符号白名单校验器（`scripts/check-jni.py`、`scripts/AndroidOwners.java`、`scripts/check-canvas.py`、`scripts/protocol_types.py`、`scripts/test-host-failures.sh`）。
  - **唯一获用户明确授权精准解锁的两处测试基建文件**（仅限在 `Q-01` 按下述边界修复 CI 竞态）：① `scripts/test-moon.sh`（消除并发测试子进程管道行交错，同时确保 `scripts/test-host-failures.sh` 全部故障注入预期 100% 通过）；② `platforms/ios/WindowGestureTests.m`（**严禁增删或重命名任何 `test*` Objective-C 方法选择器符号**以保持 `scripts/test-ios.sh` 符号集合白名单 100% 匹配，仅修正 `testArticleEdge` 与 `testInertialScroll` 方法体内的拖拽起点/等待稳定逻辑）。
  - Phase 2/3 所有新能力继续演进于 `src/ui_wire/`、`src/ui/`、`src/ui_native/`、`platforms/shared/basis_ui_*.{h,c}`、`platforms/ios_ui/`、`platforms/android_ui/` 与对应 Phase 2/3 校验脚本（`scripts/check-ui-facade.py`、`scripts/check-ui-jni.py`、`scripts/build-ui-root.sh`、`scripts/build-android-ui.sh`、新增 `scripts/build-ios-ui.sh` 等）；若既有的三套黄金轨迹（`spine_v1`、`list_editor_v1`、`nav_canvas_v1`）因帧协议扩展字段发生变化，必须保持四宿主（`VirtualMobileHost`、C11、iOS、Android）100% 逐字节精确对账一致（优先采用保持默认标志位向后兼容或四端同步更新并经全量对账校验）。
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:/Users/draco/.nvm/versions/node/v26.13.0/bin:$PATH"`；干净克隆复验时设置 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh`。`.deps/{delta,layout,locus}` 严格只读。
- **准入分类与价值判断（无人值守必填项）**：
  - **准入分类**：全部为 **A 类**（完全由三后端同构测试、C11 往返与 ASan/UBSan、本机与 `macos-latest` iOS Simulator XCTest、`ubuntu-24.04` Android API 35 模拟器真库加载与 UI 交互测试客观判定）。
  - **残余容忍**：`0`（真机画布触控不刷帧、异步 `wake` 缺失、Android 系统返回直接杀 Activity、图片无法原生解码渲染、Perceus RC 泄漏、编译警告或三平台 CI 失败容忍度均为 `0`）。
  - **抽样策略**：三后端与四端宿主 100% 全量执行。
  - **付费验证上限**：`0 美元`（不依赖实体手机插线或 Apple Developer 付费签名证书，iOS 构建面向无需付费证书的 Simulator `.app` 及未签名 Device 编译验证）。
  - **范围判定与降级分支**：本机缺 Android SDK/NDK 时本地跑 Clang JNI/C11 严格编译与 `check-ui-jni.py`，在 GitHub Actions `ubuntu-24.04` API 35 模拟器作业完成真机行为终验；核心不变量无降级分支。

### Q-01 正文

**目标**：一次性根治两处 CI 竞态与陈旧 `.deps` 软链隐患，并打通移动端真机实时交互与系统宿主生命周期四大核心闭环（`@ui.canvas` 真机触控自动刷帧、零常驻轮询的线程安全异步 `wake` 帧调度钩子、Android API 30–35 真机系统返回/沉浸式安全区/`BottomSheet` 触控拦截/配置变更热重连，以及控制器重绑 Perceus RC 零泄漏）：
1. **根治两处 CI 竞态与 `.deps` 软链自愈（关闭 `[Basis-P1-9]` & `[Seam-P1-4]`）**：
   - 修改 `scripts/test-moon.sh`：消除 `moon test` 多进程并发写同一 stdout 管道导致的跨进程行拼接——**必须保留行首顶格的 `moon test "$@" --outline > "$results/outline"` 原行格式不变**（锁定的 `scripts/test-host-failures.sh` 第 965 行依赖 `sed '/^moon test .*--outline/i\...'` 在其上方注入 `--filter` 故障参数！严禁改成缩进循环按包调用 `--outline`），将实际测试执行行改为 `moon test --no-parallelize "$@" -v`（或加 `-j 1`），确保 `scripts/test-host-failures.sh` 全部嵌套运行 100% 稳定通过。
   - 在不增删任何 `test*` 方法名符号的前提下修改 `platforms/ios/WindowGestureTests.m`：`testArticleEdge` 避开 `x = 0.03`（`~12pt`）的 iOS 26.5 系统左边缘返回手势抑制区（改用中心 `x = 0.5`、`pressForDuration:0.05` 并在异步图片排版稳定或有限重试循环内断言滚出视口）；修复 `testInertialScroll` 重试循环内 `attempt == 0` 时 `XCTAssertTrue` 直接中止后续重试的缺陷。
   - 升级 `scripts/ensure-deps.sh`：当 `.deps/$name` 为符号链接（`-L`）且指向 `*/_build/*` 时自动重新解析并重链到同级工作区检出目录（真实目录保持不动）。
2. **修复 `@ui.canvas` 真机触控自动刷帧 + 新增线程安全异步 `wake` 宿主唤醒回调（关闭 `[Basis-P0-1]` & `[Basis-P1-2]`）**：
   - 在 `platforms/ios_ui/BasisUIHost.m`（`dispatchCanvasPointerForViewId:...`）与 `platforms/android_ui/.../BasisUIHost.java`（`dispatchCanvasPointer`）中：当 `autoFlushInteractiveEvents` 开启时，与其他上行输入路径一致地触发自动刷新调度（`scheduleAutoFlushIfNeeded` / 交互帧刷新），严禁遗漏；编写**不手动调用 `tickInstance`** 的真实 UIKit `UITouch` / Android `MotionEvent` 测试，验证触摸拖动 `@ui.canvas` 修改响应式信号后屏幕像素立即自动刷新。
   - 在不引入 60Hz 常驻空转轮询的前提下，扩展 `src/ui_native/`（`abi.h`、`entry.mbt`、`stub.c`）、`src/ui/`（如 `ctx.request_frame()` / `UiApp` wake 钩子及后台/C 侧可调用的 `basis_ui_request_frame(int32_t instance)` 导出函数，同步更新 `check-ui-jni.py` / 导出表断言）、C11 宿主、iOS `BasisUIHost.m`（主线程合并单次 `tickInstance`，跨线程调用安全且同一帧多次 `wake` 合并为 `1` 次 `flush`）与 Android `bridge_ui.c` + `BasisUIHost.java` / `BasisUIActivity.java`（主线程 `Choreographer` / `Handler` 合并单次刷新，宿主销毁后迟到回调安全忽略）。
3. **修复 Android 真机系统返回、API 30–34 沉浸式安全区防双算、`BottomSheet` 子控件拖拽拦截与 Activity 重建热重连（关闭 `[Basis-P0-3]`、`[Basis-P1-5]`、`[Basis-P1-6]`、`[Basis-P1-7]`）**：
   - 在 `platforms/android_ui/app/src/main/AndroidManifest.xml` 补齐 `android:enableOnBackInvokedCallback="true"`、自适应深浅色系统主题（消除浅色硬编码）及 `density|keyboard|keyboardHidden|navigation|locale|layoutDirection` `configChanges`；在 `BasisUIActivity.java` 补齐 API 30–33 返回兼容回退（当存在可交互 `NavStack` 子页或打开的 `BottomSheet` 时拦截返回并派发关闭/出栈，栈底无弹层时放行系统默认返回），在 API 35 模拟器测试中通过真实系统返回触发（而非直接调私有 `onPredictiveBackStarted`）验证返回出栈而不退出 Activity。
   - 在 `BasisUIActivity.java` 显式启用全版本 Edge-to-Edge（`setDecorFitsSystemWindows(false)` 与 `SOFT_INPUT_ADJUST_NOTHING`），消除 Android 11–14 系统缩进与 `ctx.safe_area()`/`ctx.keyboard_inset()` 的双重叠加。
   - 为 Android `BottomSheetNodeView` 补齐 `onInterceptTouchEvent` + `touchSlop` 阈值与向下速度判定：在弹层内部按钮/文本上向下拖动达到阈值即可平滑拦截并拖拽关闭弹层，轻点空白背景不产生任何虚假 `NAV_TX_START`/`CANCEL` 事务。
   - 在 `BasisUIActivity` 发生配置变更重建（`isChangingConfigurations()` / `onRetainNonConfigurationInstance` 或静态存活表）时不销毁 MoonBit 实例，而是在新 Activity 挂载时调用已有的 `reconnectInstanceExt` 完整保留内存业务状态；仅在真正退出（`!isChangingConfigurations()`）时 `disposeInstance`。
4. **修复控制器重复绑定 Perceus RC 泄漏与延迟卸载误擦除（关闭 `[Basis-P1-4]`）**：
   - 在 `src/ui/canvas.mbt`（`CanvasViewBuilder::controller`）重复绑定新控制器前先将旧控制器 `binding.val` 置 `None`；在 `CanvasController`、`NavController`、`BottomSheetController` 的 `on_cleanup` 中校验 `r.val` 仍指向当前正在销毁的视图/弹层实例时才置 `None`，防止 `departing_overlays` 延迟清理误擦除同事务已复用到新视图上的活跃控制器。

**边界**：修改 `scripts/test-moon.sh`、`platforms/ios/WindowGestureTests.m`（仅方法体内）、`scripts/ensure-deps.sh`、`src/ui/`、`src/ui_native/`、`platforms/shared/basis_ui_*.{h,c}`、`platforms/ios_ui/`、`platforms/android_ui/`、对应校验与构建脚本（`scripts/check-ui-facade.py`、`scripts/check-ui-abi.py`、`scripts/check-ui-jni.py`、`scripts/build-ui-root.sh`、`scripts/test-ui-native.sh`、`scripts/test-ios-ui.sh`、`scripts/build-android-ui.sh`）及 `docs/mobile-interactive-wake-back-and-ci/`。
**验收约束**：本机 7/7 `bash scripts/ci.sh` 零警告通过；iOS Simulator XCTest 与 Android API 35 `connectedDebugAndroidTest` 实测覆盖无手动 `tick` 的画布触控重绘、跨线程并发 `wake` 合并为单帧刷新、真实 Android 系统返回弹出 `NavStack`/`BottomSheet`、Activity 重建 `reconnectInstanceExt` 状态零丢失、`BottomSheet` 子按钮上向下滑关闭，以及控制器重复绑定/同事务复用后 `UiApp::is_clean()` 与 200 轮压测 100% 零泄漏；通过 `PR+CI` 合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-02 正文

**目标**：打通移动端真实业务界面必不可少的「双端原生图片解码与画布 `DrawImage`」、「iOS CoreText 硬换行与代理对安全整形」及「Day-1 文本排版与表单输入核心能力」：
1. **端到端原生图片加载解码与 `@locus` 画布 `DrawImage`（关闭 `[Basis-P0-2]`）**：
   - 在 iOS（`BasisUIHost.m` / `BasisUIViews.m`：基于 `UIImage` / `ImageIO` 后台异步解码 + 主线程回填缓存）与 Android（`BasisUIHost.java` / `BasisUIViews.java`：基于 `BitmapFactory` 后台解码器 + 主线程回填缓存）及 C11/内存宿主完整实现真实图片加载：
     - 支持三类纯净无网络耦合来源：① 应用打包资源 `asset://<relative_path>`（iOS Bundle 资源目录 / Android `AssetManager`）；② 本地沙盒文件路径 `file://<abs_path>`；③ MoonBit 侧内存注册图像（提供公开 API 在 `UiApp`/`ViewCtx` 注册 PNG 字节或未压缩 RGBA8 像素并生成稳定 URI/图像句柄，且支持注销释放避免长会话内存增长；注意 `scripts/check-ui-facade.py` 严禁 `src/ui` 任何公开函数、字段或枚举变体名以 `_raw` 结尾或含 `golden`/`fixture`/`debug_hook`，内存 RGBA 图像 API 请使用 `register_rgba8_image` / `ImageData::Rgba8` 等干净命名）。
     - 异步解码完成后真实上发 `BASIS_UI_UPLINK_IMAGE_LOADED`（回填真实像素逻辑宽高以驱动未显式定宽高 `ctx.image(...)` 自动重排并触发 `.on_load`），失败或不存在的源真实上发 `BASIS_UI_UPLINK_IMAGE_FAILED`（触发 `.on_error`），并统一 iOS 与 Android 在未加载态与 `tint` 着色态下的绘制语义。
     - 同步接通 `@ui.canvas` 中 `@locus.RenderOp::DrawImage` 在 `canvas_raster.mbt`、`basis_ui_canvas.c`、iOS CoreGraphics（`BasisUIViews.m`）与 Android `Canvas`（`bridge_ui.c` + `BasisUIViews.java`）上的真实图像绘制（将 `@locus.ImageId` 映射到已注册/已加载的宿主图像表）。
2. **修复 iOS CoreText 显式换行符 `\n` 分段与极窄宽度 UTF-16 代理对保护（关闭 `[Basis-P1-3]`）**：
   - 修复 `platforms/ios_ui/BasisUITextParagraph.m`：在调用 `CTTypesetter` 折行前按硬换行符（`\n`、`\r\n`、`U+2028`、`U+2029`，含末尾空行）分段生成多行 `CTLineRef`（无论 `hasMaxWidth` 为 `YES` 或 `NO`），确保 `"Line 1\nLine 2\n"` 在 iOS 上的 `lineCount`、测量总高与逐行绘制位置与 Android `StaticLayout` 一致；当 `maxWidth` 窄于单字形回退推进时，使用 `[text rangeOfComposedCharacterSequenceAtIndex:]` 按完整组合字符序列（字素簇）推进而非硬切 `1` 个 UTF-16 码元，彻底杜绝切裂 Emoji 代理对。
3. **补齐移动端 Day-1 文本样式、登录/表单输入属性、圆角子视图裁剪与非虚拟滚动区聚焦自动避让键盘（关闭 `[Basis-P1-8]` & `[P2-1]` 裁剪项）**：
   - 在保持默认参数与既有三套黄金轨迹 100% 兼容的前提下，扩展 `src/ui_wire/`、`src/ui/builders.mbt`、`src/ui_native/`（`entry.mbt`、`abi.h`、`stub.c`，同步向宿主 `basis_ui_shape` 整形接口传入字重/对齐/最大行数/省略号参数）、C11、iOS 与 Android 宿主：
     - **文本排版（`TextBuilder`）**：支持 `font_weight`（`Regular` / `Medium` / `Semibold` / `Bold` 及响应式 `bind_font_weight`）、`text_align`（`Start` / `Center` / `End`）、`max_lines(Int)` 与尾部省略号 `ellipsis(Bool)`（双端整形测量与实际绘制严格反映字重、对齐与最大行数截断高度）。
     - **表单输入（`TextFieldBuilder`，同时覆盖 `text_field` 与 `multiline_text_field`，保持单一构建器类型勿拆新类型）**：支持密码掩码 `secure(Bool)`（iOS `secureTextEntry` / Android 密码掩码转换）、键盘类型 `keyboard_type`（`Default`、`Email`、`Number`、`Decimal`、`Phone`、`Url`）、回车键类型与单行提交回调 `on_submit(() -> Unit)`（必须在 `OwnerScope::on_cleanup` 中置 `None` 并纳入 `check-ui-facade.py` 与 `is_clean()` 检查！）、扩展 `AutofillKind`（补齐 `Username`、`Password`、`Email`）及可配置 `autocorrect(Bool)`；当普通 `scroll_view`（非 `virtual_list`）内的输入框获焦且 `keyboard_inset` 抬起遮挡焦点框时，自动将焦点输入框滚入可见安全区域。
     - **容器裁剪（`ContainerBuilder`，覆盖 `box`/`column`/`row`/`stack`）**：新增可选 `.clips_to_bounds(Bool)`（默认 `false` 保持既有黄金与阴影外溢行为；显式设 `true` 时开启 iOS `masksToBounds = YES` 与 Android `ClipToOutline` 圆角裁剪）。

**边界**：修改 `src/ui_wire/`、`src/ui/`、`src/ui_native/`、`platforms/shared/basis_ui_*.{h,c}`（及如需扩展 `platforms/shared/basis_text_pool.{h,c}`）、`platforms/ios_ui/`、`platforms/android_ui/`、配套构建与白名单脚本（`scripts/check-ui-facade.py`、`scripts/check-ui-abi.py`、`scripts/check-ui-jni.py`、`scripts/test-ui-native.sh`、`scripts/test-ios-ui.sh`、`scripts/build-ui-root.sh`、`scripts/build-android-ui.sh`）、相关测试与文档目录 `docs/native-image-typography-and-forms/`。
**验收约束**：本机 7/7 `bash scripts/ci.sh` 零警告通过；双端原生测试实测验证真实 PNG/内存 RGBA 图片加载回填非零尺寸并渲染非空像素、无效路径触发 `on_error`、画布 `DrawImage` 真实像素回读、iOS `"A\nB\n"` 三行高度与窄宽 Emoji 零裂口、粗体宽度/居中对齐/`max_lines=2` 高度截断、密码框掩码与 `on_submit` 触发及卸载零 RC 残留、圆角容器裁剪子视图；既有三套黄金轨迹四端 `exact_match=1`；通过 `PR+CI` 合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-03 正文

**目标**：打通外部独立多包 `moon.mod` 业务仓库的开箱即用接入与双端独立应用打包流水线（关闭 `[Basis-P1-1]` 及 `[P2-2]` Xcode 编译标志加固）：
1. **公开可链接的业务根注册契约（摆脱单文件拷贝限制）**：
   - 在 `src/ui_native/` 设计并导出干净的公共注册 API（例如 `@ui_native.register_app_root((@ui.ViewCtx) -> Unit)` 或文档化标准桥接包），使**完全位于 `basis` 仓库目录之外、拥有独立 `moon.mod`、多个业务子包（如 `models/`、`pages/`、`components/`）与自有依赖的真实外部业务工程**能够直接将 `fluxionlab/basis` 作为只读依赖引入，产出完整的原生 C/静态库产物，而无需把代码拍平成单个 `.mbt` 文件拷进 `basis` 源码树（同时保留 `scripts/build-ui-root.sh --custom` 单文件快捷模式向后兼容）。关键编译器机制提示：MoonBit `1.0.0-rc2` C 后端仅发射当前根目标 `foreign_library` 包自身声明的 `#export_name` C 导出符号，被作为依赖导入的子包中的 `#export_name` 会被 DCE 裁剪；因此外部工程接入或 `build-ios-ui.sh` / `build-android-ui.sh` 打包外部 `moon.mod` 时，可由构建脚本在临时 `_build` 桥接目录自动生成薄 `foreign_library` 根包装包转发全部 `basis_ui_*` `#export_name` 符号并调用外部业务包注册入口（或采用经实测保留完整 `basis_ui_*` ABI 符号表的等价机制），确保 Android NDK `-Wl,--no-undefined` 与 `check-ui-abi.py` / `check-ui-jni.py` 100% 通过。
2. **新增独立 iOS 应用构建脚本 `scripts/build-ios-ui.sh` 并增强 `scripts/build-android-ui.sh` 资源打包**：
   - 新增 `scripts/build-ios-ui.sh`：支持传入外部业务工程编译出的原生 C/库产物（`--custom-root <c-file>`）、自定义静态资源目录（`--assets-dir <dir>`，打包进 `.app` Bundle 供 `asset://` 直接读取）与可选 Bundle ID / 应用名，构建独立可运行的 iOS Simulator `.app` 包（不强行挂载依赖内置 Showcase `select_root(1..4)` 的内部 `BasisUIHostTests`），并提供 `--smoke-test` 在本机 Simulator 上真实安装启动该独立外部多包业务 `.app`、校验首屏挂载与零崩溃退出！
   - 增强 `scripts/build-android-ui.sh`：支持 `--assets-dir <dir>` 将外部业务静态资源打入 APK `assets/` 供 `asset://` 加载，并支持对外部多包业务产物构建的 APK 执行安装启动烟测。
   - 在 `platforms/ios_ui/BasisUI.xcodeproj/project.pbxproj` 补齐 `-fwrapv -fno-strict-aliasing` C 编译标志与序列号饱和保护，对齐 C11 与 Android CMake 确定性整数语义；同时在 `platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/BasisUIActivity.java` 补齐 Android 13（`Build.VERSION.SDK_INT == 33`）的 `android.window.OnBackInvokedCallback` 注册与反注册（因 `enableOnBackInvokedCallback="true"` 从 API 33 起即停用 `onBackPressed()`，须在 `SDK_INT == 33` 注册 `(OnBackInvokedCallback) this::handleLegacyBackPressed` 并在 `syncPredictiveBackRegistration`/`onDestroy` 将阈值放宽至 `SDK_INT >= 33` 以覆盖 API 30–35 全版本无死角返回），并在 `BasisUIHost`/`UiNative` 提供静态按 `instanceId` 唤醒辅助入口 `requestFrameForInstance(int)`。
3. **CI 端到端外部多包业务工程集成门禁与开发者文档**：
   - 新增自动化验证脚本并接入 CI：在 `$TMPDIR`（完全位于 `basis` 仓库外）动态创建一个含 `moon.mod` + 至少 2 个子包（如业务状态服务包 + 登录与画布页面包，综合使用粗体标题、`secure` 密码输入框、`asset://` 真实 PNG 图标、可触控 `@ui.canvas`、`NavStack` + `BottomSheet` 及异步 `wake` 刷新）的真实业务示例工程，通过 `moon build --target native --release` 构建并分别在 C11、`build-ios-ui.sh --smoke-test`（macOS CI）与 `build-android-ui.sh`（Android API 35 CI）上完成真实打包与启动运行验证！
   - 更新 `README.mbt.md`（同步 `src/README.mbt.md`）与 `docs/mobile-architecture-overview.md`，写清外部独立业务仓库 `moon.mod` 配置、入口注册、图片资源放置与 iOS/Android 打包命令。

**边界**：修改 `src/ui_native/`、`src/ui/`（如需配套导出）、`platforms/ios_ui/`、`platforms/android_ui/`、`scripts/build-ios-ui.sh`、`scripts/build-android-ui.sh`、`scripts/build-ui-root.sh`、`scripts/check-ui-facade.py`、`scripts/check-ui-abi.py`、`scripts/check-ui-jni.py`、`scripts/test-ui-native.sh`、`scripts/test-ios-ui.sh`、`.github/workflows/ci.yml`、`README.mbt.md`、`docs/mobile-architecture-overview.md` 及 `docs/external-app-packaging-and-ios-build/`。
**验收约束**：本机 7/7 `bash scripts/ci.sh`（含仓库外独立多包 `moon.mod` 业务工程端到端构建 + Simulator `.app` 启动烟测）零警告通过；远端三平台 GitHub Actions CI（含 `ubuntu-24.04` API 35 外部多包业务 APK 构建与安装启动校验）全绿后合入 `main`。
**价值判断**：遵循「各项共同约定」。

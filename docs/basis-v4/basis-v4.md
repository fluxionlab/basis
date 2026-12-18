# 任务

status: 已完成

会话后端：Antigravity（独立顶层会话，绑定 Antigravity `basis` 项目 ID `a95ae2ff-6640-4487-a4f5-92098827f98f`；编排任务内部子角色使用 Antigravity 原生 `invoke_subagent` 隔离执行）
会话启动：`/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md`（派发多行模板时必须经 `--stdin <<'PROMPT_EOF'` 传入 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w <执行目录> --model gemini-4-neon-high --stdin <<'PROMPT_EOF'`，严禁将含反引号的多行模板置于双引号参数内）
会话启动参数：`-w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high`
主仓库根：`/Users/draco/Work/fluxionlab/basis/main`（检出主分支 `main`，远端 `origin`）
hub：`/Users/draco/Work/fluxionlab/basis`（隔离 worktree 建在 `<hub>/<任务名>`）
并发上限：1（同时处于`修复中`的行数上限——本机 iOS Simulator XCTest 独占同一已启动的模拟器）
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
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md`（请从该绝对路径或当次检出的 `docs/basis-v4/basis-v4.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`（因组织级 `macos-latest` 并发槽位有限，建议全部功能里程碑在本机 `bash scripts/ci.sh` 通过后再在最后里程碑一次性开启正式 PR 跑三平台全量检查，避免中间草稿推送重复占用 85 分钟 `macos-latest` 队列）。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），本机 `bash scripts/ci.sh` 通过后先 `git push -u origin ${任务名}`，创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04` Android API 35 模拟器作业全绿）后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch`）；验收者在 `origin/main` 的干净克隆上核验。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一使用 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md`。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v4/basis-v4.md`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
```

## 队列

来源：依据六仓 Wave 1 完工与独立审计基线（`delta` `7a803b7`、`layout` `4639a57`、`locus` `51ecabf`、`headless` `c0b970a`）以及 `basis-v3` `Q-02`/`Q-03` 合并后对抗审计清单，执行 Wave 2 `fluxionlab/basis` 跨层统一、算法去重与双端原生宿主收口：正式接入 `fluxionlab/headless` 与最新 `layout`/`locus`，消除 `src/ui/virtual_list.mbt` 中重复手写的 Fenwick 变高树与最大宽度线段树、将 `src/ui_wire/codec.mbt` 中 550 余行手写 `@locus` 线协议解析器统一收敛至零分配 `@locus.validate_frame_view(BytesView)`、接入 `@layout.ShapedTextId::to_pool_index` 与 `@delta.Scoped*` 生命周期回调容器，同时一并闭环 `Q-02`/`Q-03` 独立审计捕获的全部原生宿主边界项（Android `StaticLayout` 自适应宽度水平对齐偏移、iOS CoreText 独立 `\r` 分段、双端图片解码尺寸预检与 Android `OutOfMemoryError`/`Bitmap.recycle()`/注销在途防护、`alpha == 0` `tint` 与 C11 `file:///` 编码对齐、打包脚本相对路径与隐藏资产过滤），保持 Phase 1 锁定路径零改动与三套黄金轨迹四端 100% 逐字节一致。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | basis-wave2-l2-scoped-and-host-unification | 无 | worktree | 阅读本文 Q-01 正文 |

### 各项共同约定

- **Phase 1 业务锁定红线**：
  - **严禁修改**任何 Phase 1 业务、协议或锁定校验脚本：`src/app/`、`src/button_native/`、`platforms/shared/{basis,canvas,editor,roundtrip,article_roundtrip,canvas_roundtrip,editor_roundtrip,windowed_roundtrip}.{h,c}`、`platforms/android/`、`platforms/ios/`、`scripts/check-jni.py`、`scripts/AndroidOwners.java`、`scripts/check-canvas.py`、`scripts/protocol_types.py`、`scripts/test-host-failures.sh`。
  - 既有的三套黄金轨迹（`spine_v1`、`list_editor_v1`、`nav_canvas_v1`）与 `src/pkg.generated.mbti`、`src/app/pkg.generated.mbti`、`src/ui/pkg.generated.mbti`（由 `python3 scripts/check-ui-facade.py` 强制守门）保持 **100% 向后兼容与逐字节精确一致**。
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:/Users/draco/.nvm/versions/node/v26.13.0/bin:$PATH"`；干净克隆复验时设置 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main HEADLESS_DIR=/Users/draco/Work/fluxionlab/headless/main bash scripts/ensure-deps.sh`。`.deps/{delta,layout,locus,headless}` 严格只读，且所有入库文档/脚本/源码中严禁出现本机私有绝对路径。
- **准入分类与价值判断（无人值守必填项）**：
  - **准入分类**：**A 类（已有外部判定器）**（`scripts/ci.sh` 全量 7/7 门禁——含三后端同构检查与测试、`check-ui-facade.py --self-test-mutations`、`check-ui-abi.py`、`check-ui-jni.py`、C11 往返、iOS Simulator XCTest、仓外独立多包 `test-external-app.sh`、嵌套故障注入 `test-host-failures.sh`——以及 GitHub Actions `ubuntu-latest`、`macos-latest`、`ubuntu-24.04` Android API 35 三平台 CI 客观判定）。
  - **价值判断**：彻底消除 L3 移动端与 L2 核心库之间的重复算法/协议验证代码，同时一次性关闭 `basis-v3` 独立复验发现的全部双端原生渲染、图片内存回收与外部打包细节问题，使 `fluxionlab/basis` 达到零已知 `P0`/`P1` 的生产就绪水准。

---

### Q-01：`basis-wave2-l2-scoped-and-host-unification`

#### 目标与范围

1. **四上游权威固定、CI `concurrency` 防积压与 `test-host-failures.sh` 嵌套隔离兼容**：
   - `moon.mod` 新增 `"fluxionlab/headless@0.1.0"`；`moon.work` 新增 `".deps/headless"`。
   - `.github/workflows/ci.yml`：
     - 新增顶层工作流 `concurrency` 配置（按工作流名与 `github.ref` 分组，且仅在非 `refs/heads/main` 分支上开启 `cancel-in-progress`，自动取消同一 PR 上被新推送取代的旧运行，避免占用 `macos-latest`）。
     - 更新 `upstream_main` 说明涵盖 `delta, layout, locus, and headless`，并将四只读上游固定到 Wave 1 权威提交：
       - `fluxionlab/delta`：`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`
       - `fluxionlab/layout`：`4639a577273d97fd9635fa73a875f631819d268f`
       - `fluxionlab/locus`：`51ecabf64e1aa16a222e028e22092f531191ebab`
       - `fluxionlab/headless`（新增检出至 `.deps/headless`）：`c0b970aba56d39059986fb3fc1bf9ca65e6ab001`
   - **锁定的 `scripts/test-host-failures.sh` 嵌套 fixture 零改动兼容（关键细节！）**：
     - 锁定的 `scripts/test-host-failures.sh:6-22` 会在 `$PWD/_build/negative.XXXXXX` 创建两层子目录并执行 `git init -q`，同时只导出 `DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"`（**不会**自动导出 `HEADLESS_DIR`，且在 GitHub Actions CI 上 `headless` 检出在父仓 `$ROOT_DIR/.deps/headless` 即 `$TARGET_ROOT/../../.deps/headless` 而非同级兄弟目录）！
     - 因此必须**同时**做好两处适配（严禁触碰 `scripts/test-host-failures.sh`）：
       1. `scripts/ensure-deps.sh`：底部新增 `link_dep "headless" "${HEADLESS_DIR:-}"`；并在 `link_dep` 的 `candidates` 候选列表前端增加：若 `DELTA_DIR` 非空则优先检查 `"$(dirname "$DELTA_DIR")/$name"`，同时在相对路径候选中加入 `"$TARGET_ROOT/../.deps/$name"` 与 `"$TARGET_ROOT/../../.deps/$name"`（解析物理路径 `pwd -P` 后同样满足非 `*/_build/*` 校验，完美命中父仓 `.deps/headless`）。
       2. `scripts/ci.sh`：在 `bash scripts/ensure-deps.sh "$ROOT_DIR"` 之后立即 `export HEADLESS_DIR="$(cd "$ROOT_DIR/.deps/headless" && pwd -P)"`，将 `[0/7]` 提示与末尾上游零污染检查循环扩展为 `for dep in delta layout locus headless`。
   - **外部多包打包桥接与 `Q-03` 两项 `P2` 加固（`[Q03-P2-A]` & `[Q03-P2-B]`）**：
     - `scripts/build-ui-root.sh`：① 在 `--external-mod` 桥接工作区构建逻辑中将 `for dep_name in ("delta", "layout", "locus"):` 扩展为 `("delta", "layout", "locus", "headless")`（并在 `--custom` 单文件自动导入表加入 `("@headless.", '"fluxionlab/headless"')`），使 `scripts/test-external-app.sh` 中的 `acme/field_notes` 无需在自身 `moon.mod` 声明 `fluxionlab/headless` 即可自动解析传递依赖；② 修复 **`[Q03-P2-A]`**：在 `cd "$(dirname "$0")/.."` 之前保存 `caller_pwd="$PWD"` 并定义 `resolve_path()`，对 `--custom`、`--external-mod` 与显式 `--out` 传入的相对路径按 `caller_pwd` 解析（默认 `out` 仍保持 `basis/_build/hosts/ui_custom`）。
     - `scripts/build-android-ui.sh` 与 `scripts/build-ios-ui.sh`：修复 **`[Q03-P2-B]`**：在 `--assets-dir` 遍历复制与 APK `zipfile` 资产核验中统一跳过隐藏/元数据路径（任一路径段以 `.` 开头如 `.DS_Store`/`.gitkeep`、目录段以 `_` 开头、`thumbs.db`/`picasa.ini`、`*~`，对齐 Android AAPT2 默认 `ignoreAssetsPattern`；显式 `--expect-asset` 仍强制校验存在且非空），并在 `scripts/test-external-app.sh` 资产目录中放入 `.gitkeep` / `.DS_Store` 实测双端构建零误报。

2. **L2 核心去重与 L0 作用域容器统一（`@headless` + `@locus.validate_frame_view` + `@layout.ShapedTextId::to_pool_index` + `@delta.Scoped*`）**：
   - **`src/ui/virtual_list.mbt` 去重至 `@headless`**：
     - 在 `src/ui/moon.pkg` 内部引入 `"fluxionlab/headless" @headless`（严禁将任何 `@headless` 类型暴露到 `src/ui/pkg.generated.mbti`，确保 `python3 scripts/check-ui-facade.py` 100% 通过）。
     - 删除 `src/ui/virtual_list.mbt` 中重复手写的 `FenwickIndex` BIT 数组算法与 `MaxWidthTree` 线段树数组算法，底层直接委托给 `@headless.FenwickSizes`（`@headless.FenwickHeights`）与 `@headless.SpanMaxTree::query_max`（注意保持 `update_ops`/`queries` 内部统计计数与 `index_at_offset` 窗口边界语义完全等价，并在消费 `ListPatch::Reorder` 时调用 `@headless.validate_reorder_info` 拦截越界/重叠排列补丁计入 `refused_batches`），确保 `spine_v1`、`list_editor_v1`、`nav_canvas_v1` 三套四端黄金轨迹 100% 逐字节零漂移（`exact_match=1`）。
   - **`src/ui_wire/codec.mbt` 550 行 `@locus` 校验器收敛至 `@locus.validate_frame_view(BytesView)`**：
     - 在 `src/ui_wire/moon.pkg` 引入 `"fluxionlab/locus" @locus`。
     - 删除 `src/ui_wire/codec.mbt` 中重复手写的 `check_locus_finite_rect`、`parse_locus_rect`、`parse_locus_corner_radii`、`parse_locus_rounded_rect`、`parse_locus_color`、`parse_locus_paint`、`parse_locus_stroke`、`parse_locus_vector_path` 及 `validate_locus_wire_v1` 内 17 个 opcode 逐字段手工解析分支（共约 550 行），改为薄封装 `@locus.validate_frame_view(bytes[start:start + wire_len])`，并严格保持 4 项既有协议契约：
       1. `if wire_len == 0 { return }` 空同步哨兵直通；
       2. 前置切片边界与 8 字节对齐校验（`wire_len < 24 || (wire_len & 7) != 0` 抛 `WireError::BadAlignment(wire_len)`，`start < 0 || wire_len > bytes.length() - start` 抛 `WireError::RecordTruncated(start)`）；
       3. 将 `@locus.WireError` 精确映射为 `@ui_wire.WireError`（注意 `LengthMismatch(header_bytes~, actual_bytes~)` 映射为 `WireError::LengthMismatch(expected=actual_bytes, actual=header_bytes)`，`RecordLengthMismatch(expected~, actual~, ..)` 映射为 `WireError::LengthMismatch(expected~, actual~)`，`UnalignedLength(n)` -> `BadAlignment(n)`，`TruncatedHeader`/`TruncatedPayload(offset~)` -> `RecordTruncated(start + offset)`，其余 -> `InvalidPayload(...)`）；
       4. 在 `@locus.validate_frame_view` 返回 `Ok(_)` 后，用 ~12 行零分配记录头步进扫描 `command_count` 条记录（`cursor = start + 24 + damage_count * 32`，每步 `cursor += rec_bytes`），对 `op == 16`（`DrawTextRun`）校验 `shaped_text = read_i32_le(bytes, cursor + 8)`：若 `shaped_text > 0 && !binary_search_i32(active_text_ids, shaped_text)` 则抛 `WireError::InvalidPayload("DrawTextRun shaped_text_id absent from active_text_ids")`；确保 `src/ui_wire/wire_test.mbt` 全部正向与负向变异单测 100% 通过。
   - **`@layout.ShapedTextId::to_pool_index` 与 `@delta.Scoped*` 落地**：
     - 在 `src/ui/` 中 `@layout.ShapedTextId` 与正 31 位共享文本池句柄交接处采用 `@layout.ShapedTextId::{from_pool_index, to_pool_index}` 权威接缝 API；在 `src/upstream_contract_test.mbt` 补充覆盖四上游（`@delta.Scoped*`、`@layout.ShapedTextId::to_pool_index`、`@locus.validate_frame_view`、`@headless.FenwickSizes`/`SpanMaxTree`）的跨仓契约单测。
     - 在 `src/ui/` 代表性视图作用域回调槽位（例如按钮点击、文本提交或图像加载/失败等绑定组件实例 `OwnerScope` 的回调槽位）采用 `@delta.ScopedAction` / `@delta.ScopedCallback` / `@delta.ScopedCell`，同时确保 `active_callback_slot_count()` 与 `UiApp::is_clean()` 在卸载与销毁后严格归零，并通过 200 轮跨页 Perceus RC 长稳测试。

3. **一次性闭环 `basis-v3` `Q-02` 独立审计捕获的全部 5 项原生宿主缺陷（`[Q02-P1-1..3]` & `[Q02-P2-1..2]`）**：
   - **`[Q02-P1-1]` 修复 Android `StaticLayout` 居中/右对齐在自适应宽度视图（`widthPx < layout.getWidth()`）及 Canvas `draw_text` 下的水平偏移错误**：
     - 在 `platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/BasisUIHost.java` 的 `ShapedTextEntry` 中保存 `onMeasure` 已算出的 `final float maxLineWidthPx`；
     - 在 `drawShapedText`（非 `centered` 按钮分支）移除仅 `widthPx > layoutW` 才修正 `dx` 的单向限制，统一按 `float alignW = Math.max((float) widthPx, entry.maxLineWidthPx); float deltaW = alignW - (float) layout.getWidth();` 计算 `TEXT_ALIGN_CENTER`（`dx = (float) Math.floor(deltaW * 0.5f)`）与 `TEXT_ALIGN_END`（`dx = deltaW`）偏移；在 `drawCanvasShapedText`（`canvas.scale(inv, inv)` 之后、`layout.draw(canvas)` 之前）执行一致的 `alignW` / `dx` 平移，并补充 `FlexStart` 容器内未写死宽度的居中/右对齐文本及 Canvas 文本对齐像素回读测试。
   - **`[Q02-P1-2]` 修复 iOS CoreText `splitHardNewlineSegments` 遗漏独立 `\r`（`U+000D`）**：
     - 在 `platforms/ios_ui/BasisUITextParagraph.m` 单码元硬换行判断中加入 `ch == '\r'`（与 `\n`、`0x2028`、`0x2029` 对齐），并在 `platforms/ios_ui/BasisUIHostTests.m` 硬换行用例中补充 `@"A\rB\r"`（期望 `3` 行）与 `@"\r"`（期望 `2` 行）在 `hasMaxWidth == NO` 与 `YES` 下的断言。
   - **`[Q02-P1-3]` 补齐双端图片解码尺寸预检（`16384` / `64 MiB`）与 Android `OutOfMemoryError` 防护、`Bitmap.recycle()` 及 `OP_UNREGISTER_IMAGE` 在途竞态防护**：
     - Android（`BasisUIHost.java` & `BasisUIViews.java`）：① 对 PNG 字节、`asset://`、`file:///` 先用 `BitmapFactory.Options.inJustDecodeBounds = true` 预检 `0 < outWidth, outHeight <= BasisUIGeometry.MAX_IMAGE_DIM (16384)` 且 `(long) outWidth * outHeight * 4L <= 67108864L`，并在全部 `BitmapFactory.decode*` 与 `decodeRgba8Bitmap` 外层捕获 `OutOfMemoryError` 安全降级触发 `BASIS_UI_UPLINK_IMAGE_FAILED`（绝不崩溃）；② `ImageNodeView` 区分私有位图（`loadedBitmapOwned = !source.startsWith("memory://")`）与注册表位图，在切源、`detachFromHost` 及 `mainHandler.post` 过期/销毁早退分支对私有 `Bitmap` 调用 `recycle()`；在 `OP_UNREGISTER_IMAGE`、同 ID `OP_REGISTER_IMAGE` 覆盖与 `clearRegisteredImages` 时先解除存活 `ImageNodeView` 对旧 `entry.bitmap` 的引用并 `invalidate()`，再 `recycle()` 旧位图，且在 `mainHandler.post` 挂载前校验 `!finalDecoded.isRecycled()` 及 `memory://` 当前注册表对象一致性。
     - iOS（`platforms/ios_ui/BasisUIHost.m`）：在调用 `CGImageSourceCreateImageAtIndex` 分配全量像素之前，先通过 `CGImageSourceCopyPropertiesAtIndex` 预检 `PixelWidth` / `PixelHeight` 不超过 `BASIS_UI_MAX_IMAGE_DIM` 且 `w * h * 4 <= 64 MiB`。
   - **`[Q02-P2-1]` 统一 iOS 与 Android `ImageView` 对 `alpha == 0` `tint` 的绘制语义**：
     - 将 `platforms/ios_ui/BasisUIViews.m` 中 `if (self.imageTintRGBA != 0U)` 改为 `if ((self.imageTintRGBA & 0xffU) != 0U)`，与 Android `(tintArgb >>> 24) != 0` 严格一致。
   - **`[Q02-P2-2]` 补齐 C11 宿主 `utf16_to_ascii_or_utf8_alloc` UTF-16 代理对转 4 字节 UTF-8 与 `file:///` `%XX` 百分号解码**：
     - 在 `platforms/shared/basis_ui_host.c` 合并合法高低代理对输出标准 4 字节 UTF-8（拒绝孤立代理项），并对 `file:///` 路径执行 `%XX` 解码与 `%00` 拒绝，与 iOS/Android 对齐并补充 C11 往返单测。

4. **开发者文档同步（零私有路径）**：
   - 同步更新 `README.mbt.md`、`docs/agent-project-profile.md` 与 `docs/mobile-architecture-overview.md`：补列第 4 只读上游 `fluxionlab/headless`（`HEADLESS_DIR` 与 `.deps/{delta,layout,locus,headless}`）、固定的四上游 SHA，以及 `@ui` / `@ui_wire` 对 `@headless`、`@locus.validate_frame_view`、`@layout.ShapedTextId::to_pool_index` 与 `@delta.Scoped*` 的真实分层复用说明。

#### 验收要求

1. 本机 `bash scripts/ci.sh` 全部 7/7 门禁（含三后端 `native`/`js`/`wasm-gc` 检查与测试、`check-ui-facade.py --self-test-mutations`、`check-ui-abi.py`、`check-ui-jni.py`、C11 往返、iOS Simulator XCTest、仓外多包 `test-external-app.sh` 与锁定嵌套故障注入 `test-host-failures.sh`）零警告一次通过；四个只读上游 `.deps/{delta,layout,locus,headless}` `git status --porcelain` 为空；Phase 1 锁定路径零改动，三套黄金轨迹四端 `exact_match=1`。
2. `src/ui/virtual_list.mbt` 与 `src/ui_wire/codec.mbt` 中近 700 行重复算法/协议校验代码已物理移除并委托至 `@headless` 与 `@locus.validate_frame_view`；`[Q02-P1-1..3]`、`[Q02-P2-1..2]`、`[Q03-P2-A..B]` 全部具有新增单测/宿主实测覆盖。
3. GitHub Actions PR 在 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35 模拟器）三平台全绿后合入 `main`。

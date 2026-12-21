# 验收记录：`web-preview-vertical-spine`

## 未闭合缺陷

无（首次立项评审 `d=0` 通过，尚未进入 `c=1` 实现验收）。

## 根因与范围

无（首次立项评审 `d=0` 通过，无活跃实现缺陷卡片）。

## 下一步要达成的结果

- **目标步**：`M-01.S1`（工具链两层回退、`gen-web-wrapper` 三模式只读包装、`serve-web` POSIX C11 HTTP+SSE 服务、`scripts/preview-web-ui.sh` 与 `scripts/test-web-ui.sh` 服务及构建切片验证）
- **要成立的不变量与输入范围**：
  1. **嵌套门禁工具回退定位（`R11`）**：当 `"$BASIS_ROOT/tools/basis_tool"` 不存在而 `"$BASIS_ROOT/../../tools/basis_tool"` 存在时（对齐 `scripts/test-host-failures.sh` 的 `_build/negative.XXXXXX` 两层临时目录），`scripts/basis-tool.sh` 能正确定位并运行 `basis_tool`。
  2. **三模式只读 `--target js` 桥接包装（`R1`, `R2`）**：`tools/basis_tool gen-web-wrapper` 覆盖 ① 默认内置演示根（支持 `selectRoot(0..6)` 全部 7 个根）、② `--custom <mbt-file> <fn-name>` 单文件根（强制 `0` 非注释 `ignore(` 与 `pub fn` 入口校验）、③ `--external-mod <ext-dir> --entry-pkg <pkg> --entry-fn <fn>` 仓外独立多包 `moon.mod` 工程（在 `$BASIS_ROOT` 之外 `chmod -R a-w` 只读多包树上验证，对 `basis/src/`、外部目录与四个 `.deps/*` 严格零写入）；生成的入口仅依赖 `src/ui/`、`src/ui_wire/` 与 `@layout.ShapedTextId::{from_pool_index, to_pool_index}` 公开接口，在 `--target js --release --deny-warn` 下零警告产出单一 JS bundle 并向 `globalThis` 暴露 `R2` 规定的全部桥接函数（含 `Uint8Array <-> Bytes` 无损双向通道、`requestAnimationFrame` 单帧唤醒合并及 `dispose` 严格洁净核验）。
  3. **零 `python3` / 零 `npm` 本地 HTTP+SSE 服务与 CLI（`R3`, `R4`）**：POSIX C11 桩全部位于 `tools/basis_tool/src/`（`platforms/web_ui/` 下严格零 `.c`/`.h`）；`tools/basis_tool serve-web` 与 `scripts/preview-web-ui.sh` 完整支持 `--external-mod`、`--entry-pkg`、`--entry-fn`、`--custom`、`--assets-dir`（缺省回退 `platforms/shared/assets`）、`--port`（含 `--port 0` 动态分配空闲端口并输出实际监听 URL）、`--watch`、`--open`、`--build-only`；在屏蔽 `python3` 与 `npm` 的受限 `PATH` 下 `scripts/preview-web-ui.sh` 正常退出 `0`。
  4. **资产路径安全与隐藏元数据拦截（`R4`）**：`/__assets/<rel_path>` 对 `..`、`.`、空段、前导 `/`、`\`、非法 `%` 编码及 `%00` 空字节统一拦截返回 HTTP `403`；对 `.` 开头隐藏段、`_` 开头目录段、大小写不敏感 `Thumbs.db`/`picasa.ini` 及 `*~` 备份文件（对齐 `scripts/build-ios-ui.sh:259-290`）统一拦截返回 HTTP `404`；合法相对路径资产返回 HTTP `200` 且字节一致。
  5. **`--watch` 增量重编与 SSE 诊断恢复闭环（`R4`, 参见账本 `N-01`）**：监听目标源码（含 `--custom` 原单文件同步重校验与多包工程可写副本）及 `--assets-dir` 文件指纹变化；重编成功时原子更新 JS bundle 并经 `/__events`（`text/event-stream`）推送 `reload`；注入语法错误重编失败时服务进程存活不退出，经 SSE 推送含错误文件与行号的 `build_error`（新连入 SSE 客户端同步收到当前错误态）；修复错误保存后自动重编并推送 `reload` 恢复。
- **判定标准与完成条件**：
  - `bash scripts/test-web-ui.sh` 自动化实测通过上述 `M-01` 进度量前 6 项（`m01_checks_remaining` 从 `7` 降至 `1`，仅余 `M-01.S2` 的 `platforms/web_ui/` 完整 DOM 宿主与交互项），且未知分支计数 `unknown == 0`。
  - Phase 1 锁定文件 `git diff` 为空，3 份公开 `.mbti` 零漂移（`python3 scripts/check-ui-facade.py` 通过），`platforms/web_ui/` 零 `.c`/`.h`，四个 `.deps/*` 零污染，入库文件零本机私有绝对路径。
  - 完成至少一次检查点提交，并在本文件末尾填写完整的「工作者提案」。
- **下一圈（`c=1`）可二元判定的预期与预计投入**：
  1. 工作者完成 `M-01.S1` 并留有检查点提交与「工作者提案」，`bash scripts/test-web-ui.sh` 实测通过 `M-01` 前 6 项构建/HTTP/SSE/资产安全拦截/受限 `PATH` 检查（进度量 `m01_checks_remaining` 实测为 `1`）。
  2. `python3 scripts/check-ui-facade.py`、受影响包 `moon check --deny-warn`、`platforms/web_ui/` 零 `.c`/`.h` 及四个 `.deps/*` 洁净检查全部通过。
  3. 预计投入：1 次工作者会话（约 10–18 分钟活动墙钟）+ 1 次验收者会话（约 3–6 分钟活动墙钟）。

## 门禁

- **当前应红（实现前基线缺失）**：
  - `bash scripts/test-web-ui.sh`
  - `bash scripts/preview-web-ui.sh --build-only`
- **本步完成应绿**：
  - `bash scripts/test-web-ui.sh`（覆盖并全绿通过 `M-01` 前 6 项切片判定）
  - `bash scripts/preview-web-ui.sh --build-only`
- **不得退化**：
  - `python3 scripts/check-ui-facade.py`
  - `moon check --deny-warn --target native ./src ./src/app ./src/ui_wire ./src/ui ./src/ui_demos ./src/ui_native`
  - `moon check --deny-warn --target js ./src ./src/app ./src/ui_wire ./src/ui ./src/ui_demos`
  - 四个只读上游 `.deps/{delta,layout,locus,headless}` `git status --porcelain` 为空

## 工作者提案

- **检查点提交**：`778a92f3b70e5bdabd970eedcae3273117ff80dd`（已推送至 `origin/web-preview-vertical-spine`，未开启 PR 以避免提前占用 `macos-latest` CI 槽位；`M-01` 状态保持 `开放`，待 `M-01.S2` 完成第 7 项后标 `待审`）。
- **本步做了什么**：
  1. **两层嵌套目录回退与源码内容指纹戳（`scripts/basis-tool.sh`, `R11`）**：在 `"$BASIS_ROOT/tools/basis_tool"` 不存在时自动向上回退定位 `"$BASIS_ROOT/../../tools/basis_tool"`（对齐 `scripts/test-host-failures.sh` `_build/negative.*` 两层临时夹具）；同时将增量重编判定从单纯 `find -newer` 升级为 POSIX `cksum` 源码内容指纹戳，消除 `mv orig file` / `git checkout` 回滚旧 `mtime` 时复用过期二进制的同类隐患。
  2. **三模式只读 `--target js` 桥接包装（`tools/basis_tool/src/web_preview.mbt` `gen-web-wrapper`, `R1`, `R2`, `D-01`）**：支持默认内置演示根（`selectRoot(0..6)` 全部 7 个根）、`--custom <mbt-file> <fn-name>` 单文件根（强制 `0` 非注释 `ignore(` 与 `pub fn` 入口校验并自动生成 `custom_root/moon.pkg`）与 `--external-mod <ext-dir> --entry-pkg <pkg> --entry-fn <fn>` 仓外独立多包 `moon.mod`/`moon.work` 工程（对 `basis/src/`、外部只读树与四个 `.deps/*` 严格零写入）；生成 `entry.mbt` 仅通过 `src/ui/`、`src/ui_wire/` 与 `@layout.ShapedTextId::{from_pool_index, to_pool_index}` 公开接口实现 `&@layout.TextMeasurer`，向 `globalThis` 及 `globalThis.__BASIS_UI_BRIDGE__` 暴露 `selectRoot`、`mount`、`flush`、`enqueueEvent`（支持非零 `byteOffset` `Uint8Array` 子视图零拷贝无损往返）、`canvasPointer`、`reconnect`（含 `keyboard_inset`、`font_scale` 扩展参数）、`dispose`（核验 `app.dispose && is_clean && is_strictly_clean` 及五大活跃计数全归零）与 `stat(0..28)`，并内置 `requestAnimationFrame` 单帧唤醒合并与 `dispose` 待决唤醒取消。
  3. **零 `python3` / 零 `npm` POSIX C11 HTTP+SSE 热重载服务与 CLI（`tools/basis_tool/src/web_server_stub.c`, `tools/basis_tool/src/web_preview.mbt` `serve-web`, `scripts/preview-web-ui.sh`, `platforms/web_ui/{index.html,styles.css,main.js}`, `R3`, `R4`, `D-02`, `R-03`, `N-01`）**：
     - 所有 POSIX C11 socket/`poll`/纳秒 `stat`/`fork`+`execvp` 代码均位于 `tools/basis_tool/src/web_server_stub.c`（`-std=c11 -Wall -Wextra -Werror` 零警告通过），`platforms/web_ui/` 下严格 `0` 个 `.c`/`.h` 文件。
     - 支持 `--port 0` 动态端口分配并输出实际 URL、`POLLOUT` 非阻塞完整流式传输多 MB JS bundle、静态外壳与 `--assets-dir`（缺省回退 `platforms/shared/assets`）挂载至 `/__assets/<rel_path>`。
     - `/__assets/<rel_path>` 严格 `%XX` 解码并拒绝非法 `%`、`%00`、控制字符、前导/尾随 `/`、空段、`\`、`.`、`..` 及逃逸软链接（统一返回 HTTP `403`），对齐 `scripts/build-ios-ui.sh:259-290` 过滤 `.` 开头隐藏段、`_` 开头目录段、大小写不敏感 `Thumbs.db`/`picasa.ini` 与 `*~` 备份文件（统一返回 HTTP `404`）。
     - `--watch` 模式采用跨平台纳秒 `stat`（`st_mtimespec`/`st_mtim`）+ 文件大小 + FNV-1a-64 内容哈希 + SplitMix64 顺序无关指纹（含 50ms 编辑器保存防抖），监听主包、外部 `moon.work` 兄弟包及 `--assets-dir` 变化；`--custom` 热改时先重跑 `0` 非注释 `ignore(` 校验与 `moon.pkg` 自动导入同步（落实评审账本 `N-01`）；构建成功原子切换内存 bundle 并广播 SSE `reload`，构建失败进程存活、保留上一可用 bundle、优先提取真实语法/类型错误文件与行号广播 SSE `build_error`（新连入客户端同步推送当前错误态），修复后自动广播 `reload` 恢复。
  4. **端到端验证切片与负向自检（`scripts/test-web-ui.sh`, `R10`）**：完整自动化验证 `M-01` 前 6 项检查（结构性派生 7 个内置根 + `--custom` + `$BASIS_ROOT` 外 `chmod -R a-w` 多包只读工程共 9 个桥接入口、动态端口静态服务、21 项 `403` 穿越/编码探针 + 12 项 `404` 元数据探针、`--watch` 源码/兄弟包/资产热重载与 `build_error` 存活恢复及 `--custom` `N-01` 校验、陷阱遮蔽与无 `python3`/`npm` 洁净 `PATH` 双模式验证），并完成两项负向变异先红后绿自检。
- **实际投入**：1 次工作者会话，约 25 分钟活动墙钟（`17:51`–`18:16`）。
- **对照预期的完成情况**：
  1. `M-01.S1` 前 6 项检查在 `bash scripts/test-web-ui.sh` 全部实测通过（`passed=6 failed=0 unknown=0 m01_checks_passed=6/7 m01_checks_remaining=1`），`bash scripts/preview-web-ui.sh --build-only` 零警告退出 `0`：**完成**。
  2. `python3 scripts/check-ui-facade.py`（含 `--self-test-mutations` 17 项负向变异）、`moon fmt --check`、`native`/`js`/`wasm-gc` `moon check --deny-warn`、Phase 1 锁定文件与 3 份公开 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、4 个 `.deps/*` 零污染、入库文件零私有绝对路径：**全部通过**。
- **进度量的本步值及来源**：`m01_checks_remaining = 1`（来源：`bash scripts/test-web-ui.sh` 实测输出 `m01_checks_passed=6/7 m01_checks_remaining=1`，证据见 `docs/web-preview-vertical-spine/evidence/cycle-1/m01_s1_verification.txt`；先红后绿负向变异自检证据见 `docs/web-preview-vertical-spine/evidence/cycle-1/m01_s1_negative_self_check.txt`）。
- **下一步提案及理由**：推进 `M-01.S2`——在 `platforms/web_ui/` 实现完整二进制协议编解码（`wire.js`）、离屏 Canvas 2D 测量与 `ShapedTextId` 阶段化边表（`text_measurer.js`）、Phase A/B/C 帧提交与基础容器/`Text`/`Button`/`CanvasView` 保底占位绝对定位+内描边+裁剪+命中穿透物化（`host.js`、`main.js`），并在 `scripts/test-web-ui.sh` 中补齐 `M-01` 第 7 项（内置 `showcase_card_root`、`--custom` 与 `chmod -R a-w` 仓外多包根的 DOM 几何、命中穿透、`Press`/`Pointer`、`rAF` 合并、`reconnect` 与 `dispose` 严格归零），使 `m01_checks_remaining` 归 `0` 并将 `M-01` 标为 `待审`。理由：`M-01.S1` 已彻底打通 `--target js` 桥接构建与 HTTP+SSE 热重载底座，剩余工作完全收敛于前端 ES Module 核心宿主物化。
- **复评或换量提案**：无（设计与进度量 `m01_checks_remaining(down)` 准确反映剩余工作）。
- **向主 agent 提过的问题及得到的回答**：无。

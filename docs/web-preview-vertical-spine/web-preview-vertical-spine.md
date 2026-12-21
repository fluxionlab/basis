```text
status: 已完成
design-round: 0/3
cycle: 8/7
current-milestone: M-04
milestones: 4/4
risks: 5/5
progress: m04_ci_platforms_remaining(down): 7, 1, 1, 0 || 4, 2, 1, 0 || 3, 0 || 4, 0
reentries: 0
next-step: 无（全部里程碑 M-01..M-04 已完成、全部风险 R-01..R-05 已退休，已于 origin/main 45f90a2 干净克隆终验通过，由主 agent 补充终态总结、提交终态记录落盘并执行队列接力）
```

# Web 实时预览宿主核心竖切主干（`web-preview-vertical-spine`）设计文档

## 1. 背景与基线

- **仓库与工作树基线**：本任务运行于隔离 worktree `/Users/draco/Work/fluxionlab/basis/web-preview-vertical-spine`（分支 `web-preview-vertical-spine`，基线提交 `6f549e857ae5c0d97c64eb28f2d52880798d3391`），初始工作树与四个只读上游（`delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`、`layout` `4639a577273d97fd9635fa73a875f631819d268f`、`locus` `51ecabf64e1aa16a222e028e22092f531191ebab`、`headless` `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`）全部洁净。工具链版本：`moon 0.1.20261207`、`moonc v1.0.0-rc2+ca74ebe6d`、本机 `Node.js v26.13.0`（三平台 CI 固定安装 Node 22+）。
- **既有同构与工具链事实**：
  1. `src/ui/`、`src/ui_wire/` 与 `src/ui_demos/` 均为零平台 FFI 的同构 MoonBit 包，基线 6 项同构与结构子门禁（`moon fmt --check`、`check-ui-facade.py` 正向与 17 项负向变异自测、`moon check --deny-warn --target js`、`test-moon.sh --target js`、`.deps/*` 洁净度）全部通过（见 `evidence/d0/e3_baseline_gates_and_slice_costs.txt`）。
  2. `tools/basis_tool` 为原生 MoonBit 可执行工具（`tools/basis_tool/src/fs_stub.c` 提供 POSIX 文件系统桩），已实现 `gen-external-wrapper` 等子命令；但 `scripts/basis-tool.sh:7` 当前固定写死 `TOOL_DIR="$BASIS_ROOT/tools/basis_tool"`，而锁定的 `scripts/test-host-failures.sh:6-19` 会在 `_build/negative.XXXXXX` 两层子目录仅复制 `scripts src platforms moon.mod moon.work README.mbt.md .gitignore`（不复制 `tools/`），若不补齐 `"$BASIS_ROOT/../../tools/basis_tool"` 回退定位会在嵌套门禁调用 `basis-tool.sh` 时失败。
  3. `scripts/check-native-hosts.sh:17-19` 扫描 `src/` 与 `platforms/` 下全部 `*.c` / `*.h`，因此 `platforms/web_ui/` 只能存放纯前端静态资产（HTML/CSS/ES Module JS），POSIX C11 socket/stat/process 桩必须放在 `tools/basis_tool/src/`。
  4. 立项最小验证实验 `E1`（`evidence/d0/e1_moon_js_ffi_and_readonly_ext.txt`）证实：在只读外部多包工程（`chmod -R a-w`）与 `basis` 之外创建 `preferred_target = "js"` 的薄包装模块 `basis_bridge/web_entry`（`supported_targets = "js"`, `pkgtype(kind: "executable")`），使用 `extern "js"` 与 `@layout.ShapedTextId::{from_pool_index, to_pool_index}` 对接宿主回调，可以 `--deny-warn` 零警告产出单一自包含 JS bundle（冷编译 `622–730ms`，无变更增量 `46ms`），全部 7 个内置演示根与仓外多包根完成 `mount -> flush -> reconnect -> dispose` 后均 `clean=1`。
  5. 立项最小验证实验 `E2`（`evidence/d0/e2_posix_c11_socket_and_node_probe.txt`）证实：便携 POSIX C11 `socket`/`poll` 桩在 `-std=c11 -Wall -Wextra -Werror` 下绑定 `127.0.0.1:0`（`getsockname` 获取空闲端口），在关闭短连接前排空 `\r\n\r\n` 请求头即可零 `ECONNRESET`/`SIGPIPE` 并发服务静态 HTTP、`403`/`404` 资产拦截与 `/__events` SSE `reload`/`build_error` 推送（中位延迟 `1.50ms`）。

## 2. 目标与完成定义

| 目标 / 编号要求 | 确立方式 |
|---|---|
| **核心目标 1** & **R1, R2, R3, R4**：只读 `--target js` 桥接包装（`gen-web-wrapper` 三模式）与零 Python / 零 `npm` 本地 HTTP+SSE 热重载服务（`serve-web` & `scripts/preview-web-ui.sh`） | 由契约 `C-01`（`bash scripts/test-web-ui.sh` 中的三模式构建、`chmod -R a-w` 只读外部多包模块零写入、`--port 0` HTTP 服务、`/__assets/` 路径穿越/元数据拦截、`--watch` 增量重编 SSE `reload` / `build_error` 存活与修复恢复、屏蔽 `python3`/`npm` 的受限 `PATH` 运行断言）确立。 |
| **核心目标 2** & **R2, R5, R6, R7, R8, R9, R10**：浏览器 Canvas 2D 字体测量、`ShapedTextId` 边表、13 类核心 `ViewKind` 绝对定位 DOM 物化（+ `CanvasView` 保底占位）与双向事件闭环 | 由契约 `C-02`（`bash scripts/test-web-ui.sh` 加载真实 `--target js` bundle 与 `platforms/web_ui/` 生产 ES Module，在 `showcase_card_root`、`list_editor_scale_50k_root`、`media_forms_root`、`modal_sheet_interactive_root` 及仓外多包工程上逐项核验 14 个 `ViewKind` 人口覆盖、几何/内描边/裁剪、命中穿透、文本硬换行/中日英折行/省略号、图片 `asset://`/`memory://` 异步回填与 `SRC_IN` 着色及 URL 释放、50k 虚拟列表零回声滚动、输入框版本/IME 栅栏/回车提交/失焦 `blur()`、三大导航弹层事务与两级隔离、`requestAnimationFrame` 单帧合并及 `dispose()` 严格归零）确立。 |
| **核心目标 3** & **R10, R11**：全仓既有门禁零回归、锁定文件与门面零污染、嵌套门禁兼容及三平台 CI 全绿合入 `main` | 由契约 `C-03`（`bash scripts/ci.sh` 全量 7/7 阶段、锁定路径 `git diff` 为空、3 个公开 `.mbti` 零漂移、入库文件零私有绝对路径扫描、4 个 `.deps/*` 零污染、GitHub Actions `ubuntu-latest` / `macos-latest` / `ubuntu-24.04` 三平台 PR 检查全绿并 `--merge` 合入 `origin/main` 及干净克隆复验）确立。 |

**完成定义**：契约 `C-01`、`C-02`、`C-03` 全部通过（`failed == 0 && unknown == 0`），风险 `R-01..R-05` 全部 `已退休`，里程碑 `M-01..M-04` 全部经独立验收标为 `已完成`。本设计对 Task 全部编号要求零取舍、零放宽。

## 3. 决定登记

- **`D-01`（只读临时 `--target js` 桥接包装工作区与 `globalThis` 二进制接口）**：
  - **结论**：`tools/basis_tool gen-web-wrapper` 在 `_build` / 临时目录生成独立 `basis_bridge/web_entry` 模块（`preferred_target = "js"`，`src/entry/moon.pkg` 设 `supported_targets = "js"` 与 `pkgtype(kind: "executable")`），按三种模式只读构建 `moon.work`：① 默认内置模式导入 `fluxionlab/basis/ui_demos` 并支持 `selectRoot(0..6)`；② `--custom <mbt-file> <fn-name>` 模式先经 `validate-custom-root` 校验 `0` 非注释 `ignore(` 与 `pub fn`，在临时包装模块内生成 `src/custom_root/` 子包（不复制或修改 `basis/src/`）；③ `--external-mod <ext-dir> --entry-pkg <pkg> --entry-fn <fn>` 模式解析外部 `moon.mod` / `moon.work` 并与 `basis` 及四只读上游组合 `moon.work`（对外部目录零写入）。生成的 `entry.mbt` 仅通过 `src/ui/`、`src/ui_wire/` 与 `@layout.ShapedTextId::{from_pool_index, to_pool_index}` 公开接口实现 `&@layout.TextMeasurer`，通过 `extern "js"` 调用 `globalThis.__BASIS_WEB_HOST__`（`shape`、`metric`、`lineCount`、`retire`、`submit`、`requestFrame`、`unregisterWake`），并向 `globalThis`（及 `globalThis.__BASIS_UI_BRIDGE__`）暴露 `selectRoot`、`mount`、`flush`、`enqueueEvent`（`Uint8Array <-> Bytes` 无损转换）、`canvasPointer`、`reconnect`（含 `keyboard_inset`、`font_scale`）、`dispose`（核验 `is_clean() && is_strictly_clean()` 及五大活跃计数全为 `0`）与 `stat(0..28)`。
  - **理由**：对 `basis/src/`、外部只读仓库与 `.deps/*` 严格零写入，直接产出单一自包含 JS 文件，无需任何 `npm` 打包器。
  - **证据位置**：`evidence/d0/e1_moon_js_ffi_and_readonly_ext.txt`、`tools/basis_tool/src/ui_root.mbt:267-425`、`src/ui_native/entry.mbt:131-416`。
  - **被否的替代方案**：① 在 `src/` 下新增 `src/ui_web/` 包（违反共同约定「不得向 `src/` 新增污染门面的宿主专用包」）；② `--custom` 模式整棵复制 `basis/src/`（增加磁盘 I/O 且不利于 `--watch` 直接监听原单文件）。
  - **若错了的返工后果**：需跨里程碑重改 `tools/basis_tool` 参数协议、`preview-web-ui.sh` 与前端入口接线。

- **`D-02`（`tools/basis_tool serve-web` 单进程 POSIX C11 `poll` HTTP+SSE 服务与两层嵌套工具定位）**：
  - **结论**：① 在 `scripts/basis-tool.sh` 中当 `"$BASIS_ROOT/tools/basis_tool"` 不存在时自动向上回退检查 `"$BASIS_ROOT/../../tools/basis_tool"`；② 所有 POSIX C11 socket/stat/process 代码统一放在 `tools/basis_tool/src/`（新增 C11 桩编入 `moon.pkg` `"native-stub"`，`platforms/web_ui/` 下严格零 `.c`/`.h`）：使用非阻塞/轮询 `127.0.0.1` TCP socket + `poll()` 单进程并发处理静态 HTTP 请求（关闭连接前读取至 `\r\n\r\n` 避免 TCP `RST`，忽略 `SIGPIPE`）与多客户端 `/__events`（`text/event-stream`）长连接，支持 `--port 0` 自动分配端口并打印实际 URL；③ `/__assets/<rel_path>` 执行严格 `%XX` 解码（拒绝非法 `%` 与 `%00`）与路径校验（含前导 `/`、`\`、空段、`.`、`..` 统一返回 `403`；对齐 `scripts/build-ios-ui.sh:259-290` 拒绝 `.` 开头隐藏段、`_` 开头目录段、大小写不敏感 `Thumbs.db`/`picasa.ini` 及 `*~` 备份文件，返回 `404`）；④ `--watch` 轮询目标源码与资产目录文件指纹（结合时间戳、大小与内容哈希防同秒漏检，带保存防抖），使用 `fork`+`execvp`（不经 shell 拼接）运行增量 `moon build --target js --release --deny-warn`：成功时原子切换最新 JS bundle 并广播 SSE `reload`；失败时服务不退出、保留上一可用 bundle，提取编译器诊断文件与行列号广播 SSE `build_error`（新客户端连入时同步推送当前错误态），修复后自动广播 `reload` 恢复。
  - **理由**：彻底满足零 `python3` / 零 `npm` 预览运行约束，同时保证 `scripts/test-host-failures.sh` 与 `scripts/check-native-hosts.sh` 100% 兼容。
  - **证据位置**：`evidence/d0/e2_posix_c11_socket_and_node_probe.txt`、`scripts/build-ios-ui.sh:259-290`、`scripts/check-native-hosts.sh:17-20`、`scripts/test-host-failures.sh:6-19`。
  - **被否的替代方案**：① 用 `python3` 或 `node` 脚本做预览 HTTP 服务器（违反零 `python3` 纪律及 `tools/basis_tool serve-web` 架构要求）；② 在 `platforms/web_ui/` 放 C 代码（干扰 `check-native-hosts.sh`）。
  - **若错了的返工后果**：重写 `serve-web` 网络循环与 `preview-web-ui.sh`。

- **`D-03`（零打包原生 ES Module 前端拆分、Canvas 2D 真实排版测量与 `ShapedTextId` 阶段化边表）**：
  - **结论**：`platforms/web_ui/` 以纯原生 ES Module 组织（`index.html`、`styles.css`、`wire.js`、`text_measurer.js`、`host.js`、`main.js`）。`text_measurer.js` 使用离屏 Canvas 2D `measureText`（字体栈 `-apple-system, BlinkMacSystemFont, "SF Pro Text", "Hiragino Sans", "PingFang SC", Roboto, sans-serif`），先按 `\r\n`、`\n`、`\r`、`U+2028`、`U+2029` 硬换行切分（保留末尾空行，如 `"A\nB\n"` -> 3 段），再以 `Intl.Segmenter`（带字符簇回退）按 `max_width` 折行（超窄宽度至少前进一个完整字素簇，绝不劈开 UTF-16 代理对）、按 `max_lines` 截断并合成 `…` 省略号；`ShapedTextId` 边表维护 `{ layoutHeld, candidateHeld, viewHeld, fontSize, fontWeight, textAlign, maxLines, ellipsis, lines, width, height, firstBaseline, lastBaseline }`，在 `submit` 帧事务中严格执行 Phase A `stageCandidate` -> Phase B 头部/拒帧校验 -> Phase C 先 `viewAcquire` 新 ID 再 `viewRetire` 旧 ID，全部持有归零时物理删除边表项；`UiApp::set_wake_handler` 对接 `requestAnimationFrame` 单帧合并标志，使同一帧内多次 `request_frame()` 只触发 `1` 次 `flush`。
  - **理由**：保证测量与 DOM 渲染行表同源，根绝 `A -> B -> A` 提前释放，并为 Q-02 截断体检与 Q-03 `CanvasView` `DrawTextRun` 提供直接复用的塑形边表。
  - **证据位置**：`platforms/ios_ui/BasisUITextParagraph.m:42-453`、`platforms/ios_ui/BasisUIHost.m:429-458, 963-1260`。
  - **被否的替代方案**：不保存塑形行表而直接交由浏览器 CSS 自动折行（浏览器折行与 Canvas 2D 测量宽度存在像素级边界差异，且无法支撑 Q-03 画布共享文本绘制）。
  - **若错了的返工后果**：重做文本测量池与下行帧提交流水线。

- **`D-04`（绝对定位同源几何、`inset` 内描边零原点偏移、命中穿透与图片 `SRC_IN` 着色）**：
  - **结论**：① 全部视图节点按 `SetLayoutFrame` 的 `WireRect(x, y, width, height)` 以 `position: absolute; left; top; width; height; box-sizing: border-box;` 定位，严禁使用 CSS Flexbox/Grid 重新排版；边框使用 `box-shadow: inset 0 0 0 <border_width>px <rgba>` 实现内描边（避免 CSS `border` 使子绝定位元素 `padding-box` 原点 `(0,0)` 偏移 `border_width`），容器仅在 `clips_to_bounds == true` 时设 `overflow: hidden`；`CanvasView` 在 Q-01 物化为同尺寸占位节点并精确维护 `SetCanvasFrame.active_text_ids` 持有计数保底不报错。② 命中穿透：非交互容器默认 `pointer-events: none`，仅 `Button`、`TextField`、`MultilineTextField`、`ScrollView`、打开态 `BottomSheet`/`ModalDialog`、`NavigationStack` 左缘手势条及 `box_style.pointer_events == true` 的节点自身恢复 `pointer-events: auto`，完整发射 `Press` 与局部逻辑坐标 `PointerDown`/`PointerUp`/`PointerCancel`。③ 图片：`asset://<rel>` 校验安全路径后映射 `/__assets/<rel>`；`RegisterImage`（`Png` 与 `Rgba8`）生成内存 `Blob`/离屏 Canvas URL 并在 `UnregisterImage` / 同 ID 覆盖 / `full_sync` / `dispose` 时及时 `revokeObjectURL`；`http://`、`https://` 或非法源零外网请求异步上发 `ImageFailed(request_id)`；解码成功后核对 `(hostGen, viewId, requestId, source)` 一致再上发 `ImageLoaded(request_id, w, h)`；`tint_rgba` 的 `alpha != 0` 时用 `<canvas>` `globalCompositeOperation = "source-in"` 着色呈现（未加载成功不画纯色块）。
  - **理由**：严格对齐 UIKit `CALayer` 几何、`BasisUINodeView hitTest:` 与 `BasisUIImageView` 着色契约。
  - **证据位置**：`platforms/ios_ui/BasisUIViews.m:151-235, 385-468`、`platforms/ios_ui/BasisUIHost.m:652-756`。
  - **被否的替代方案**：① 使用 CSS `border`（导致所有子节点相对父框偏移 `border_width`）；② 容器默认 `pointer-events: auto`（透明叠层吞掉底层按钮点击）。
  - **若错了的返工后果**：所有带边框容器与叠层卡片布局/点击错误，需返工 `host.js` 全部节点样式与事件绑定。

- **`D-05`（`ScrollView` 异步回声抑制栅栏与 `TextField` 版本/IME 组合保护及失焦收起）**：
  - **结论**：① `ScrollView` 外层按 `horizontal_enabled`/`vertical_enabled` 控制滚动轴，内层 `contentContainer` 设为 `(content_width, content_height)`；当 `SetScrollProps` 带 `apply_offset_correction == true` 程序化设置 `scrollLeft`/`scrollTop` 时，登记期望修正坐标抑制栅栏，拦截同步及随后异步到达的回声 `scroll` 事件（不上发 `ScrollChanged`），仅真实用户滚动上发 `ScrollChanged` 并在拖拽滚动时主动收起当前聚焦输入框。② `TextField` / `MultilineTextField` 维护递增 `localVersion` 与 `compositionstart`/`compositionend` `isComposing` 标志：下行 `SetTextInputProps` 仅在 `isFullSync || (basis_version >= localVersion && !isComposing)` 时更新文本与选区，否则忽略旧回写；单行回车（非组合态）先同步脏快照再发 `TextInputSubmit`；点击非输入/非按钮空白区、拖拽滚动、收到下行 `focused == false` 或进入 `a11yIsolated` 子树时主动 `blur()`。
  - **理由**：浏览器 `scrollTop` 赋值触发异步 `scroll` 事件，必须用跨微任务/帧的修正坐标栅栏消除 50k `VirtualList` 回声死循环，并用版本+IME 双栅栏防止打字吞字与光标跳变。
  - **证据位置**：`platforms/ios_ui/BasisUIViews.m:657-766, 1128-1310`、`platforms/ios_ui/BasisUIHost.m:533-586`。
  - **被否的替代方案**：仅用同步布尔变量包裹 `el.scrollTop = y`（拦不住浏览器异步派发的 `scroll` 事件）。
  - **若错了的返工后果**：`list_editor_scale_50k_root` 发生无限滚动回声或中日文 IME 输入损坏。

- **`D-06`（三大导航与弹层手势事务及 `ModalDialog > BottomSheet > 普通兄弟` 两级隔离）**：
  - **结论**：对齐 `BasisUISyncParentBottomSheetIsolation` 与 `src/ui/navigation.mbt`：① `NavigationStack` 隔离非 `active_page_view_id` 子页，支持左边缘右滑手势发送 `NavTransaction`（`Start -> Progress -> Commit/Cancel`）与 `translateX` 反馈；② `BottomSheet` 仅在 `sheet_open` 时激活，隐藏非 `active_page_view_id` 下层子页但保留其 DOM 与状态，支持遮罩空白区点击或向下拖拽手势发送 `NavTransaction`（`Start -> Progress -> Commit/Cancel`）与 `translateY` 反馈；③ `ModalDialog` 在 `active_page_view_id > 0` 时打开，背景点击由 `@ui` 内部挂载的 `Box` backdrop 节点按 `dismissible` 处理，`Escape` 键在可关闭时触发 `NavTransaction` `Start -> Commit`；④ 同一父容器下严格执行 `ModalDialog > BottomSheet > 普通兄弟` 两级隔离（被隔离节点同步设置 `a11yIsolated = true`、DOM `inert`、`aria-hidden="true"`、`pointer-events: none` 并释放内部输入框焦点；关闭弹层且 `restore_focus` 置位时按优先级恢复焦点）。
  - **理由**：与 `@ui` 核心状态机和 iOS/Android 宿主保持完全一致的两级模态语义。
  - **证据位置**：`src/ui/navigation.mbt:247-340, 820-915`、`platforms/ios_ui/BasisUIViews.m:2145-2639`、`src/ui_demos/modal_sheet_demo.mbt:19-250`。
  - **被否的替代方案**：在宿主层给 `ModalDialog` 硬编码无条件点击背景关闭（会违反 `dismissible=false` 锁定弹窗契约）。
  - **若错了的返工后果**：多层弹层交互穿透或 `modal_sheet_interactive_root` 验收失败。

- **`D-07`（Node 22+ 生产 ES Module 直载确定性自动化与可选真实无头浏览器烟测）**：
  - **结论**：`scripts/test-web-ui.sh` 使用开发机与三平台 CI 均已安装的 Node 22+ 直接 `import` `platforms/web_ui/` 的生产 ES Module（`wire.js`、`text_measurer.js`、`host.js`、`main.js`）及 `preview-web-ui.sh` 产出的真实 JS bundle，结合确定性 DOM + Canvas 2D 宿主仿真桩与真实 HTTP/SSE 网络客户端执行全部契约断言；若当前环境存在可用无头 Chrome/Chromium，附加运行一次真实无头浏览器页面挂载烟测（无图形 Linux CI 不依赖外部浏览器即可 100% 执行全部核心判定）。
  - **理由**：零 `npm` 依赖、三平台 CI 100% 可运行，且直接驱动生产前端模块避免测试替身漂移。
  - **证据位置**：`.github/workflows/ci.yml:68-75`、`evidence/d0/e1_moon_js_ffi_and_readonly_ext.txt`。
  - **被否的替代方案**：依赖 Playwright/Puppeteer（违反零 `npm` 约束且破坏 CI 可移植性）。
  - **若错了的返工后果**：CI 无法无头执行 Web 宿主验收或测试未覆盖真实前端代码。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与预先决定的分支 | 状态 |
|---|---|---|---|---|
| `R-01` | MoonBit `1.0.0-rc2` `--target js` 临时包装模块能否在不写入 `chmod -R a-w` 外部多包仓与 `basis/src/` 的前提下 `--deny-warn` 编译并与 Node/浏览器完成 `Uint8Array <-> Bytes` 二进制往返 | `D-01` | 立项期义务：已在 `d=0` 用最小实验 `E1`（`evidence/d0/e1_moon_js_ffi_and_readonly_ext.txt`）实测 7 个内置根 + 只读外部多包根验证通过（确认 `ShapedTextId::from_pool_index` 直接返回 `ShapedTextId` 及 `Bytes::make(0, b'\x00')` 零警告写法）。 | 已退休 |
| `R-02` | `tools/basis_tool` 的便携 POSIX C11 `socket`/`poll` 桩能否在 `-std=c11 -Wall -Wextra -Werror` 下绑定 `127.0.0.1:0` 并零 `ECONNRESET`/`SIGPIPE` 并发服务静态 HTTP 与 `/__events` SSE | `D-02` | 立项期义务：已在 `d=0` 用最小实验 `E2`（`evidence/d0/e2_posix_c11_socket_and_node_probe.txt`）实测验证通过（确认短连接关闭前读取至 `\r\n\r\n` 即可消除 TCP `RST`）。 | 已退休 |
| `R-03` | macOS 与 Linux（glibc）在 POSIX `stat` 纳秒时间戳字段（`st_mtimespec` vs `st_mtim`）、子进程回收及 `_build/negative.*` 两层目录回退调用 `basis-tool.sh` 上的兼容性 | `D-02` | 已在 `M-01` 中以 `#if defined(__APPLE__)` / `#else` 封装纳秒 `stat` 并叠加文件大小与 FNV-1a 内容哈希四元组指纹、以 `-std=c11 -Wall -Wextra -Werror` 严格校验且在干净克隆实测两层 `_build/negative.*` 回退与热重编通过（`M-04` `ubuntu-latest` CI 将作跨平台终验）。 | 已退休 |
| `R-04` | 浏览器异步 `scroll` 事件与 50,000 行 `VirtualList` `apply_offset_correction` 连续修正交错，以及异步图片解码在快速换图/`reconnect`/`dispose` 后的过期回调竞态 | `D-04`, `D-05` | 已在 `M-02`（`c=6` 干净克隆与真实 Headless Chrome CDP）退休：以实际提交坐标布防的异步回声抑制栅栏（含双轴取整/钳位）、带受管生命周期与 `pendingTimers===0` 检验的 `ScrollView` 用户手势状态机，以及 `(hostGen, viewId, requestId, source)` 过期图片回调校验全部验证通过。 | 已退休 |
| `R-05` | `ModalDialog > BottomSheet > 普通兄弟` 多层叠加切换与输入框处于 IME 组合态时被弹层隔离/恢复焦点的状态闭合 | `D-05`, `D-06` | 已在 `M-03`（`c=7` 干净克隆与真实 Headless Chrome CDP `Input.imeSetComposition`）退休：单源 `resetTextInputComposition` 在子树进入 `a11yIsolated` 时先复位 `isComposing`/`markedStart`/`markedEnd`、帧尾发射干净非组合态快照、保存选区并 `blur()`，`Button` `mousedown` 阻断抢焦，关闭后按两级优先级恢复焦点且不锁死下行写入与 `Enter` 提交。 | 已退休 |

## 5. 验收契约

### `C-01`：只读 `--target js` 桥接包装与零 Python / 零 `npm` 本地 HTTP+SSE 热重载契约（对应核心目标 1）

- **适用条件、应有结果与结束依据**：适用于 `tools/basis_tool`（`gen-web-wrapper`、`serve-web`）与 `scripts/preview-web-ui.sh`。覆盖内置根（`selectRoot(0..6)`）、`--custom` 单文件根与 `$BASIS_ROOT` 外 `chmod -R a-w` 只读多包工程三种模式；`--build-only` 与 `serve-web --port 0 --watch` 静态服务、资产安全拦截、增量重编 SSE `reload`、语法错误 SSE `build_error` 进程存活及修复后自动恢复 `reload`、受限无 `python3`/`npm` `PATH` 运行全部通过且外部只读树零写入时结束。
- **人口的权威来源**：① `src/ui_native/entry.mbt` 中 `select_root` 的全部 7 个内置根枚举值（`0..6`）+ `docs/ui-v2/custom_root_template.mbt` 单文件根 + 仓外独立多包 `moon.mod` 工程（共 9 个桥接入口成员）；② `scripts/build-ios-ui.sh` 定义的资产路径安全/元数据过滤规则全集（合法相对路径、`..`/`%00`/`\`/前导 `/` 路径穿越、`.` 隐藏段/`_` 目录段/`Thumbs.db`/`picasa.ini`/`*~` 元数据）与 `--watch` 热重编状态机（初始连接、源码修改 `reload`、编译报错 `build_error`、修复恢复 `reload`）。
- **信任基**：`moonc v1.0.0-rc2+ca74ebe6d` `--target js` 编译器语义、POSIX socket/`poll`/`stat`/`fork`/`execvp` 标准语义、Node 22+ `http` 客户端与 OS 只读文件权限（`chmod -R a-w`）。
- **未知即失败**：任一模式构建未产出预期 bundle、任一资产探针返回未归类 HTTP 状态码或 SSE 收到未识别事件均记 `unknown > 0` 并令 `scripts/test-web-ui.sh` 非零退出。
- **残余容忍**：`0`。
- **资格化方式**：正向运行全部 9 个入口与热重载恢复链路通过；负向对照验证 ① `/__assets/../moon.mod`、`/__assets/a%00.png`、`/__assets/a\b.png` 被 `403` 拒绝且 `.DS_Store`/`_drafts/x.png`/`Thumbs.db`/`picasa.ini`/`badge.png~` 被 `404` 拒绝；② 注入非法 MoonBit 语法触发 `build_error`（含文件名与行号）而非静默跳过或服务退出；③ 在屏蔽 `python3`/`npm` 的 `PATH` 下 `preview-web-ui.sh` 仍成功运行。
- **一次真实切片上的运行（`d=0`）**：① 基线仓库交付物检查（`evidence/d0/e3_baseline_gates_and_slice_costs.txt`）：7 项交付物检查 `passed=0, failed=7, unknown=0`（预期先红）；② 真实 `--target js` 构建与 POSIX C11 HTTP/SSE 切片（`evidence/d0/e1_moon_js_ffi_and_readonly_ext.txt`、`evidence/d0/e2_posix_c11_socket_and_node_probe.txt`）：实际处理 8 个根桥接样本 + 7 个 HTTP/SSE 探针样本（共 15 个成员，`passed=15, failed=0, unknown=0`）；冷构建 `622–730ms`、增量构建 `46ms`、HTTP/SSE 探针样本 `[0.47, 0.64, 1.02, 1.50, 3.09, 3.27, 4.14] ms`（7 样本中位单位成本 `1.50ms`/探针）。

### `C-02`：Canvas 2D 排版测量、`ShapedTextId` 边表与 13 类核心 `ViewKind` DOM 物化及双向交互契约（对应核心目标 2）

- **适用条件、应有结果与结束依据**：适用于 `platforms/web_ui/` 全部前端模块与生成 JS 桥接包。覆盖 13 类核心 `ViewKind` 完整物化与双向交互 + `CanvasView` 保底占位及池引用维护、离屏 Canvas 2D 字体测量与 `ShapedTextId` 零泄漏、`requestAnimationFrame` 单帧合并唤醒、`reconnect` 与 `dispose` 严格归零；全部内置代表性演示根与仓外多包工程断言全绿且活跃资源归零时结束。
- **人口的权威来源**：`src/ui_wire/pkg.generated.mbti` 中 `pub(all) enum ViewKind` 的全部 14 个变体（`Column`、`Row`、`Stack`、`Box`、`Text`、`Button`、`Image`、`ScrollView`、`TextField`、`MultilineTextField`、`NavigationStack`、`BottomSheet`、`CanvasView`［Q-01 保底占位］、`ModalDialog`）及 `pub(all) enum DownlinkOp` 的全部 17 个变体（由 `scripts/test-web-ui.sh` 直接解析 `src/ui_wire/pkg.generated.mbti` 校验 14 类 `ViewKind` 人口覆盖，不靠手写清单）。
- **信任基**：`src/ui_wire/` 与 `src/ui/` 既有三后端单测、HTML5 DOM / Canvas 2D 标准规范及 Node 22+ 运行时。
- **未知即失败**：`platforms/web_ui/` 遇到未识别的 `ViewKind` 或 `DownlinkOp` 立即拒帧返回 `0`；`scripts/test-web-ui.sh` 从 `src/ui_wire/pkg.generated.mbti` 提取的 `ViewKind` 成员若有任何未归类或未验证项即判 `unknown > 0` 并失败。
- **残余容忍**：`0`。
- **资格化方式**：正向在 `showcase_card_root`、`list_editor_scale_50k_root`、`media_forms_root`、`modal_sheet_interactive_root` 与仓外多包根上全部通过；负向对照验证 ① 非交互 `Stack` 盖层不拦截底层 `Button` 点击；② `SetScrollProps(apply_offset_correction=true)` 触发异步 `scroll` 时 `0` 回声上发；③ `basis_version < localVersion` 与 `isComposing=true` 期间拒绝下行旧文本覆盖；④ `ModalDialog(dismissible=false)` 背景点击不关闭且阻断下层打开态 `BottomSheet` 与底层按钮；⑤ `https://` 图片源触发 `ImageFailed` 且零网络请求。
- **一次真实切片上的运行（`d=0`）**：① 基线仓库 `platforms/web_ui/` 检查（`evidence/d0/e3_baseline_gates_and_slice_costs.txt`）：14 个 `ViewKind` `passed=0, failed=14, unknown=0`（预期先红）；② 真实 `--target js` 桥接运行切片（`evidence/d0/e1_moon_js_ffi_and_readonly_ext.txt`）：实际处理 8 个根（`select_root(0..6)` + 仓外多包根），`passed=8, failed=0, unknown=0`，单根 `mount+flush+reconnect+dispose` 耗时样本 `[2.33, 9.97, 10.44, 17.20, 21.82, 24.46, 98.04, 110.13] ms`（8 样本中位单位成本 `19.51ms`/根）。

### `C-03`：全仓门禁零回归、门面/锁定红线零污染与三平台 CI 合入契约（对应核心目标 3）

- **适用条件、应有结果与结束依据**：适用于本任务相对 `main` 的全部仓库变更与最终 PR 合入状态。要求本机 7/7 `bash scripts/ci.sh` 零警告通过、Phase 1 锁定文件与 3 个公开 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、入库文件零私有绝对路径、4 个 `.deps/*` 零污染，且 PR 在 `ubuntu-latest`、`macos-latest`、`ubuntu-24.04` 三平台 CI 全绿后 `--merge` 合入 `origin/main` 并在干净克隆复验通过时结束。
- **人口的权威来源**：`scripts/ci.sh` `[0/7]..[7/7]` 全部门禁阶段、`scripts/check-ui-facade.py` 守门的 3 份 `.mbti`、Task `R11` 列出的全部 Phase 1 锁定路径、`.deps/{delta,layout,locus,headless}` 四个上游 Git 树、`git ls-files` 全集，以及 `.github/workflows/ci.yml` 的 3 个矩阵作业。
- **信任基**：Git 版本控制状态、`scripts/ci.sh` 与 GitHub Actions 执行状态。
- **未知即失败**：任一门禁非零退出、任何编译警告、任何未识别 `.mbti` 导出或任一 CI 平台 check 未注册/非 `pass` 均直接失败。
- **残余容忍**：`0`。
- **资格化方式**：由 `python3 scripts/check-ui-facade.py --self-test-mutations`（17 项负向变异全拒）与 `bash scripts/test-host-failures.sh`（嵌套 `_build/negative.*` 故障注入全拒）提供内置负向资格化。
- **一次真实切片上的运行（`d=0`）**：在基线工作树运行 6 项同构与结构子门禁（`evidence/d0/e3_baseline_gates_and_slice_costs.txt`）：实际处理 6 个门禁成员，`passed=6, failed=0, unknown=0`，耗时样本 `[34, 44, 58, 69, 69, 8511] ms`（6 样本中位单位成本 `63.5ms`/子门禁，含 JS 同构测试全集 `8.51s`）。

## 6. 圈计划

### `M-01`：端到端最小核心竖切（`gen-web-wrapper` + `serve-web` + `preview-web-ui.sh` + Web 宿主骨架与只读仓外多包首屏交互闭环）
- **状态**：`已完成`
- **前置里程碑**：无
- **覆盖的 Task 要求**：`R1`、`R2`、`R3`、`R4`、`R6`（基础容器 `Column`/`Row`/`Stack`/`Box`、`Text`、`Button`、`CanvasView` 保底占位、绝对定位/内描边/裁剪、命中穿透与 `Press`/`Pointer` 闭环）、`R11`（`scripts/basis-tool.sh` 两层 `_build/negative.*` 回退定位与 `platforms/web_ui/` 零 `.c`/`.h`）
- **可观察的结果**：① `scripts/basis-tool.sh` 支持两层目录向上回退查找 `tools/basis_tool`；② `tools/basis_tool` 完成 `gen-web-wrapper`（内置 `0..6`、`--custom`、`--external-mod` 三种只读模式）与 POSIX C11 `serve-web`（`--port 0`、静态服务、`/__assets/` 安全穿越与隐藏元数据拦截、`--watch` 增量重编与 SSE `reload` / `build_error` 诊断推送及自动恢复）；③ `scripts/preview-web-ui.sh` 封装全部 CLI 选项且零 `python3` / 零 `npm` 依赖；④ `platforms/web_ui/` 完成二进制协议编解码（`wire.js`）、离屏 Canvas 2D 测量与 `ShapedTextId` 边表、下行帧 Phase A/B/C 提交、基础视图与 `CanvasView` 保底占位 DOM 物化、命中穿透、`requestAnimationFrame` 唤醒合并与 `reconnect`/`dispose` 归零；⑤ 初版 `scripts/test-web-ui.sh` 端到端跑通内置 `showcase_card_root`、`--custom` 模板根与 `$BASIS_ROOT` 外 `chmod -R a-w` 只读多包工程的构建、HTTP/SSE 热重编与错误恢复、资产安全拦截、按钮点击响应式更新及 `dispose` 严格归零。
- **退休的风险**：`R-03`
- **进度量**：`m01_checks_remaining(down)`，初值 `7`（1. `basis-tool.sh` 两层回退；2. `gen-web-wrapper` 三模式构建；3. `serve-web` `--port 0` 静态服务；4. `/__assets/` 穿越 `403` 与元数据 `404` 拦截；5. `--watch` SSE `reload` 与 `build_error` 恢复；6. 无 `python3`/`npm` 受限 `PATH` 运行；7. `showcase_card_root` + 只读仓外多包根 DOM 几何、命中穿透、按钮交互与 `dispose` 归零）
- **估算圈数及依据**：`2` 圈（2 个实现步；单次 JS 构建 `~0.7s` + HTTP/SSE 与 8 根运行 `< 2s`，每步工作会话预期 10–18 分钟墙钟）
- **验收命令**：`bash scripts/test-web-ui.sh`、`python3 scripts/check-ui-facade.py`、`moon check --deny-warn --target native ./src ./src/app ./src/ui_wire ./src/ui ./src/ui_demos ./src/ui_native`、`moon check --deny-warn --target js ./src ./src/app ./src/ui_wire ./src/ui ./src/ui_demos`
- **量反映不了的完成条件**：`platforms/web_ui/` 零 `.c`/`.h` 文件；`chmod -R a-w` 外部多包目录与 `.deps/*` 零写入；零本机私有绝对路径。
- **初始步划分**：
  - `M-01.S1`：实现 `scripts/basis-tool.sh` 两层回退、`tools/basis_tool`（`gen-web-wrapper` 与 POSIX C11 `serve-web`）、`scripts/preview-web-ui.sh` 及 `scripts/test-web-ui.sh` 的工具链/HTTP/SSE/资产安全/受限 `PATH` 验证部分（完成进度量前 6 项）。
  - `M-01.S2`：实现 `platforms/web_ui/`（`index.html`、`styles.css`、`wire.js`、`text_measurer.js`、`host.js`、`main.js`）核心竖切宿主与错误覆盖层 UI，并在 `scripts/test-web-ui.sh` 中补齐 `showcase_card_root`、`--custom` 与只读仓外多包根的 DOM 几何、命中穿透、`Press`/`Pointer`、`rAF` 合并、`reconnect` 与 `dispose` 严格归零断言，将 `M-01` 标为 `待审`。

### `M-02`：复杂排版、异步图片与着色、50,000 行 `ScrollView`/`VirtualList` 回声抑制及输入框版本/IME/失焦栅栏
- **状态**：`已完成`
- **前置里程碑**：`M-01`
- **覆盖的 Task 要求**：`R5`、`R7`、`R8`
- **可观察的结果**：① 完整闭环 Canvas 2D 硬换行（含末尾空行 `"A\nB\n"` -> 3 行）、`Intl.Segmenter` 中日英混排与窄宽 Emoji 折行、`max_lines` + `ellipsis`（`…`）、`font_weight` 与 `text_align` 渲染；② 完整闭环 `Image` 的 `asset://` 与 `RegisterImage`（`Png`/`Rgba8` `memory://`）异步解码上行 `ImageLoaded`/`ImageFailed`、`UnregisterImage` `revokeObjectURL` 释放及 `alpha != 0` `SRC_IN` `tint_rgba` 着色；③ 完整闭环 `ScrollView` / `VirtualList` 50,000 行窗口化滚动上行 `ScrollChanged` 与 `apply_offset_correction` 异步回声严格抑制；④ 完整闭环 `TextField` / `MultilineTextField` 全属性、`localVersion` 与 `compositionstart`/`compositionend` IME 保护栅栏、单行回车 `TextInputSubmit` 及点击非输入区/拖拽滚动/下行 `focused == false` 主动 `blur()`；`scripts/test-web-ui.sh` 跑通 `media_forms_root` 与 `list_editor_scale_50k_root` 全部正负向断言。
- **退休的风险**：`R-04`
- **进度量**：`m02_capabilities_remaining(down)`，初值 `4`（1. 复杂排版硬换行/中日英折行/`max_lines`/`ellipsis`；2. `asset://`/`memory://` 异步解码、URL 释放与 `SRC_IN` 着色；3. `ScrollView` 与 50k `VirtualList` 零回声滚动；4. `TextField`/`MultilineTextField` 版本/IME 栅栏、`TextInputSubmit` 与失焦 `blur()`）
- **估算圈数及依据**：`1–2` 圈（1 个实现步 + 预留 1 圈边界加固；50k 虚拟列表单根 JS 运行实测 `110ms`）
- **验收命令**：`bash scripts/test-web-ui.sh`、`python3 scripts/check-ui-facade.py`
- **量反映不了的完成条件**：`UnregisterImage` 与 `dispose()` 后活跃 ObjectURL 计数为 `0`；`https://` 等外部源零网络请求。
- **初始步划分**：
  - `M-02.S1`：在 `platforms/web_ui/` 完成 `R5`/`R7`/`R8` 全部能力并在 `scripts/test-web-ui.sh` 接入 `media_forms_root` 与 `list_editor_scale_50k_root` 全套正负向断言（含异步滚动回声与过期图片回调竞态压测），将 `M-02` 标为 `待审`。

### `M-03`：三大导航与弹层两级隔离、13 类核心 `ViewKind` 全量收口及本机全仓 7/7 `ci.sh` 门禁通过
- **状态**：`已完成`
- **前置里程碑**：`M-02`
- **覆盖的 Task 要求**：`R9`、`R10`、`R11`（本机全量 7/7 `scripts/ci.sh` 与嵌套 `scripts/test-host-failures.sh` 通过）
- **可观察的结果**：① 完整实现 `NavigationStack`、`BottomSheet`（单控制器多子页 `active_page_view_id` 切换、空白遮罩点击与向下拖拽手势事务）与 `ModalDialog`（尊重 `Box` 遮罩 `dismissible`、Escape 事务、`ModalDialog > BottomSheet > 普通兄弟` 两级交互阻断与 `inert`/`aria-hidden` 隔离及关闭后焦点恢复）；② `scripts/test-web-ui.sh` 完成从 `src/ui_wire/pkg.generated.mbti` 结构性派生的 14 类 `ViewKind`（13 类核心交互物化 + `CanvasView` 保底占位）零未知核对、跑通 `modal_sheet_interactive_root` 与含多子包/`asset://` PNG/排版/表单/导航/抽屉/弹窗的仓外只读综合工程；③ 本机串行运行全量 7/7 `bash scripts/ci.sh`（含 `test-ui-native.sh`、iOS Simulator XCTest、`test-external-app.sh` 与 `test-host-failures.sh`）零警告通过。
- **退休的风险**：`R-05`
- **进度量**：`m03_gates_remaining(down)`，初值 `3`（1. `NavigationStack`/`BottomSheet`/`ModalDialog` 两级隔离与 `modal_sheet_interactive_root` 通过；2. 仓外只读多包全特性套件及 14 类 `ViewKind` 结构性人口核对全绿；3. 本机全量 7/7 `bash scripts/ci.sh` 零警告通过）
- **估算圈数及依据**：`1–2` 圈（1 个实现步 + 预留 1 圈回归修复；本机全量 `ci.sh` 串行运行约 8–12 分钟墙钟）
- **验收命令**：`bash scripts/test-web-ui.sh`、`bash scripts/ci.sh`
- **量反映不了的完成条件**：Phase 1 锁定文件 `git diff` 为空；3 个公开 `.mbti` 零漂移；入库文件零私有绝对路径；4 个 `.deps/*` 零污染。
- **初始步划分**：
  - `M-03.S1`：在 `platforms/web_ui/` 完成 `NavigationStack`/`BottomSheet`/`ModalDialog` 事务与两级隔离，补齐 `scripts/test-web-ui.sh` 全部 13 类核心 `ViewKind` + `CanvasView` 保底套件与 `modal_sheet_interactive_root` / 仓外多包综合测试，串行跑通本机 `bash scripts/ci.sh` 7/7 全绿并将 `M-03` 标为 `待审`。

### `M-04`：合并 `origin/main`、正式 PR 三平台 CI 全绿并合入 `main`
- **状态**：`已完成`
- **前置里程碑**：`M-03`
- **覆盖的 Task 要求**：`R11`（第 5 款及任务特定说明「合入 main」）
- **可观察的结果**：工作者合并最新 `origin/main`（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），本机复跑 `bash scripts/test-web-ui.sh` 与 `bash scripts/ci.sh` 通过后推送 `origin web-preview-vertical-spine`，创建或转正正式 PR，轮询确认 checks 已注册后 `gh pr checks web-preview-vertical-spine --watch` 确认 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35 模拟器）三平台作业全部 `pass`，执行 `gh pr merge web-preview-vertical-spine --merge`（不传 `--delete-branch`）合入 `main`；验收者在 `origin/main` 的干净克隆上独立复验全部契约通过。
- **退休的风险**：无剩余开放风险（完成三平台真实 CI 最终验证）
- **进度量**：`m04_ci_platforms_remaining(down)`，初值 `4`（1. `ubuntu-latest` `pass`；2. `macos-latest` `pass`；3. `ubuntu-24.04` Android API 35 `pass`；4. PR `--merge` 合入 `origin/main`）
- **估算圈数及依据**：`1` 圈（1 个合入步；三平台 GitHub Actions CI 墙钟约 15–25 分钟）
- **验收命令**：`git fetch origin && git merge-base --is-ancestor web-preview-vertical-spine origin/main`、在 `origin/main` 干净克隆上执行 `bash scripts/test-web-ui.sh` 与 `bash scripts/ci.sh`
- **量反映不了的完成条件**：远端 `web-preview-vertical-spine` 分支未在 `gh pr merge` 时被删除，保留供队列调度者执行 worktree 收尾。
- **初始步划分**：
  - `M-04.S1`：合并 `origin/main`、通过本机 `test-web-ui.sh` 与 `ci.sh`、推送并开启正式 PR、等待三平台 CI 全绿后 `--merge` 合入 `main`，将 `M-04` 标为 `待审`。

## 7. 估算与硬预算

- **总圈数估算 `C = 7`**：
  - **实测单位成本依据**（来自 `d=0` 切片实验 `evidence/d0/e1..e3`；本仓库尚无同系列前序 Web 任务终止总结，子会话角色墙钟部分标注为假设）：`--target js` 包装冷编译 `0.62–0.73s`、增量编译 `46ms`、单根生命周期执行中位 `19.51ms`（8 样本）、POSIX C11 HTTP/SSE 探针中位 `1.50ms`（7 样本）、同构子门禁中位 `63.5ms`（6 样本，JS 全量测试 `8.51s`）。
  - **假设**：假设每步工作者会话墙钟 `10–20` 分钟、每圈非全量验收墙钟 `3–6` 分钟、`M-03`/`M-04` 含本机全量 `ci.sh`（iOS Simulator XCTest 串行道）或远端三平台 CI 的单圈墙钟 `15–30` 分钟；5 个计划实现步（`M-01.S1`、`M-01.S2`、`M-02.S1`、`M-03.S1`、`M-04.S1`）各占 1 圈，另留 2 圈对抗性验收修复缓冲，合计 `C = 7` 圈。
  - **下一次估算核对点**：`M-01` 完成时（预期 `c <= 3`）核对实测每步工作者墙钟与每圈验收墙钟。
- **硬预算（与估算严格分开）**：
  - **付费验证硬上限**：`0 美元`（来源：Task「价值判断」；当前已用量：`0 美元`）。
  - **首次立项修订轮数硬上限**：`design-round <= 3`（来源：任务文件共享规范；当前已用量：`0/3`）。
  - **时间与总圈数硬上限**：用户未设日历墙钟或最大圈数硬限额（超过估算 `C = 7` 不触发自动停止，按「复评与停止」判断）。

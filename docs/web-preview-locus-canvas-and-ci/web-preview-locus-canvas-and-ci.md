```text
status: 已完成
design-round: 0/3
cycle: 4/5
current-milestone: M-03
milestones: 3/3
risks: 6/6
progress: m03_ci_platforms_remaining(down): 5, 0 || 5, 0 || 3, 0 || 4, 0
reentries: 0
next-step: 无（已达终态，交主 agent 执行终态总结与队列接力）
```

# 设计文档 — `web-preview-locus-canvas-and-ci`

## 1. 背景与基线

- **任务起点 Git revision**：`e0a766014c7b4b92f82983e908547b88680b4087`（分支 `web-preview-locus-canvas-and-ci`，工作树干净）。
- **工具链与只读上游核对**（证据：`docs/web-preview-locus-canvas-and-ci/evidence/d0/baseline.txt`）：
  - MoonBit：`moon 0.1.20261207` / `moonc 1.0.0-rc2+ca74ebe6d`；Node：`v26.13.0`；Clang：`Apple clang version 21.0.0`；本机 Google Chrome 可用（用于 macOS 真实浏览器 Canvas 2D 像素对抗验证）。
  - 四个只读上游 `.deps/*` 全部匹配锁定 Wave 1 提交且工作树 `0` 脏：`delta` `7a803b7c`、`layout` `4639a577`、`locus` `51ecabf6`、`headless` `c0b970ab`。
- **基线门禁实测**（证据：`evidence/d0/baseline.txt`、`evidence/d0/exp_r02_ci_integration_slice.txt`）：
  - `python3 scripts/check-ui-facade.py`（正向 + `--self-test-mutations` 17/17 负向拒检）：通过（`ui_values=18 ui_types=39 ui_methods=436 builders=11 blueprints=7 leaked=0 ignore_hits=0 unknown=0`）。
  - 三后端 `moon test --target {native,js,wasm-gc} ./src -v`：均 `11/11` 通过（含全部 3 个 `README.mbt.md` doctest）。
  - `(cd tools/basis_tool && moon check --deny-warn --target native)`：通过。
  - `bash scripts/test-web-ui.sh`：基线 `25/25` 通过（耗时 `31.9s`；模拟 `test-ui-native.sh` 环境变量下 `27s`）。
  - `bash scripts/test-ui-native.sh --c11-only`：通过（耗时 `14s`，含三套黄金轨迹逐字节对账 `exact_match=1` 与 200 轮 Release RSS + ASan/UBSan）。
- **代码现状核实**：
  - `platforms/web_ui/wire.js` 已解码 `DownlinkOp::SetCanvasFrame`（13）、`SetCanvasA11yNodes`（14）、`RegisterImage`（16）、`UnregisterImage`（17）并编码 `UplinkKind::CanvasA11yAction`（12）、`CanvasBackingLost`（13），但 `validateLocusWireHeader` 仅校验 24 字节帧头，尚未完整解码与渲染 17 条 `"LCDS"` v1 指令。
  - `platforms/web_ui/host.js:3115-3144` 中 `CanvasView` 仅作为占位容器（`basis-canvas-placeholder`）更新 `canvasHeldTextIds` 与 `data-canvas-*` 属性；`attachViewListeners` 对 `CanvasView` 仍绑定通用异步 `PointerDown/Up/Cancel`，未调用 `bridge.canvasPointer` 同步仲裁；`text_measurer.js` 已维护 `layoutHeld`/`candidateHeld`/`viewHeld` 三方计数，尚缺第 4 方 `drawInFlight` 票据。
  - `scripts/test-ui-native.sh` 末尾当前仅调用 `scripts/test-external-app.sh`，尚未接入 `scripts/test-web-ui.sh`。
  - `README.mbt.md`、`docs/ui-v2/run.md`、`docs/mobile-architecture-overview.md` 与 `docs/agent-project-profile.md` 尚未包含免模拟器 Web 实时预览与调样式章节。

## 2. 目标与完成定义

| 任务条目 | 覆盖里程碑 | 确立方式 |
|---|---|---|
| 核心目标 1（`@locus` `CanvasView` 100% 协议闭合） | `M-01` | 契约 `C-01`：`scripts/test-web-ui.sh` 17/17 `"LCDS"` 指令结构+像素回读断言 + 真实 Headless Chrome CDP 像素回读 |
| 核心目标 2（CI 门禁集成、仓外全特性验证与合入 `main`） | `M-02`、`M-03` | 契约 `C-02`：`scripts/test-ui-native.sh --c11-only` + 本机 7/7 `bash scripts/ci.sh` + GitHub Actions 三平台 CI 全绿 + `origin/main` 干净克隆终验 |
| 核心目标 3（四份文档同步与红线零漂移） | `M-02`、`M-03` | 契约 `C-03`：三后端 README doctest + `check-ui-facade.py --self-test-mutations` + 红线/私有路径/软链/文档完备性检查 |
| `R1`（持久 `<canvas>` 背板与第 4.1 节损伤并集契约） | `M-01` | `C-01` 确定性像素对照（增量 vs 全量 `diff_pixels === 0`、重叠脏区无半透明重复混合、空指令脏区清零、`16384` 上限校验） |
| `R2`（`"LCDS"` v1 全 17 条指令无损解码与渲染） | `M-01` | `C-01` 17/17 操作码全集结构检查（`unknown=0`）+ 逐指令像素回读 + 畸形帧负向拒检 |
| `R3`（同步 `canvasPointer` 3 位掩码仲裁与父滚动锁定） | `M-01` | `C-01` 单指/多指/缩放坐标/父 `ScrollView` 锁解/`BottomSheet` 不抢占/卸载释放断言 |
| `R4`（`SetCanvasA11yNodes` 虚拟无障碍与 `CanvasBackingLost` 恢复） | `M-01` | `C-01` 虚拟无障碍 DOM + Inspector 焦点框/动作按钮/`replay.js` 重放 + 工具栏 `Backing Lost` 恢复断言 |
| `R5`（接入 `scripts/test-ui-native.sh` 与 `--c11-only`/故障注入兼容） | `M-02` | `C-02` `--c11-only` + 完整 7/7 `ci.sh`（含 `test-host-failures.sh` 与 `test-web-ui.sh`） |
| `R6`（内置 `nav_canvas`/`endurance` 与仓外只读多包全特性验证） | `M-01`、`M-02` | `C-01`/`C-02` 内置双根 + `chmod -R a-w` 仓外全特性工程（像素+交互+`--watch` HMR+`dispose=1`） |
| `R7`（四份文档同步与平台差异边界） | `M-02` | `C-03` 文档章节检查 + 三后端 doctest + 零私有路径扫描 |
| `R8`（Phase 1 锁定、`.mbti` 零漂移、零 Python/npm/C、上游零污染） | `M-01..M-03` | 每圈 `C-03` 全量红线门禁 |
| `R9`（三平台 CI 全绿 `--merge` 合入 `origin/main` 与干净克隆终验） | `M-03` | `C-02` PR 检查 3/3 全绿 + `origin/main` 干净克隆全量复验 |

- **完成定义**：全部核心目标验收契约（`C-01`、`C-02`、`C-03`）通过，全部风险（`R-01..R-06`）状态为 `已退休`，全部里程碑（`M-01..M-03`）状态为 `已完成`，`0` 项未闭合阻塞缺陷，且已合入 `origin/main` 并在其干净克隆上终验通过。

## 3. 决定登记

- **`D-01`（新增独立 `platforms/web_ui/locus_canvas.js` 实现 `"LCDS"` v1 全 17 条指令解码与持久 `<canvas>` 渲染，补齐文本池第 4 方在途保护）**：
  - **结论**：新增纯原生 ES Module `platforms/web_ui/locus_canvas.js`（零 Node/npm/C 依赖），严格按 `platforms/shared/basis_ui_canvas.h` 与 `.deps/locus/src/display_list/wire_encode.mbt` 定义：
    1. 提供 `validateAndDecodeLocusFrame(wireBytes, activeTextIds)`：校验 8 字节对齐、魔数 `0x5344434C`、版本 `1`、`flags`（仅允许 `0 | 1`）、有限损伤矩形、全部 17 条操作码（`1..17`）精确记录长度与字段合法性、变换/裁剪/透明层栈平衡及 `DrawTextRun(shaped_text > 0)` 在升序 `activeTextIds` 中的成员资格；`wire.js` 校验 `SetCanvasFrame` 时同步接入严格校验，未知 opcode 一律拒绝。
    2. 提供持久背板控制器（每 `CanvasView` 持有一个 `<canvas class="basis-canvas-backing">`）：物理尺寸按 `round(logicalWidth * scale)` / `round(logicalHeight * scale)` 校验并限制在 `[1, 16384]`（非有限或超上限拒绝并释放旧背板）；严格实现第 4.1 节损伤契约——`wireLen === 0` 时仅同步 `activeTextIds`（`fullRedraw` 时清屏），`damageCount === 0 && commandCount === 0 && !fullRedraw` 时跳过，`fullRedraw` 或尺寸/倍率变化时全屏 `clearRect`，增量帧先将全部非空物理脏区矩形加入单一非零绕数 `clip` 路径并 `clearRect`（包含 `damageCount > 0 && commandCount === 0` 的删除末图元清零），再在 `scale(s, s)` 逻辑坐标系按原序单遍重放全部 17 条指令，避免重叠脏区重复混合半透明像素。
    3. 全 17 条指令映射：`PushOpacityLayer`/`PopOpacityLayer` 在 `opacity < 1` 或非 `Normal` `BlendMode` 时使用离屏临时 `<canvas>` 离屏合成后以 `globalAlpha` 与对应 Canvas 2D `globalCompositeOperation`（映射全部 10 种 `BlendMode`：`Normal`->`source-over`、`Multiply`->`multiply`、`Screen`->`screen`、`Overlay`->`overlay`、`Darken`->`darken`、`Lighten`->`lighten`、`PlusLighter`->`lighter`、`SrcIn`->`source-in`、`DstIn`->`destination-in`、`Clear`->`destination-out`/清零）回写主背板；`Paint` 完整支持 `None`/`Solid`/`LinearGradient`/`RadialGradient`；`StrokeStyle` 支持 `width`/`miterLimit`/`lineCap`/`lineJoin` 及 `StrokeAlignment::{Center, Inside, Outside}`（对矩形/圆角矩形通过半宽内缩/外扩或裁剪实现）；圆角矩形使用 4 角独立椭圆弧 `(rx, ry)` 路径构造；`DrawBoxShadow` 支持外阴影（`shadowColor`/`shadowBlur`/`shadowOffsetX/Y` + spread 几何）与 `inset` 内阴影（裁剪至圆角矩形内以反向外框投射阴影）；`DrawPathFill`/`Stroke` 支持全部 5 种 `PathCommand` 与 `NonZero`/`EvenOdd`；`DrawTextRun` 在 `text_measurer.js` 新增第 4 方 `beginDrawFlight(id)`/`endDrawFlight(id)` 票据保护下复用宿主 `ShapedTextId` 行布局并渲染文字与 `Underline`/`LineThrough`/`Overline` 装饰线；`DrawImage` 复用 `host.js` `registeredImages` 表（`Rgba8` 直接同步构建像素源，`Png` 在 `RegisterImage` 阶段异步解码并缓存位图，解码就绪后自动重绘引用该 `imageId` 的活跃画布），支持 `source_rect`、5 种 `ImageFit` 与圆角裁剪。
  - **理由**：与 `wire.js`/`host.js`/`inspector.js` 职责分离，保持模块可读性与可单测性，避免将上千行光栅解码塞进已达 3751 行的 `host.js`。
  - **证据位置**：`evidence/d0/exp_r01_locus_canvas_slice.txt`、`platforms/shared/basis_ui_canvas.h`、`.deps/locus/src/display_list/wire_encode.mbt`。
  - **被否替代方案**：仅把 `"LCDS"` 渲染成 SVG DOM 节点（被否：SVG 无法精确履行第 4.1 节物理像素脏区并集 `clearRect` 与重叠半透明零重复混合，也无法支持 `getImageData` 像素对账与 `DrawImage` RGBA8）。
  - **若错返工后果**：需在 `M-01` 内重修渲染器模块，不跨里程碑污染接口。

- **`D-02`（`CanvasView` 独立同步指针仲裁管线与父级滚动/手势隔离）**：
  - **结论**：在 `host.js` 中将 `ViewKind.CanvasView` 从通用异步 `onPointer`（`UplinkKind::PointerDown/Up/Cancel`）路径中排除，改为独立同步仲裁管线：
    1. 维护每个 `CanvasView` 的 `activeCanvasPointers: Map<domPointerId, { basisPointerId, captured, preventing }>`（单调递增正 `Int32` ID）与祖先 `ScrollView` 抢占集合 `canvasBlockedScrollAncestors`（及 `ScrollView` 上的引用计数 `canvasPreemptCount`）；
    2. 在 `pointerdown` / `pointermove` / `pointerup` / `pointercancel` / `lostpointercapture` 回调返回前，通过 `computeLocalPoint(view, ev)`（已消除 Fit-to-Window `visualScale`）计算逻辑坐标并同步调用 `bridge.canvasPointer(instanceId, hostGen, view.viewId, basisPointerId, canvasKind, pt.x, pt.y)`；
    3. 按返回 3 位掩码（`CONSUMED=1 | CAPTURED=2 | PREVENT_PARENT=4`）当场执行：`CAPTURED` 时调用 `setPointerCapture(domPointerId)`；`CONSUMED` 时调用 `stopPropagation()`；`PREVENT_PARENT` 时调用 `preventDefault()`、取消当前误触发的 `activeNavGesture`（防止外层 `BottomSheet`/`NavigationStack` 抢占拖拽）并递增全部祖先 `ScrollView` 的 `canvasPreemptCount`（设 `touch-action: none` 并阻止 `wheel`/`touchmove` 滚动）；
    4. 仅当最后一个要求 `PREVENT_PARENT` 的指针退出、或 `CanvasView` 执行 `DestroyView` / `reconnect` / `dispose` 时递减并恢复全部祖先 `ScrollView` 的滚动状态；当仲裁返回 `>= 0` 且有交互需要重绘（如 `CONSUMED` / `CAPTURED` / `PREVENT_PARENT` 或 `Up`/`Cancel`）时调度 `requestFrame(instanceId)`（不重复上发异步 `PointerDown/Up/Cancel`）。
  - **理由**：严格对齐 `docs/mobile-architecture-overview.md` 第 4.2 节与 iOS `BasisUICanvasView` 的多指、父滚动阻塞与卸载清理语义。
  - **证据位置**：`evidence/d0/exp_r01_locus_canvas_slice.txt`、`src/ui/canvas.mbt:544-612`、`platforms/ios_ui/BasisUIViews.m:3546-3631`。
  - **被否替代方案**：将画布触摸通过异步 `enqueueEvent` 延迟到下一帧再决定是否 `preventDefault`（被否：浏览器与原生均要求在触摸回调同步返回前决策，延迟导致父 `ScrollView` 抢走拖拽）。
  - **若错返工后果**：`M-01` 拖拽/多指/滚动隔离测试失败，局部修复 `host.js`。

- **`D-03`（非侵入虚拟无障碍代理层、Inspector 焦点框/动作集成与工具栏一键 `CanvasBackingLost`）**：
  - **结论**：
    1. `host.js` 在每个 `CanvasView` 容器内维护 `<div class="basis-canvas-a11y-layer" data-canvas-a11y-layer="true">`（`pointer-events: none` 确保画布指针直达 `<canvas>`），按 `SetCanvasA11yNodes` 增量同步子代理节点（`data-canvas-a11y-item-id`、`role`、`aria-label`、`aria-valuetext`、`data-actions-mask`、绝对定位 `(x, y, width, height)`，支持 `tabindex="0"` 键盘 `Enter`/`ArrowUp`/`ArrowDown`/`Delete` 触发对应 `CanvasA11yAction`）；
    2. `host.js` 暴露 `triggerCanvasA11yAction(viewId, itemId, action)`（经标准 `sendEvent(UplinkKind.CanvasA11yAction, ...)` 发送并自动进入 `replay.js` 录制与 HMR 重放，随后 `requestFrame`）与 `triggerCanvasBackingLost(viewId?)`（清空并丢弃目标或全部活跃 `CanvasView` 的持久 `<canvas>` 背板像素，发送 `UplinkKind::CanvasBackingLost` 并 `requestFrame` 驱动全量重绘恢复）；
    3. `inspector.js` 在选中或展开 `CanvasView` 时呈现其虚拟无障碍节点列表，点击任一虚拟节点可在 `#basis-inspector-overlay` 高亮其精确逻辑焦点框并展示 `itemId`/`role`/`label`/`value`/`actionsMask`，为每个置位动作渲染可点击按钮（`Activate`/`Increment`/`Decrement`/`Delete`）直接调用 `host.triggerCanvasA11yAction(...)`；
    4. `index.html` / `main.js` 在开发者工具栏新增 `#basis-canvas-backing-lost`（`Backing Lost`）按钮调用 `host.triggerCanvasBackingLost()`；全部 Inspector/Audit 刷新继续由 `host.js` 单一权威 `onFrameCommitted` 钩子自动驱动（遵循 Q-02 经验，不在按钮回调散落手工刷新）。
  - **理由**：同时满足屏幕阅读器语义、不拦截画布拖拽命中、Inspector 调试可视可控、HMR 自动重放及 Q-02 确立的单源同步纪律。
  - **证据位置**：`platforms/web_ui/replay.js:25-26`（已将 `CanvasA11yAction` 归类为 `record`、`CanvasBackingLost` 归类为 `exclude`）、`platforms/web_ui/host.js:3595-3603`（`applyReplayEvent` 已支持 `CanvasA11yAction`）。
  - **被否替代方案**：让虚拟无障碍代理按钮开启 `pointer-events: auto` 盖在画布上方（被否：会拦截画布内 `pointerdown`/`pointermove` 拖拽命中）。
  - **若错返工后果**：若代理节点吞指针或焦点框错位，在 `M-01` 内修复 `host.js`/`inspector.js`。

- **`D-04`（双层画布像素验证：Node 22+ 确定性软件 Canvas 2D 像素桩 + macOS 真实 Headless Chrome CDP 像素回读）**：
  - **结论**：`scripts/test-web-ui.sh` 必须在无图形界面的 Linux/macOS CI 上仅依赖 Node 22+ 100% 确定性通过，因此在 `scripts/test-web-ui.sh` 内为 Node 测试提供精确的软件 RGBA8 Canvas 2D 上下文桩（支持 `clip` 非零/奇偶绕数路径、`clearRect`、`fillRect`/`strokeRect`/路径/渐变/阴影/离屏合成/`fillText`/`drawImage`/`getImageData`）直接驱动生产 `platforms/web_ui/locus_canvas.js` 与 `host.js` 执行像素回读对账（含全量 vs 增量 `diffPixels === 0`、重叠脏区零重复混合、空指令脏区清零与 17/17 操作码验证）；同时在 macOS 验收阶段使用真实 Headless Chrome CDP 对真实浏览器 GPU/Skia Canvas 2D 执行 `getImageData` 像素对抗验证。
  - **理由**：消除 CI 无 Chrome 依赖问题，同时用真实浏览器杜绝软件桩与真实 Canvas 2D API 偏差。
  - **证据位置**：`docs/agent-project-profile.md`、`.github/workflows/ci.yml`、`docs/web-preview-devtools-and-replay/retro.md`。
  - **被否替代方案**：在 CI 安装 Playwright/Puppeteer 与 npm 依赖（被否：违反零 npm 依赖原则且显著拖慢三平台 CI）。
  - **若错返工后果**：若软件桩漏测某个真实浏览器 Canvas 2D 细节（如 `roundRect`/`ellipse`/离屏 `globalCompositeOperation`），将在 `M-01` macOS Chrome CDP 验收中立即暴露并闭合。

- **`D-05`（`scripts/test-ui-native.sh` 统一门禁接线位置与仓外全特性 Web 验证）**：
  - **结论**：在 `scripts/test-ui-native.sh` 末尾（第 143 行 `bash scripts/test-external-app.sh` 之后，严格位于第 112 行 `--c11-only` 提前退出之后）追加 `echo "==> [ui_native] Running Web live-preview host end-to-end verification..."` 与 `bash scripts/test-web-ui.sh | tee "$out/web_ui.txt"`；并在 `scripts/test-web-ui.sh` 中新增与 `scripts/test-external-app.sh` 同级的仓外只读多包全特性工程（含粗体排版、`secure` 密码框 + `on_submit`、`asset://` 真实 PNG、可触控拖拽 `@ui.canvas_view`、`NavStack` + 多级 `BottomSheet` + `ModalDialog`、异步 `wake` 及 `--watch` HMR 状态重放与画布像素回读）。
  - **理由**：`test-ui-native.sh` 已在第 17–38 行保留仓外 `BASIS_EXTERNAL_TMPDIR`，实验 `R-02` 已实测 `test-web-ui.sh` 在该环境下 `27s` 零冲突通过；`--c11-only` 不受影响，且 `test-host-failures.sh` 全部故障注入在 Phase 1 阶段提前命中退出，100% 零回归。
  - **证据位置**：`evidence/d0/exp_r02_ci_integration_slice.txt`、`scripts/test-ui-native.sh:17-39,112-143`、`scripts/test-host-failures.sh`。
  - **被否替代方案**：在 `scripts/ci.sh` 新增 `[8/8]` 独立阶段（被否：队列 Q-03 正文明确要求「将 `scripts/test-web-ui.sh` 正式接入 `scripts/test-ui-native.sh`（从而纳入 `scripts/ci.sh` 第 `[7/7]` 阶段统一门禁）」）。
  - **若错返工后果**：若 `test-web-ui.sh` 在 `ci.sh` 或 Linux CI 环境下暴露路径/超时问题，可在 `M-02`/`M-03` 快速修正。

- **`D-06`（四份产品文档同步范围与零漂移守门）**：
  - **结论**：仅同步更新队列指定的 4 份文档——`README.mbt.md`（保持 `src/README.mbt.md` 相对软链、不引入任何含 `ignore(` 的 `@ui` 代码块、确保三后端 3/3 doctest 绿）、`docs/ui-v2/run.md`、`docs/mobile-architecture-overview.md` 与 `docs/agent-project-profile.md`；补充免模拟器 Web 实时预览与调样式章节（覆盖内置根预览、外部独立多包 `--external-mod ... --assets-dir ... --watch --open` 一键命令、HMR 状态保持重放、环境模拟滑块、UX 热区/对比度检查器、画布虚拟无障碍与 `Backing Lost` 恢复调试，以及封版前回归 iOS Simulator / Android Emulator 的平台差异边界说明），全程零私有绝对路径。
  - **理由**：与 Q-03 第 3 项要求严格对齐，同时遵守 `check-ui-facade.py` 与三后端 README doctest 门禁。
  - **证据位置**：`evidence/d0/baseline.txt`、`scripts/check-ui-facade.py:1062-1130`。
  - **被否替代方案**：新建零散文档而不更新上述 4 份权威文档（被否：违反 Q-03 第 3 项要求）。
  - **若错返工后果**：文档缺失或含私有路径将在 `M-02` 验收中被机械检出并补齐。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | **已退休（立项期）** | 内置 `nav_canvas_golden_root` / `endurance_composite_root` 在 `--target js` 下是否真实输出 `"LCDS"` v1 帧、`canvasPointer` 3 位掩码、删除末图元空指令脏区帧及活动捕获态 `dispose()===1` | `D-01`、`D-02`、`D-03` | 立项期最小实验已退休（证据：`evidence/d0/exp_r01_locus_canvas_slice.txt`：17/17 opcode 全集确认，`Chart`/`Spark`/`Endurance` 真实输出 LCDS 帧，拖拽 `down=7/move=7/up=1`，`BackingLost` `fullRedraw=true`，`Delete` 输出 `dmg=3 cmds=0`，活动捕获态 `dispose()===1`）。 |
| `R-02` | **已退休（立项期）** | `scripts/test-ui-native.sh --c11-only` 与 `test-ui-native.sh` 内部 `TMPDIR` 环境调用 `scripts/test-web-ui.sh` 是否存在临时目录冲突或与 `test-host-failures.sh` 冲突 | `D-05` | 立项期最小实验已退休（证据：`evidence/d0/exp_r02_ci_integration_slice.txt`：`--c11-only` `14s` 通过；模拟 `ui_native` 环境变量调用 `test-web-ui.sh` `27s` 25/25 通过；`test-host-failures.sh` 故障边界核实完毕）。 |
| `R-03` | **已退休（M-01 c=2）** | 真实浏览器 Canvas 2D 与 Node 软件像素桩对全 17 条 `"LCDS"` v1 指令（尤其渐变、外/内 `BoxShadow`、离屏 `PushOpacityLayer` 10 种 `BlendMode`、椭圆圆角、`DrawTextRun` 在途保护与 `DrawImage` `PNG`/`RGBA8` 异步解码重绘）及重叠脏区无双混是否完全一致 | `D-01`、`D-04` | 已在 `M-01` `c=2` 干净克隆（`47ae483`）通过 Node 17/17 像素断言（`30/30` + `DEF-01..DEF-05` 5/5）与真实 macOS Headless Chrome CDP 对抗回读退休（证据：`evidence/cycle-2/verifier_c2_clean_clone.txt`）。 |
| `R-04` | **已退休（M-01 c=2）** | `CanvasView` 同步 `canvasPointer` 仲裁与 Fit-to-Window 缩放、父 `ScrollView`、`BottomSheet`/`NavigationStack` 拖拽、多指、虚拟无障碍层及 `replay.js`/`inspector.js` 是否存在事件穿透、滚动锁残留或卸载泄漏 | `D-02`、`D-03` | 已在 `M-01` `c=2` 干净克隆（`47ae483`）通过 Node 同步仲裁/多指/0.5x 缩放/虚拟无障碍/Inspector/重放断言与真实 macOS Headless Chrome CDP 外释放、中途中止 `BackingLost`、Delete 清零与三内置根 `dispose clean=1` 复验退休（证据：`evidence/cycle-2/verifier_c2_clean_clone.txt`）。 |
| `R-05` | **已退休（M-02 c=3）** | `scripts/test-web-ui.sh` 接入 `scripts/test-ui-native.sh` 后，本机全量 7/7 `bash scripts/ci.sh`（含 `test-host-failures.sh`）、仓外全特性 Web 工程与 4 份文档同步是否存在耗时异常、软链/doctest 回归或私有路径泄漏 | `D-05`、`D-06` | 已在 `M-02` `c=3` 干净克隆（`1355103`）通过 `--c11-only`（未触发 `test-web-ui.sh`）、`test-web-ui.sh` `33/33`、三后端 README doctest `33/33`、受限无 `python3`/`npm` 预览构建、291 份产品文件 `0` 私有路径扫描及串行全量 7/7 `bash scripts/ci.sh`（`19m18s`，含 `test-web-ui.sh`、`test-external-app.sh` 与 `test-host-failures.sh` 全绿）退休（证据：`evidence/cycle-3/{verifier_c3_fast,verifier_c3_ci_markers}.txt`）。 |
| `R-06` | **已退休（M-03 c=4）** | Linux（`ubuntu-latest`、`ubuntu-24.04` API 35）与 `macos-latest` GitHub Actions CI 上新接入的 `scripts/test-web-ui.sh` 及全仓门禁是否 100% 确定性通过 | `D-04`、`D-05` | 已在 `M-03` `c=4` 通过正式 PR #16（Actions run `50922068899`：`ubuntu-latest`、`ubuntu-24.04` API 35、`macos-latest` `3/3` 全绿，`--merge` 合入 `origin/main` `73563437b7272158080bad2a2efe76e458c5f2b7`）及 `origin/main` 干净克隆全量终验（`test-web-ui.sh` `33/33`、真实 Headless Chrome CDP 抽检、全部 `R8` 红线与串行 7/7 `bash scripts/ci.sh` `19m14s` 全绿）退休（证据：`evidence/cycle-4/{verifier_c4_pr_remote,verifier_c4_fast_redlines,verifier_c4_fast_redlines_part2,verifier_c4_c11_only,verifier_c4_test_web_ui,verifier_c4_chrome_cdp,verifier_c4_ci_markers}.txt`）。 |

## 5. 验收契约

### 契约 `C-01`（核心目标 1：`@locus` `CanvasView` 100% 协议闭合）
- **适用条件、应有结果与结束依据**：适用于 `platforms/web_ui/` 对任意合法或畸形 `SetCanvasFrame` / `SetCanvasA11yNodes` 下行帧、`canvasPointer` 同步输入及 `CanvasA11yAction` / `CanvasBackingLost` 上行交互的处理；应有结果为 17/17 `"LCDS"` v1 指令无损渲染、严格遵守第 4.1 节损伤契约（增量 vs 全量像素零偏差、重叠脏区无双混、空指令脏区清零）、同步 3 位掩码仲裁与父滚动锁定/释放、虚拟无障碍代理与 Inspector 动作联动、`Backing Lost` 恢复及 `dispose()` 严格归零；全部断言与真实 Chrome CDP 像素回读零失败、零未知即结束。
- **人口的权威来源**：
  1. `platforms/shared/basis_ui_canvas.h` 中 `BASIS_LOCUS_OP_*` 全部 17 条 `"LCDS"` v1 操作码（`1..17`）；
  2. `platforms/web_ui/wire.js` 中 14 类 `ViewKind`（含 `CanvasView=13`）、17 条 `DownlinkOp`（含 `SetCanvasFrame=13`、`SetCanvasA11yNodes=14`、`RegisterImage=16`、`UnregisterImage=17`）与 14 类 `UplinkKind`（含 `CanvasA11yAction=12`、`CanvasBackingLost=13`）；
  3. 内置双画布根 `nav_canvas_golden_root`（`select_root(3)`）与 `endurance_composite_root`（`select_root(4)`）。
- **信任基**：MoonBit `--target js` 编译器、Node 22+ ES Module 运行时、浏览器标准 Canvas 2D / DOM Pointer Events API、仓库既有 `scripts/test-web-ui.sh` 25/25 门禁。
- **未知即失败**：`locus_canvas.js` 与测试套件均含显式结构人口检查，任何未映射的 `"LCDS"` opcode、未知 `Paint`/`StrokeAlignment`/`ImageFit`/`BlendMode`/`PathCommand` 标签或 `unknown > 0` 一律立即失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：`scripts/test-web-ui.sh` 内对畸形 `"LCDS"` 帧（坏魔数、错版本、未对齐、非法 flags、栈不平衡、越权 `ShapedTextId`、超上限 `>16384` 尺寸）及错误像素（如故意双混或漏清零）做正负向对照，确保判定器可稳定拒检。
- **立项真实切片运行**（证据：`evidence/d0/exp_r01_locus_canvas_slice.txt`）：
  - 成员数：`8` 帧真实 `"LCDS"` v1 载荷（来自 `nav_canvas_golden_root` 与 `endurance_composite_root`，外加 `17/17` 权威 opcode 人口核对）；
  - 计数：基线解码与仲裁探针 `通过=8, 失败=0, 未知=0`（待实现 `M-01` 画布检查剩余 `5` 项）；
  - 实测单位成本：单帧 `"LCDS"` 帧头/指令扫描中位 `0.0022ms`，`scripts/test-web-ui.sh` 当前 25 项总计 `31.9s`（单项约 `1.28s`）。

### 契约 `C-02`（核心目标 2：统一 CI 门禁集成、仓外全特性验证与合入 `main`）
- **适用条件、应有结果与结束依据**：适用于 `scripts/test-ui-native.sh`、`scripts/test-web-ui.sh`、`scripts/ci.sh` `[7/7]` 及 GitHub Actions 三平台作业；应有结果为 `test-ui-native.sh` 常规路径自动运行 `test-web-ui.sh`（覆盖仓外只读多包全特性工程）、`--c11-only` 与 `test-host-failures.sh` 零回归、本机与三平台 CI 全绿零警告并通过 `--merge` 合入 `origin/main` 且在其干净克隆复验通过。
- **命令清单与预期结果（A 类契约）**：
  1. `bash scripts/test-ui-native.sh --c11-only` -> 退出码 `0`（不触发 `test-web-ui.sh`，含三套黄金 `exact_match=1` 与 200 轮 Release + ASan/UBSan）；
  2. `bash scripts/test-web-ui.sh` -> 退出码 `0`（`failed=0 unknown=0`，覆盖基线 25 项 + `M-01` 5 项 + `M-02` 仓外全特性与文档/接线项）；
  3. `bash scripts/ci.sh` -> 退出码 `0`（`==> All basis CI gates passed.`，日志确认运行 `scripts/test-web-ui.sh`、`scripts/test-external-app.sh` 与 `scripts/test-host-failures.sh`，4 个 `.deps/*` 0 脏）；
  4. `gh pr checks web-preview-locus-canvas-and-ci --watch` -> `ubuntu-latest`、`macos-latest`、`ubuntu-24.04` 3/3 全绿；
  5. `origin/main` 干净克隆复跑 `bash scripts/test-web-ui.sh` 与 `bash scripts/ci.sh` -> 退出码 `0`。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **立项真实切片运行**（证据：`evidence/d0/exp_r02_ci_integration_slice.txt`）：
  - `bash scripts/test-ui-native.sh --c11-only`：通过（`14s`）；
  - 模拟 `ui_native` 环境运行 `bash scripts/test-web-ui.sh`：`通过=25, 失败=0, 未知=0`（`27s`）；
  - 单位成本参考（取自 Q-02 `docs/web-preview-devtools-and-replay/retro.md` 实测）：完整本机 7/7 `ci.sh` 约 `19m`（接入 `test-web-ui.sh` 后预计 `~20m`），三平台远端 CI 约 `70–75m`（受 `macos-latest` `~69m` 制约）。

### 契约 `C-03`（核心目标 3：文档同步收口与全量项目红线）
- **适用条件、应有结果与结束依据**：适用于本任务全部改动文件、4 份目标文档、锁定文件集合、`.mbti` 接口文件与 4 个只读上游；应有结果为 0 项红线违背、0 处私有路径、三后端 README doctest 3/3 通过、4 份文档均完整包含 Web 实时预览与平台差异边界说明。
- **命令清单与预期结果（A 类契约）**：
  1. `moon fmt --check ./src README.mbt.md` 且 `[[ src/README.mbt.md -ef README.mbt.md ]]` -> 退出码 `0`；
  2. `for t in native js wasm-gc; do moon test --target "$t" ./src -v; done` -> 三后端均 `11/11`（含 3/3 README doctest）通过；
  3. `python3 scripts/check-ui-facade.py && python3 scripts/check-ui-facade.py --self-test-mutations` -> `leaked=0 ignore_hits=0 unknown=0 mutations_rejected=17`；
  4. 红线扫描：`git diff --name-only origin/main...HEAD` 0 命中 Phase 1 锁定文件与 `scripts/test-host-failures.sh`、0 命中 `src/{,app/,ui/}pkg.generated.mbti`；`find platforms/web_ui \( -name '*.c' -o -name '*.h' \)` 输出为空；受限无 `python3`/`npm` `PATH` 运行 `preview-web-ui.sh --build-only` 成功；全部入库源码/脚本/测试/产品文档 0 命中本机私有绝对路径；4 个 `.deps/*` `git status --porcelain` 均为空。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **立项真实切片运行**（证据：`evidence/d0/baseline.txt`）：
  - 三后端 `./src` 测试 `33/33` 通过，`check-ui-facade.py` 正向+17/17 负向通过，`tools/basis_tool` `--deny-warn` 通过，耗时 `~6s`。

## 6. 圈计划

### `M-01`（已完成）— 核心竖切片：`@locus` `CanvasView` 持久背板、17/17 `"LCDS"` 指令、同步触摸仲裁、虚拟无障碍与 `Backing Lost` 恢复
- **可观察结果**：`platforms/web_ui/` 完整移除 `CanvasView` 占位实现，内置 `nav_canvas_golden_root`、`endurance_composite_root` 与合成全指令测试在浏览器与 Node 中实现无损 Canvas 2D 渲染、脏区并集增量重绘、当场同步指针拖拽与父滚动锁定、虚拟无障碍节点 Inspector 动作与 `replay.js` 重放，以及工具栏一键 `Backing Lost` 全量恢复。
- **覆盖要求**：`R1`、`R2`、`R3`、`R4`、`R6`（内置双根部分）、`R8`。
- **前置里程碑**：无（首里程碑竖切片）。
- **验收命令**：
  - `bash scripts/test-web-ui.sh`（基线 25 项 + `M-01` 5 项 = `30/30`，`m01_canvas_checks_remaining=0, failed=0, unknown=0`）；
  - `node --check platforms/web_ui/*.js`；
  - `(cd tools/basis_tool && moon check --deny-warn --target native)`；
  - `python3 scripts/check-ui-facade.py && python3 scripts/check-ui-facade.py --self-test-mutations`；
  - 受限无 `python3`/`npm` `PATH` `preview-web-ui.sh --build-only` 与全部 `R8` 红线扫描；
  - macOS 验收者真实 Headless Chrome CDP（硬超时 60s）像素回读与交互对抗探针。
- **退休的风险**：`R-03`、`R-04`。
- **进度量**：`m01_canvas_checks_remaining(down)`，初值 `5`（对应 5 项新增检查：① 17/17 `"LCDS"` opcode 结构与负向校验；② 17/17 指令确定性像素回读、重叠脏区零双混、空指令清零与增量=全量对账；③ 同步 `canvasPointer` 3 位掩码、多指、缩放坐标、父 `ScrollView` 锁解、`BottomSheet` 不抢占与卸载释放；④ `SetCanvasA11yNodes` 代理 DOM、Inspector 焦点框/动作、`replay.js` 重放与工具栏 `Backing Lost` 恢复；⑤ 内置 `nav_canvas_golden_root` 与 `endurance_composite_root` 端到端画布像素、拖拽、Delete 清零与 `dispose=1`）。
- **估算圈数及依据**：`1–2` 圈（参照 Q-02 `M-01`/`M-02` 实测，纯功能步约 `7–15m`，常规功能验收含 Chrome CDP 约 `5–7m`）。
- **量反映不了的完成条件**：真实 Headless Chrome CDP 像素回读零偏差、零控制台/页面异常、全部 R8 红线零违背。
- **初始步划分**：`M-01.S1`（1 步：实现 `locus_canvas.js`、`text_measurer.js` 第 4 方在途保护、`wire.js` 严格 LCDS 校验、`host.js` 持久背板/同步仲裁/虚拟无障碍/`Backing Lost`、`inspector.js` 画布无障碍视图与动作、`index.html`/`main.js`/`styles.css` 工具栏按钮，并扩展 `scripts/test-web-ui.sh` 5 项检查与自查）。

### `M-02`（已完成）— 统一 CI 门禁集成、仓外只读多包全特性验证与四份文档同步收口
- **可观察结果**：`scripts/test-web-ui.sh` 正式接入 `scripts/test-ui-native.sh` 并包含同级 `scripts/test-external-app.sh` 的仓外只读多包全特性工程端到端像素+HMR 回归；`README.mbt.md`、`docs/ui-v2/run.md`、`docs/mobile-architecture-overview.md` 与 `docs/agent-project-profile.md` 同步完成；本机串行全量 7/7 `bash scripts/ci.sh` 与 `--c11-only` 零警告通过。
- **覆盖要求**：`R5`、`R6`（仓外全特性部分）、`R7`、`R8`。
- **前置里程碑**：`M-01`。
- **验收命令**：
  - `bash scripts/test-ui-native.sh --c11-only`；
  - `bash scripts/test-web-ui.sh`（30 项 + `M-02` 仓外全特性/接线/文档项 = `33/33`，`m02_ci_docs_checks_remaining=0`）；
  - `moon fmt --check ./src README.mbt.md` 与三后端 `moon test --target {native,js,wasm-gc} ./src -v`；
  - 私有路径扫描 + 4 份文档章节完备性核验 + 全部 `R8` 红线；
  - 本机串行全量 7/7 `bash scripts/ci.sh`（核实输出运行 `scripts/test-web-ui.sh`、`scripts/test-external-app.sh` 与 `scripts/test-host-failures.sh` 且以 `==> All basis CI gates passed.` 结束）。
- **退休的风险**：`R-05`。
- **进度量**：`m02_ci_docs_checks_remaining(down)`，初值 `3`（① 仓外只读多包全特性工程像素回读+交互+`--watch` HMR 状态重放；② `scripts/test-ui-native.sh` 接线 + `--c11-only` + 全量 7/7 `ci.sh` 含 `test-host-failures.sh`；③ 四份文档同步 + 3 后端 README doctest + 零私有路径）。
- **估算圈数及依据**：`1–2` 圈（参照 Q-02 `M-03` 实测，含全量 `ci.sh` 的工作者步约 `28–38m`，含干净克隆全量 `ci.sh` 的验收约 `26–30m`）。
- **量反映不了的完成条件**：`src/README.mbt.md` 软链指向 `README.mbt.md`、4 份文档命令均可直接复现、0 私有路径泄漏。
- **初始步划分**：`M-02.S1`（1 步：接线 `scripts/test-ui-native.sh`、补齐 `scripts/test-web-ui.sh` 仓外全特性工程、同步更新 4 份文档并完成全量 7/7 `bash scripts/ci.sh`）。

### `M-03`（已完成）— 同步 `origin/main`、正式 PR 三平台 CI 全绿 `--merge` 合入 `main` 与干净克隆终验
- **可观察结果**：分支合并最新 `origin/main` 后开启正式 PR，GitHub Actions `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04` API 35 模拟器三平台 CI 全绿，`--merge` 合入 `origin/main`（保留远端分支），独立验收者在 `origin/main` 干净克隆上复验通过。
- **覆盖要求**：`R8`、`R9`。
- **前置里程碑**：`M-02`。
- **验收命令**：
  - `git fetch origin && git merge-base --is-ancestor <pre_merge_sha> origin/main`；
  - `gh pr view web-preview-locus-canvas-and-ci --json state,mergeCommit`（`MERGED`）与 `gh pr checks web-preview-locus-canvas-and-ci`（3/3 全绿）；
  - `git ls-remote --heads origin web-preview-locus-canvas-and-ci`（远端分支保留）；
  - `origin/main` 干净克隆上复跑 `bash scripts/test-web-ui.sh`、真实 Headless Chrome CDP 抽检、全部 `R8` 红线与全量 7/7 `bash scripts/ci.sh`。
- **退休的风险**：`R-06`。
- **进度量**：`m03_ci_platforms_remaining(down)`，初值 `4`（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` API 35、`origin/main` 合入与干净克隆终验）。
- **估算圈数及依据**：`1` 圈（参照 Q-02 `M-04` 实测：工作者含三平台 CI 守候约 `75–100m`，验收者 `origin/main` 干净克隆全量终验约 `26m`）。
- **量反映不了的完成条件**：零新缺陷、零私有路径、远端分支未删除、PR 合并提交可追踪。
- **初始步划分**：`M-03.S1`（1 步：同步 `origin/main`、推送创建正式 PR、等待三平台 CI 全绿并 `--merge` 合入 `origin/main`）。

## 7. 估算与硬预算

- **预计总圈数**：`C = 5`（`M-01`: `1–2` 圈、`M-02`: `1–2` 圈、`M-03`: `1` 圈；合计 `3–5` 圈，取保守值 `C = 5`）。
- **单位成本来源与假设**：引用上游同仓 Q-02 终止总结实测值（`docs/web-preview-devtools-and-replay/retro.md`）：
  - 纯功能/修复工作者步：中位 `7.0m`/步（`M-01.S1` 涵盖 17 条 LCDS 指令实现，预计 `12–18m`）；
  - 含本机全量 7/7 `scripts/ci.sh` 工作者步：`~26–38m`（单次 `ci.sh` 接入 `test-web-ui.sh` 后预计 `~20m`）；
  - 常规功能验收圈（含真实 Chrome CDP）：中位 `5.0m`/圈；
  - 含干净克隆全量 7/7 `scripts/ci.sh` 验收圈：`~26–28m`/圈；
  - 正式 PR + 三平台 CI 合入步：`~75–100m`（主要受 `macos-latest` `~69m` 制约）；
  - 历史复评频率：`0/7 = 0`。
- **下一次估算核对点**：`M-01` 验收结束时（核对 `M-01` 实际圈数、Chrome CDP 缺陷率与 `M-02`/`M-03` 剩余估算）。
- **用户明确的硬预算**：
  - 外部付费验证上限：`$0`（来源：Task「价值判断」/ 队列「各项共同约定」）；已用量：`$0`。
  - 时间/圈数硬限额：无（遵守队列 `macos-latest` 槽位节约原则，仅在 `M-03` 一次性开正式 PR）。

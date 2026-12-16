```text
status: 已完成
design-round: 1/3
cycle: 7/8
current-milestone: M-04
milestones: 4/4
risks: 5/5
progress: m04_missing_checks(down): 4, 3, 1, 0 || 3, 0 || 3, 0 || 4, 2, 0
reentries: 0
next-step: 已完成：全部核心目标（K-1..K-3）、4/4 里程碑与 5/5 风险已在 origin/main (507b247) 干净克隆复验通过，交主 agent 补充终态总结、落盘文档并执行队列接力
```

# 通用递归可组合 ViewCtx 组件树核心竖切主干（composable-viewctx-spine）

## 1. 背景与基线

- **任务来源**：队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md` 之 **Q-01（P0）**，目标是在 100% 保持 Phase 1 既有功能与 20 余项严格门禁全绿的前提下，打通 `fluxionlab/basis` Phase 2 通用递归可组合 `ViewCtx` 组件树核心竖切主干（`src/ui_wire/` + `src/ui/` + `src/ui_native/` + 共享 C11 协议/四方塑形文本池 + 双端通用 `ViewRegistry`）。
- **任务开始基线**：
  - Git revision：`911d627f56416a32a1428cdf1ae296e208f0a358`（分支 `composable-viewctx-spine`，隔离 worktree `/Users/draco/Work/fluxionlab/basis/composable-viewctx-spine`，工作树干净）。
  - 工具链：`moon 0.1.20261207 (454d7df)`、`moonc v1.0.0-rc2+ca74ebe6d`、`moonrun 0.1.20261207`、Apple `clang`、`xcodebuild`、`gh`、Booted `iPhone 18 Pro` 模拟器；本机无 Android SDK/NDK/JDK（远端 GitHub Actions `ubuntu-24.04` 提供 Android API 35 模拟器 + Gradle 8.9 + NDK `27.2.12479018` + CMake `3.22.1`）。
  - 只读上游依赖：`.deps/delta` (`fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`)、`.deps/layout` (`c36d709db611daa51ce74a2422cce39eb9185dd3`)、`.deps/locus` (`bb7d9189293deb9def8e8677265867bb1a46705d`)，三仓工作树均干净；只读参考 `/Users/draco/Work/fluxionlab/prism/main/src/app/blueprint.mbt` 与 `platforms/shared/prism_text_pool.{h,c}`。
  - 基线测试：`bash scripts/ci.sh` 7/7 阶段全绿（实测墙钟 `1013s`，见 `evidence/d0/baseline-ci.txt`；其中三后端 `MoonBit discovery passed=121 failed=0 unknown=0`，6 套 C11 往返与 iOS Simulator XCTest、`check-article.py`、`check-canvas.py`、`test-host-failures.sh` 全部通过）。

## 2. 目标与完成定义

| 编号 | 对应要求 | 确立方式 |
|---|---|---|
| 核心目标 1 | 三端一致的任意深度可组合 `ViewCtx` 组件树竖切闭环 | 契约 `K-1`：同构三后端测试 + C11 往返 + iOS Simulator XCTest + Android API 35 模拟器对同一三层以上嵌套卡片蓝图与确定性轨迹逐帧对账，视图拓扑、frame、文本、分层增量计数（纯背景色 `0` 布局/`0` 测量，空闲帧 `0` 指令）100% 匹配 |
| 核心目标 2 | 四方塑形文本资源池、拒帧恢复、重连与 Perceus RC 零泄漏生命周期闭环 | 契约 `K-2`：四端生命周期与故障注入测试（拒帧、重连、分帧删除、同帧 `A -> B -> A`、在途绘制延迟释放、回调自捕获销毁、无下一帧销毁），断言 `@delta`/`@layout` `is_clean()`、四方池 `active_count == 0 && violation_count == 0`、原生视图与文本池严格归零 |
| 核心目标 3 | 既有回归 100% 保全与三平台 PR+CI 合入 `main` | 契约 `K-3`：本机完整 `bash scripts/ci.sh`（零警告，含 `update-mbti.sh` 零漂移与 `test-host-failures.sh`）+ PR 三作业（`ubuntu-latest`/`macos-latest`/`ubuntu-24.04` API 35）全绿合入 `main` + 验收者在 `origin/main` 干净克隆上复验 |
| R-01 | `src/ui_wire/` 8 字节对齐小端二进制通用突变与事件协议 | `K-1`（三后端正/负向编解码测试 + C11 `basis_ui_wire` 比特级对账） |
| R-02 | `src/ui/` Run-Once `ViewCtx`、零 `ignore(...)` `.mount()`/`.handle()`、独立子作用域与 `on_cleanup` 回调清零 | `K-1` + `K-2`（`--deny-warn` 三后端编译、`E-01` 语法验证、回调自捕获零泄漏测试） |
| R-03 | `src/ui/` 增量协调器与 `VirtualMobileHost`（单帧批提交、纯外观零重排、拒帧、重连、异步图片、环境信号） | `K-1` + `K-2`（三后端同构确定性回放测试） |
| R-04 | `src/ui_native/` 单一 `foreign_library` + C11 `basis_text_pool.{h,c}` 与 `basis_ui_*.{h,c}` | `K-1` + `K-2`（`-std=c11 -Wall -Wextra -Werror -Wswitch-enum` 编译链接与往返对账、单 `moonbit_init` 检查） |
| R-05 | iOS UIKit 通用 `ViewRegistry` + CoreText 采纳绘制 + Simulator XCTest | `K-1` + `K-2`（`platforms/ios_ui/` 独立工程 + `scripts/test-ios-ui.sh` 本机与 `macos-latest` CI） |
| R-06 | Android Views 自定义精确布局 `ViewGroup` 注册表 + `StaticLayout` 采纳复用 + JNI/API 35 测试 | `K-1` + `K-2`（`platforms/android_ui/` 独立工程 + 本地 `check-ui-jni.py`/Clang + 远端 `ubuntu-24.04` API 35 模拟器） |
| R-07 | Phase 1 零冲突隔离、`.mbti` 同步、接入 `scripts/test-native-hosts.sh` 与 PR 合入 `main` | `K-3`（`bash scripts/ci.sh` + `git diff` 核对 Phase 1 文件未修改 + `gh pr checks --watch`） |

**完成定义**：全部核心目标契约（`K-1`、`K-2`、`K-3`）通过，全部风险（`R-01..R-05`）已退休，全部里程碑（`M-01..M-04`）均为 `已完成`。

## 3. 决定登记

### D-01：包拓扑与 Phase 1 零冲突物理隔离边界
- **结论**：
  - 同构包：`src/ui_wire/`（仅依赖标准库）与 `src/ui/`（依赖 `fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/basis/ui_wire`），均由 `scripts/ci.sh` 自动发现并在 `native`/`js`/`wasm-gc` 三后端检查测试。
  - Native 导出包：`src/ui_native/`（`supported_targets = "native"`，`pkgtype(kind: "foreign_library")`，自带 ISO C11 桩 `abi.h`/`stub.c`）。
  - 共享 C11：`platforms/shared/basis_text_pool.{h,c}`、`basis_ui_wire.{h,c}`、`basis_ui_host.{h,c}`、`basis_ui_roundtrip.c`。
  - iOS 独立宿主：`platforms/ios_ui/`（独立 `BasisUI.xcodeproj`、`BasisUI` app + `BasisUIHostTests` XCTest，由 `scripts/test-ios-ui.sh` 构建测试）。
  - Android 独立宿主：`platforms/android_ui/`（独立 Gradle 8.9 + CMake 3.22.1 + NDK 27.2.12479018 工程、`bridge_ui.c` + `UiNative.java` + Java 视图注册表 + JUnit/API 35 instrumentation tests，由 `scripts/check-ui-jni.py` 与 `scripts/build-android-ui.sh` 检验）。
  - 门禁接入：新建 `scripts/test-ui-native.sh` 统一调度 C11、JNI、iOS UI（Darwin）与 Android UI（`BASIS_ANDROID=required`），仅在 `scripts/test-native-hosts.sh` 末尾追加一行 `bash scripts/test-ui-native.sh`。
  - **严格禁改**：`src/app/*`、`src/basis.mbt`、`src/button_native/*`、`README.mbt.md`、`platforms/shared/{basis,editor,canvas}.{h,c}`、`platforms/ios/*`、`platforms/android/*`、`scripts/check-{jni,canvas,article,editor-*}.py`、`scripts/AndroidOwners.java`、`scripts/test-ios.sh`、`scripts/test-host-failures.sh`。
- **理由**：Phase 1 存在 20 余项基于精确符号/方法集合相等断言的 fail-closed 校验；物理目录与脚本分离彻底消除误伤，且 `scripts/test-host-failures.sh` 复制整个 `scripts/`、`src/`、`platforms/`，新工程天然进入 CI 覆盖。
- **证据位置**：`scripts/ci.sh`、`scripts/check-jni.py`、`scripts/test-ios.sh`、`scripts/test-host-failures.sh`、`evidence/d0/baseline-ci.txt`。
- **被否替代方案**：向 `platforms/ios/Basis.xcodeproj` 既有 target 或 `platforms/android/bridge.c` 用 `#ifdef` 注入 Phase 2 代码（易破坏 `nm` 精确符号集合断言与 `AndroidOwners.java` 白名单）。
- **若错的返工后果**：需迁出平台工程文件并重调 `scripts/test-native-hosts.sh`（影响 M-03/M-04）。

### D-02：8 字节对齐小端二进制通用视图树突变与上行事件协议（`src/ui_wire/` 与 `platforms/shared/basis_ui_wire.{h,c}`）
- **结论**：
  - 下行帧头固定 32 字节（全小端）：`magic(0x55534142), version(1), total_bytes, host_gen, frame_seq, base_seq, op_count, flags`（`flags & 1` = `FLAG_FULL_SYNC`）。
  - 每条记录头部固定 8 字节：`opcode(u16), flags(u16), record_len(u32)`，`record_len` 必为 8 的倍数且含头部；变长载荷（UTF-16LE 字符串或 `u32` 数组）末尾以 0 字节填充至 8 字节边界。
  - 下行 9 种 opcode（`1..9`）：`1=CreateView(view_id, kind[1..7: Column/Row/Stack/Box/Text/Button/Image])`、`2=InsertChild(parent_id, child_id, index)`、`3=RemoveChild(parent_id, child_id)`、`4=ReorderChildren(parent_id, count, child_ids[])`、`5=SetLayoutFrame(view_id, x, y, w, h)`、`6=SetBoxStyle(view_id, bg_rgba, border_rgba, border_width, corner_radius, opacity, a11y_role, a11y_label_utf16)`、`7=SetShapedText(view_id, shaped_text_id, text_rgba, font_size, text_utf16)`、`8=SetImage(view_id, request_id, tint_rgba, source_utf16)`、`9=DestroyView(view_id)`。
  - 帧内严格顺序：`CreateView` → `InsertChild/RemoveChild/ReorderChildren` → `SetBoxStyle/SetShapedText/SetImage/SetLayoutFrame` → `DestroyView`。
  - 上行事件固定 32 字节头（`magic(0x45554142), version(1), total_bytes, host_gen, event_seq, view_id, kind, aux`）+ 8 字节对齐可选载荷：`1=Press`、`2=PointerDown(x,y)`、`3=PointerUp(x,y)`、`4=PointerCancel(x,y)`、`5=ImageLoaded(aux=request_id, w, h)`、`6=ImageFailed(aux=request_id)`、`7=EnvironmentChanged(aux=dark_mode, w, h, scale, safe_top, safe_left, safe_bottom, safe_right)`。
  - 解码器严格校验魔数、版本、总长、8 字节对齐、边界不溢出、有限非负几何、不透明度 `[0, 1]`、合法 `shaped_text_id ∈ [0, 2147483647]` 与未知 opcode 拒绝。
- **理由**：与 `platforms/shared/wire.h` 风格一致，零堆指针、无未对齐读、双端解码器可直接无拷贝或一次扫描完成校验，并为 Q-02/Q-03 新增 opcode（`>= 10`）预留扩展空间。
- **证据位置**：`platforms/shared/wire.h`、项目画像第 3/5 节。
- **被否替代方案**：JSON 或定长 48 字节全覆盖记录（前者违反零解析开销与二进制约定，后者无法承载动态 `a11y_label`/`ReorderChildren`/变长文本）。
- **若错的返工后果**：修改跨端帧格式将同时影响 `src/ui_wire/`、`basis_ui_wire.c`、iOS 与 Android 解码器（跨 M-01..M-04 返工，故在 M-01 冻结并双向对账）。

### D-03：Run-Once `ViewCtx` 构建器、零 `ignore(...)` 终结与 Perceus RC 回调自清零
- **结论**：
  - 全部组件构建函数（`column`, `row`, `stack`, `box`, `text`, `static_text`, `button`, `image`, `image_reactive`）返回对应 Builder；级联属性方法与 `.children(c => { ... })` 返回 `Unit`；每个 Builder 均提供 `.mount() -> Unit` 与 `.handle() -> ViewHandle` 终结方法（业务代码写法 `column(ctx)..style(...)..children(c => { text(c, () => ...).mount() }).mount()`，完全零 `ignore(...)` 且在 `--deny-warn` 下通过）。
  - `stack(ctx)` 内部直接子元素默认使用 `@layout.Position::Absolute`（未显式覆盖 position 时，以 `inset` 或左上角对齐层叠），确保层叠卡片/角标几何跨平台确定一致。
  - 每个组件及 `ctx.component(...)`、`ctx.mount_dynamic(visible, build)` 经 `rt.try_create_child_scope(owner=parent_scope)` 创建独立子作用域；父作用域已销毁或 `DISPOSING` 时静默放弃挂载。
  - `mount_dynamic` 在父容器维护有序逻辑槽位，重新挂载时插入精确兄弟下标（非盲目追加末尾）。
  - 所有用户回调槽位（`on_press`、`on_pointer`、`on_loaded`）存放在 `Ref[Callback?]` 并在 `scope.on_cleanup` 中强制置 `None` 同时从 `UiCore` 分发表摘除，彻底切断 Perceus RC 闭包自捕获环。
- **理由**：已由最小实验 `E-01` 验证 MoonBit 1.0 级联优先级 `..prop().mount()` / `.handle()` 零警告且漏调 `.mount()` 被 `[4139]` 拒绝；`try_create_child_scope` + `on_cleanup` 置 `None` 直接落实项目画像与架构指南第 2.1 节要求。
- **证据位置**：`evidence/d1/exp-e01-cascade.txt`、`.deps/delta/src/core/pkg.generated.mbti`、`/Users/draco/Work/fluxionlab/prism/main/src/app/blueprint.mbt`。
- **被否替代方案**：容器函数直接返回 `Unit` 不提供 `.handle()`（失去命令式句柄正交能力），或直接把闭包挂在 `UiCore` Map 中依赖父销毁时才删（仍留局部闭包自捕获环风险）。
- **若错的返工后果**：修改公共构建器签名将波及所有蓝图与 Q-02/Q-03（故在 M-01 冻结）。

### D-04：分层增量协调器、拒帧回退重同步与宿主重连状态机
- **结论**：
  - 协调器严格分离「布局/拓扑脏位（`layout_dirty`, `topology_dirty`, `viewport_dirty`）」与「纯外观脏位（`dirty_box_styles`, `dirty_text_visuals`, `dirty_images`）」。纯外观变更（如 `bind_background`、`bind_color`、`bind_a11y_label`）绝不调用 `@layout.LayoutEngine::compute`，产出 `0` 次布局求解与 `0` 次文本测量；所有脏位皆空时 `flush()` 发出 `0` 条指令、不调用宿主 `submit`。
  - 协调器维护「已确认宿主基线（`confirmed_base_seq` + 已确认视图/父子/frame/style/text/image 快照）」。`submit` 失败（拒帧）时绝不推进 `confirmed_base_seq` 与已确认快照，置 `needs_full_sync = true`（确保下一帧基于真实逻辑状态重新同步，且保留布局层已采纳文本直到重同步成功或重连）。
  - **文本布局子作用域与换池重连（`reconnect`）**：每个含文本的布局节点（`Text` 及 `Button` 文本节点）归属于组件作用域下的专用子作用域 `text_layout_scope = rt.try_create_child_scope(owner=node.owner)`（`UiCore` 视图节点保存其样式/文本绑定闭包源、父布局节点及子下标，与业务逻辑 `node.owner` 及用户 `@delta.Atom`/`Computed`/回调解耦）。当 `reconnect(new_host_gen, w, h, scale, old_measurer)` 更换宿主及资源池时：
    1. 逐个销毁所有活跃文本节点的 `old_text_layout_scope.dispose()`（级联触发 `@layout` 移除旧文本节点、清理旧 `bind_text`/`bind_style` 效应，并把旧节点**已采纳**的 `ShapedTextId` 与探测缓存全部转入退休队列；绝不仅依赖 `invalidate_text_measurement`，因其会保留已采纳句柄直到下一次 `compute`）；
    2. 立即调用 `engine.release_retired_shaped_texts(old_measurer)`，在接触新池前将 100% 旧池句柄同步结清归零（`old_pool.active == 0 && old_pool.violations == 0`）；
    3. 为每个存活文本视图在原 `node.owner` 下新建 `new_text_layout_scope`，按原兄弟下标重建 `@layout` 文本节点并重挂样式/文本绑定（不重新执行 Run-Once 业务组件，完整保留所有 `@delta` 逻辑状态与 `ViewHandle`）；
    4. 更新 `host_gen = new_host_gen`、`confirmed_base_seq = 0`、清空已确认快照并置 `needs_full_sync = true`、`layout_dirty = true`，下一次 `flush(new_measurer)` 用新池重新塑形并下发 `FLAG_FULL_SYNC` 全量重物化帧（`new_measurer` 收到 `0` 个旧池句柄）。
  - 同池内字体缩放/环境变化（非换池重连）时，调用 `engine.invalidate_text_measurement(id)` 后用同一资源池重算即可。
  - `dispose(measurer)` 销毁根 `OwnerScope` 后立即执行 `engine.release_retired_shaped_texts(measurer)`（无下一帧直接销毁路径），核验 `rt.diagnostics().is_clean() && engine.diagnostics().is_clean()`。
- **理由**：经源码核对（`.deps/layout/src/tree/tree.mbt` L378-399、`src/app/rich_title.mbt` L102-113）与真实 `@delta` + `@layout` 最小实验 `E-02`（`evidence/d1/exp-e02-reconnect.txt`）在 `native`/`js`/`wasm-gc` 三后端实证：通过子作用域替换文本布局节点再 `release_retired_shaped_texts(old_measurer)`，连续 12 次换池重连后每个旧池均严格归零且零违例、新池零旧句柄、活跃作用域/效应数恒定无累积、用户 `Atom` 状态完好保留，直接销毁后 `rt.diagnostics().is_clean() && engine.diagnostics().is_clean()` 为真。
- **证据位置**：`evidence/d1/exp-e02-reconnect.txt`、`.deps/layout/src/tree/tree.mbt`、`src/app/rich_title.mbt`、`docs/mobile-architecture-overview.md` 第 3.1/3.2/6 节。
- **被否替代方案**：(1) 换池时仅调 `invalidate_text_measurement` + `release_retired_shaped_texts`（已证伪：保留已采纳句柄导致旧池泄漏与新池违例）；(2) 直接在 `node.owner` 上反复 `remove_node` + `create_text_node` 而不设独立 `text_layout_scope`（长期重连易在父作用域累积已摘除节点的清理闭包）。
- **若错的返工后果**：导致四端重连轨迹出现旧池泄漏与新池 `violation_count > 0`，需返工协调器与宿主同步逻辑。

### D-05：四方引用计数共享 `ShapedTextId` 资源池（`platforms/shared/basis_text_pool.{h,c}`）
- **结论**：
  - 句柄范围严格限定 `1..2147483647`（`INT32_MAX`），回绕时跳过存活 ID。
  - 四方持有账本：`layout_held`（0/1）、`view_or_scene_held`（`int32_t` 计数器，支持多个原生视图/节点同时共享同一 `ShapedTextId` 并在分帧删除时精确递减）、`candidate_held`（`int32_t`）、`draw_in_flight`（`int32_t`）。
  - 仅当 `layout_held == 0 && view_or_scene_held == 0 && candidate_held == 0 && draw_in_flight == 0` 时调用 `destroy_fn` 物理释放底层对象（iOS `CFRelease` / Android 释放 `StaticLayout` 槽位 / C11 测试计数）。
  - 同帧替换顺序（含 `A -> B -> A`）：先 `stage_candidate` 对候选帧全部涉及 ID 增持 `candidate_held`；宿主校验并应用成功后，先对新采用视图执行 `view_acquire`，再对被替换/销毁视图执行 `view_retire`，随后 `end_candidate`；若宿主拒帧，`cancel_candidate` 仅释放 `candidate_held` 而绝不改动 `view_or_scene_held`；绘制期间通过 `begin_draw_flight` / `end_draw_flight`（支持异步票据）阻止早释。
- **理由**：直接承接 `prism_text_pool.{h,c}` 已验证的四方模型，并把 `scene_held` 升级为 `int32_t` 计数 `view_or_scene_held`，天然支持移动端多视图共享同一 `ShapedTextId` 的分帧删除语义。
- **证据位置**：`/Users/draco/Work/fluxionlab/prism/main/platforms/shared/prism_text_pool.{h,c}`、`docs/mobile-architecture-overview.md` 第 3.2 节。
- **被否替代方案**：仅用布尔 `view_held`（多视图共享同一 ID 时删除首个视图即误触发早释）。
- **若错的返工后果**：直接违反核心目标 2 的分帧删除与同帧 `A -> B -> A` 零早释不变量。

### D-06：四端共享代表性业务蓝图与确定性对账轨迹（`showcase_card_root`）
- **结论**：
  - 在 `src/ui/` 中定义可复用代表性三层以上嵌套卡片蓝图 `showcase_card_root`（`column` 根[响应安全区与深色模式] → `box` 圆角边框卡片[响应式 `bind_background`] → `row` 头部[`image` 异步头像 + `column` 纵向双行响应式文本 + `stack` 层叠角标] + `row` 操作栏[`button` Increment / `button` Toggle Color / `button` Toggle Details] + `mount_dynamic` 条件详情子树[含与按钮闭包自捕获句柄]），由 `src/ui_native/` 作为可替换业务根导出。
  - 在 `VirtualMobileHost`、C11 往返、iOS Simulator XCTest 与 Android API 35 模拟器四端回放同一确定性多步轨迹：初始挂载 → 空闲帧（断言 `0` 指令）→ 点击 Toggle Color（断言 `0` 布局/`0` 测量、仅目标背景更新）→ 点击 Increment（断言文本增量更新与旧段落退役）→ 异步图片尺寸回填 + 过时 `request_id` 丢弃 → 点击 Toggle Details 展开与收起 `mount_dynamic`（断言位置保序与子作用域清理）→ 变更安全区与深色模式 → 宿主拒帧回退重同步 → 宿主重连重物化 → 无下一帧直接销毁（断言 `is_clean()` 与四方池/视图表 `0` 残留）；另附四方池专项验证（共享 ID 分帧删除、同帧 `A -> B -> A`、在途绘制延迟释放）。
- **理由**：四端运行同一套业务树与确定性轨迹，消除手写测试夹具偏差，使跨端拓扑/坐标/文本/计数对账成为客观可机检契约。
- **证据位置**：Task 核心目标 1/2、编号要求 R-01..R-06。
- **被否替代方案**：每端各写一套不同样例 UI 各自断言（无法证明四端视图拓扑、frame 坐标与增量计数一致）。
- **若错的返工后果**：需统一四端测试轨迹（局限于测试代码）。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| R-01 | MoonBit 1.0 (`moonc v1.0.0-rc2`) 下 `..prop()..children(...).mount()` / `.handle()` 是否零警告编译且漏调 `.mount()` 被 `--deny-warn` 拒绝 | D-03 | 立项期最小实验 `E-01`（`evidence/d1/exp-e01-cascade.txt`）已在 `native`/`js`/`wasm-gc` 三后端验证通过，漏调 `.mount()` 报 `[4139]` | **已退休** |
| R-02 | 基线 `scripts/ci.sh` 在本机是否全绿，以及新增 `src/ui_wire`、`src/ui`、`src/ui_native` 与 `platforms/{ios_ui,android_ui}` 是否与 Phase 1 白名单门禁无冲突 | D-01 | 立项期实跑基线 `bash scripts/ci.sh`（1013s 7/7 全绿，`evidence/d0/baseline-ci.txt`）并审计 `ci.sh`/`test-moon.sh`/`test-host-failures.sh`/`check-jni.py`/`test-ios.sh` 确认零冲突 | **已退休** |
| R-03 | `@layout.LayoutEngine` 在 `stack` 绝对定位、`mount_dynamic` 兄弟插删及纯外观更新跳过计算时是否严格满足 `0` 冗余计算与 `is_clean()`（注：换池重连 `text_layout_scope` 结清已由立项实验 `E-02` 在真实 `@delta`+`@layout` 三后端验证通过，`evidence/d1/exp-e02-reconnect.txt`） | D-03, D-04, D-05 | 已在 **M-01**（三后端 `VirtualMobileHost`、`evidence/cycle-3/c3-verify.txt`）与 **M-02**（真实 `ui_native.a` + C11 四方池/往返 15 步黄金轨迹 69,407 字节 100% 一致与 ASan/UBSan 零泄漏，`evidence/cycle-4/c4-verify.txt`）联合实证关闭 | **已退休** |
| R-04 | 独立 iOS 工程 `platforms/ios_ui/BasisUI.xcodeproj` 编译 `iphoneos` + `iphonesimulator`（含 MoonBit runtime 4 单元与 `sys/random.h` 兼容头）并在本机模拟器运行 CoreText 采纳绘制 XCTest 是否零告警、单 `_moonbit_init` 且实测通过 | D-01, D-05, D-06 | 已在 **M-03**（`platforms/ios_ui/BasisUI.xcodeproj` 双 SDK 零警告构建、单 `_moonbit_init`、5/5 + 独立对抗 6/6 Simulator XCTest 全绿、真实 CoreText 与 `UIView` 15 步 69,407 字节黄金轨迹逐字节对账一致，`evidence/cycle-5/c5-verify.txt`）实证关闭 | **已退休** |
| R-05 | 本机无 Android SDK/NDK/JDK，独立工程 `platforms/android_ui/` 真实 `.so`（`arm64-v8a`/`x86_64`）编译、`StaticLayout` 复用与 API 35 模拟器 `connectedDebugAndroidTest` 仅能在远端 `ubuntu-24.04` CI 验证 | D-01, D-06 | 已在 **M-04 / Step 1**（本地 `scripts/check-ui-jni.py` + Clang 严格编译 + C11 mock-JNI ASan/UBSan 对抗，以及草稿 PR `#3` / run `49743190953` 远端 `ubuntu-24.04` API 35 模拟器双 ABI `.so` 单 `moonbit_init`、4 单元 + 5 实机测试与 15 步 69,407 字节真实 Android View 黄金对账首跑全绿，`evidence/cycle-6/c6-verify.txt`）实证关闭 | **已退休** |

## 5. 验收契约

### K-1：三端一致的任意深度可组合 `ViewCtx` 组件树竖切闭环（对应核心目标 1）
- **适用条件与结束依据**：适用于 `src/ui_wire/`、`src/ui/`、`src/ui_native/`、`platforms/shared/basis_ui_*.{h,c}`、`platforms/ios_ui/`、`platforms/android_ui/`。覆盖全部 8 类核心组件（`column`/`row`/`stack`/`box`/`text`/`button`/`image`/`mount_dynamic`）、9 种下行 opcode、7 种上行事件及三层以上嵌套卡片确定性轨迹；四端拓扑、frame 坐标、文本与分层计数 100% 匹配且无未决阻塞项时结束。
- **A 类命令清单与预期结果**：
  1. `moon check --deny-warn --target native ./src/ui_wire ./src/ui && moon check --deny-warn --target js ./src/ui_wire ./src/ui && moon check --deny-warn --target wasm-gc ./src/ui_wire ./src/ui` → 退出码 `0`，零警告（业务树零 `ignore(...)`）。
  2. `moon test --target native ./src/ui_wire ./src/ui && moon test --target js ./src/ui_wire ./src/ui && moon test --target wasm-gc ./src/ui_wire ./src/ui` → 退出码 `0`，全部测试通过、`failed=0`，纯背景色 `0` 布局/`0` 测量、空闲帧 `0` 指令。
  3. `bash scripts/test-ui-native.sh --c11-only` → 退出码 `0`，C11 严格 `-std=c11 -Wall -Wextra -Werror -Wswitch-enum` 编译链接与 `showcase_card_root` 轨迹对账通过、`failed=0`。
  4. `bash scripts/test-ios-ui.sh`（macOS / `macos-latest`）→ 退出码 `0`，`iphoneos` + `iphonesimulator` 构建通过、单 `_moonbit_init`、Simulator XCTest 全部编译用例通过且与 `VirtualMobileHost`/C11 逐帧对账一致。
  5. `BASIS_ANDROID=required bash scripts/build-android-ui.sh test`（远端 `ubuntu-24.04` API 35 模拟器；本机由 `python3 scripts/check-ui-jni.py` + Clang 替代）→ 退出码 `0`，`arm64-v8a`/`x86_64` `.so` 单 `moonbit_init`、API 35 View 层级/坐标/文本对账一致。
- **人口的权威来源**：`src/ui_wire/` 声明的全部下行 opcode 与上行事件枚举、`src/ui/` 声明的全部公开构建器与 `showcase_card_root` 确定性多步轨迹、`scripts/test-moon.sh` 发现的全部测试、`scripts/test-ui-native.sh` 执行的 C11/iOS/Android 轨迹步全集。
- **信任基**：MoonBit 1.0 编译器（`moonc v1.0.0-rc2`）、`fluxionlab/delta`、`fluxionlab/layout`、Apple CoreText/UIKit（iOS Simulator）、Android API 35 Views/`StaticLayout`（GitHub Actions 模拟器）及仓库既有门禁。
- **未知即失败**：任何未识别 opcode、非法/截断帧、NaN/负尺寸、未匹配轨迹步、未知/跳过的 XCTest 或 Android instrumentation 用例均判失败。
- **残余容忍**：`0`（摘自 Task「价值判断」）。
- **资格化方式**：正向验证四端全量轨迹一致 + 负向对照（`E-01` 漏调 `.mount()` 必被 `--deny-warn` `[4139]` 拒绝；非法/未知 opcode/截断帧必被 `ui_wire` 与 C11 解码器拒绝；零用例或篡改断言必被测试脚本拒绝）。
- **立项期真实切片运行**：
  - 切片 1（`E-01` 级联构建器三后端验证，含完整源码与命令）：`passed=3/3`（native/js/wasm-gc），`failed=0`，`unknown=0`，负向漏调 `.mount()` 拒收 `1/1`（`evidence/d1/exp-e01-cascade.txt`）。
  - 切片 2（基线 MoonBit 同构包 5 样本实测）：处理 `5` 个样本（`native/js/wasm-gc` `./src` + `native/js` `./src/app`，覆盖 `121` 个基线测试），`passed=5/5`（总计 `363` 次三后端测试运行全过），`failed=0`，`unknown=0`，实测单位成本中位数 **`97.8 ms`/样本**（范围 `62.1–1394.2 ms`，清单见 `evidence/d1/unit-costs.txt` 与 `evidence/d0/baseline-ci.txt`）。

### K-2：四方塑形文本资源池、拒帧恢复、重连与 Perceus RC 零泄漏生命周期闭环（对应核心目标 2）
- **适用条件与结束依据**：适用于所有文本塑形分配/采纳/退役、视图挂卸载、回调注册/清理、拒帧与宿主重连路径；全部故障与生命周期用例在四端通过且 `@delta`/`@layout` `is_clean()`、四方池 `active_count == 0 && violation_count == 0`、原生视图表 `0` 残留时结束。
- **A 类命令清单与预期结果**：
  1. `moon test --target native ./src/ui && moon test --target js ./src/ui && moon test --target wasm-gc ./src/ui` → 退出码 `0`，涵盖拒帧回退、换池重连（`text_layout_scope` 替换）、回调自捕获 `ViewHandle` 卸载清理、过期父作用域中止、无下一帧销毁 `is_clean()`。
  2. `bash scripts/test-ui-native.sh --c11-only` → 退出码 `0`，涵盖 `basis_text_pool` 共享 ID 分帧删除、同帧 `A -> B -> A`、在途绘制延迟释放、拒帧 `cancel_candidate`、重连双池零违例及无下一帧销毁后 `active_count == 0 && violation_count == 0`。
  3. `bash scripts/test-ios-ui.sh` 与远端 `BASIS_ANDROID=required bash scripts/build-android-ui.sh test` → 退出码 `0`，双端验证拒帧、重连与无下一帧销毁后原生视图表与四方池 `0` 残留、`0` 早释。
- **人口的权威来源**：四方池全部状态转移（4 持有方 × 增持/释放 + 拒帧取消 + 异步绘制票据 + 同帧 `A -> B -> A` + 分帧删除 + ID 回绕）及 `src/ui/` 全部组件回调槽位与作用域生命周期路径。
- **信任基**：`@delta.Runtime::diagnostics().is_clean()`、`@layout.LayoutEngine::diagnostics().is_clean()`、C11 池计数与 `destroy_fn` 钩子、iOS `CFRelease`/dealloc 追踪与视图表计数、Android ViewGroup 子视图计数与 `StaticLayout` 池计数。
- **未知即失败**：任何非零残余计数、提前物理释放、重复释放、违例计数 `> 0`、或遗漏的生命周期用例均判失败。
- **残余容忍**：`0`（摘自 Task「价值判断」）。
- **资格化方式**：在四端正向跑通全部生命周期用例，并包含针对早释/违例释放/过时 `request_id`/已销毁父作用域的负向检测断言。
- **立项期真实切片运行**：
  - 切片 1（`E-02` 真实 `@delta` + `@layout` 换池重连最小实验）：三后端（`native`/`js`/`wasm-gc`）12 次连续换池重连与无下一帧销毁，`passed=3/3`，`failed=0`，`unknown=0`（`evidence/d1/exp-e02-reconnect.txt`）。
  - 切片 2（基线生命周期与 C11 往返 6 样本实测）：处理 `6` 个样本（`src/upstream_contract_test.mbt` + `_build/hosts/{counter,pairs,windowed,article,canvas}/roundtrip`），`passed=6/6`，`failed=0`，`unknown=0`，实测单位成本中位数 **`28.5 ms`/样本**（范围 `13.0–73.6 ms`，清单见 `evidence/d1/unit-costs.txt` 与 `evidence/d0/baseline-ci.txt`）。

### K-3：既有回归 100% 保全与三平台 PR+CI 合入 `main`（对应核心目标 3）
- **适用条件与结束依据**：适用于全仓代码、`.mbti` 接口、Phase 1 既有 20 余项门禁与 Phase 2 新增门禁；本机完整 `bash scripts/ci.sh` 全绿、`gh pr checks composable-viewctx-spine --watch` 三作业全绿并合入 `main`、验收者在 `origin/main` 干净克隆复验全绿时结束。
- **A 类命令清单与预期结果**：
  1. `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` → 退出码 `0`，零接口漂移。
  2. `bash scripts/ci.sh` → 退出码 `0`，7/7 阶段全绿（含 `test-native-hosts.sh` 末尾的 `test-ui-native.sh`、`test-host-failures.sh` 及 `.deps/*` 零污染）。
  3. `gh pr checks composable-viewctx-spine --watch` → `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35 模拟器）三作业全绿，随后 `gh pr merge composable-viewctx-spine --merge`。
- **人口的权威来源**：`scripts/ci.sh` 7 个阶段发现的全部包、全部 `.mbti`、全部 Phase 1+2 原生测试与负向测试，以及 `.github/workflows/ci.yml` 矩阵全部 3 个作业（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04`）。
- **信任基**：仓库既有 `scripts/ci.sh`、`scripts/test-host-failures.sh` 与 GitHub Actions CI 工作流。
- **未知即失败**：任何未追踪或漂移 `.mbti`、编译警告、`test-host-failures.sh` 失败、上游 `.deps/*` 污染、或任一 CI 作业缺失/失败均判失败。
- **残余容忍**：`0`（摘自 Task「价值判断」）。
- **资格化方式**：`scripts/test-host-failures.sh` 已内置全套负向变异资格化测试（基线全部拒绝生效）。
- **立项期真实切片运行**：
  - 切片 1（快速本地门禁 5 样本实测）：处理 `5` 个样本（`moon fmt --check`、`moon check --deny-warn` 三后端、`test-native-host-gate.sh`），`passed=5/5`，`failed=0`，`unknown=0`，实测单位成本中位数 **`23.2 ms`/样本**（范围 `11.3–279.1 ms`，见 `evidence/d1/unit-costs.txt`）。
  - 切片 2（全仓 `bash scripts/ci.sh` 完整实测）：`7/7` 阶段全绿（`passed=7`，`failed=0`，`unknown=0`，总墙钟 **`1013 s`**，含 `121×3` MoonBit 测试、6 套 C11 往返、5 套 iOS XCTest 与 `test-host-failures.sh`，见 `evidence/d0/baseline-ci.txt`）。

## 6. 圈计划

| 里程碑 | 状态 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|
| M-01 同构核心竖切（`src/ui_wire/` + `src/ui/` + `VirtualMobileHost`） | 已完成 | R-01, R-02, R-03 | 无 | R-03（部分） | `m01_missing_checks(down)` | 2 |
| M-02 Native ABI + C11 四方文本池与通用协议往返 | 已完成 | R-04 | M-01 | R-03 | `m02_missing_checks(down)` | 1 |
| M-03 iOS UIKit 通用 `ViewRegistry` + CoreText + XCTest | 已完成 | R-05 | M-02 | R-04 | `m03_missing_checks(down)` | 1 |
| M-04 Android `ViewRegistry` + 全门禁接入 + PR+CI 合入 `main` | 已完成 | R-06, R-07 | M-03 | R-05 | `m04_missing_checks(down)` | 2 |

### M-01：同构核心竖切主干（`src/ui_wire/` + `src/ui/` + `VirtualMobileHost`）
- **可观察结果**：零 `ignore(...)` 的 `.mount()`/`.handle()` `ViewCtx` 构建器在 `native`/`js`/`wasm-gc` 三后端端到端驱动三层以上嵌套卡片蓝图 `showcase_card_root` 与 `VirtualMobileHost`，完成增量挂载、纯背景色 `0` 布局/`0` 测量、空闲帧 `0` 指令、点击递增文本、`mount_dynamic` 位置保序显隐、异步图片尺寸回填与过时请求号丢弃、安全区与深色模式响应、拒帧回退重同步、重连重物化、回调自捕获 Perceus RC 零泄漏与无下一帧销毁 `is_clean()`。
- **验收命令**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon fmt --check ./src README.mbt.md`
  - `moon check --deny-warn --target native ./src/ui_wire ./src/ui && moon check --deny-warn --target js ./src/ui_wire ./src/ui && moon check --deny-warn --target wasm-gc ./src/ui_wire ./src/ui`
  - `moon test --target native ./src/ui_wire ./src/ui && moon test --target js ./src/ui_wire ./src/ui && moon test --target wasm-gc ./src/ui_wire ./src/ui`
  - `git diff --name-only origin/main -- src/app src/basis.mbt src/button_native platforms scripts` 核验 Phase 1 文件零改动。
- **进度量与初值**：`m01_missing_checks(down)`（统计 M-01 4 项核心能力清单未完成数：`[1] ui_wire 9下行+7上行+负向校验`, `[2] ui ViewCtx 8组件零ignore+子作用域+回调清零`, `[3] 协调器增量/拒帧/重连/异步图/环境+VirtualMobileHost`, `[4] 三后端边界与确定性黄金轨迹导出`，初值 `4`）。
- **量反映不了的完成条件**：所有公开函数带完整类型、无 `NaN` 存入带 `Eq` 结构、`.deps/*` 零污染、三后端零编译警告。
- **初始步划分**：
  - **M-01 / Step 1**：实现 `src/ui_wire/`（全部 9 下行指令 + 7 上行事件编解码与严格校验）及 `src/ui/` 核心（`ViewCtx`、8 种组件与 `.mount()`/`.handle()`、独立子作用域、回调 `on_cleanup` 置 `None`、增量协调器、`VirtualMobileHost`、`showcase_card_root` 与端到端竖切测试），更新 `.mbti`，三后端 `--deny-warn` 检查与测试全绿。
  - **M-01 / Step 2**：补全 `src/ui_wire/` 负向截断/非对齐/NaN/未知 opcode 测试与 `src/ui/` 对抗边界测试（回调自捕获 `ViewHandle` 零泄漏、过时图片 `request_id`、销毁中父作用域、`ReorderChildren`、动态分支位置保序、安全区/深色模式、无下一帧销毁、导出四端通用确定性轨迹断言），三后端全绿并标 M-01 `待审`。

### M-02：Native C-ABI 导出（`src/ui_native/`）+ 共享 C11 协议与四方 `ShapedTextId` 池
- **可观察结果**：`src/ui_native/` 构建出单一 `foreign_library` 归档（`moonbit_init` 恰好 `1` 个）；`platforms/shared/basis_text_pool.{h,c}` 实现四方引用计数池（`1..2147483647`）；`platforms/shared/basis_ui_wire.{h,c}`、`basis_ui_host.{h,c}` 与 `basis_ui_roundtrip.c` 以 `-std=c11 -Wall -Wextra -Werror -Wswitch-enum` 编译链接运行，覆盖 `showcase_card_root` 完整轨迹与 `VirtualMobileHost` 逐帧对账 100% 一致，并覆盖共享 ID 分帧删除、同帧 `A -> B -> A`、在途绘制延迟释放、拒帧、重连双池隔离与无下一帧直接销毁后 `active_count == 0 && violation_count == 0`。
- **验收命令**：
  - `bash scripts/update-mbti.sh && moon fmt --check ./src README.mbt.md`
  - `moon check --deny-warn --target native ./src/ui_native && moon build --target native --release ./src/ui_native`
  - `bash scripts/test-ui-native.sh --c11-only`（验证单 `moonbit_init`、严格 C11 编译、往返运行及与 `VirtualMobileHost` 轨迹对账脚本全绿）。
- **进度量**：`m02_missing_checks(down)`（`[1] ui_native 导出与单 moonbit_init`, `[2] basis_text_pool 四方账本`, `[3] basis_ui_wire/host C11 解码与对账`）。
- **初始步划分**：
  - **M-02 / Step 1**：实现 `src/ui_native/`、`platforms/shared/basis_text_pool.{h,c}`、`basis_ui_wire.{h,c}`、`basis_ui_host.{h,c}`、`basis_ui_roundtrip.c`、轨迹对账脚本与 `scripts/test-ui-native.sh`（C11 路径），更新 `.mbti`，验证严格 C11 编译、单 `moonbit_init` 与全部对账/生命周期断言通过，标 M-02 `待审`。

### M-03：iOS UIKit 通用 `ViewRegistry` 与 CoreText 采纳绘制 + Simulator XCTest
- **可观察结果**：独立工程 `platforms/ios_ui/BasisUI.xcodeproj` 零警告构建 `iphoneos`（`CODE_SIGNING_ALLOWED=NO`）与 `iphonesimulator`（单 `_moonbit_init`），并在本机 iOS Simulator 运行 `BasisUIHostTests` XCTest，回读真实 `UIView` 层级、`frame`、`backgroundColor`、`cornerRadius`、`accessibilityLabel`、CoreText 采纳 `CTLineRef` 渲染文本与四方池归零，与 `VirtualMobileHost`/C11 逐帧 100% 一致；`platforms/ios/` 零改动。
- **验收命令**：
  - `bash scripts/test-ios-ui.sh`（验证 `iphoneos` + `iphonesimulator` 构建、单 `_moonbit_init`、XCTest 发现全部编译方法且 `passed == total && runtimeWarnings == 0`、轨迹与 C11 逐帧对账一致）。
  - `git diff --name-only origin/main -- platforms/ios scripts/test-ios.sh` 为空。
- **进度量**：`m03_missing_checks(down)`（`[1] ios_ui 工程与双 SDK 构建`, `[2] UIView ViewRegistry + CoreText 采纳绘制`, `[3] Simulator XCTest 轨迹对账与零泄漏`）。
- **初始步划分**：
  - **M-03 / Step 1**：实现 `platforms/ios_ui/`（`BasisUI.xcodeproj`、通用 `UIView` 注册表、CoreText 采纳绘制视图、按钮/图片/环境适配、`BasisUIHostTests`）与 `scripts/test-ios-ui.sh`，接入 `scripts/test-ui-native.sh`，本机实跑全绿并标 M-03 `待审`。

### M-04：Android Views 通用 `ViewRegistry` + 全门禁接入 + 三平台 PR+CI 合入 `main`
- **可观察结果**：
  - `platforms/android_ui/` 实现独立 JNI `bridge_ui.c` + `UiNative.java` + 自定义精确布局 `ViewGroup` 通用注册表 + `StaticLayout` 采纳复用 + JUnit 单测 + API 35 instrumentation tests；本地 `scripts/check-ui-jni.py` 与 Clang `-std=c11 -Wall -Wextra -Werror` 通过；
  - `scripts/test-ui-native.sh` 接入 `scripts/test-native-hosts.sh` 末尾；
  - 合并最新 `origin/main`，本机完整 `bash scripts/ci.sh`（Phase 1 + Phase 2 + `test-host-failures.sh`）零警告全绿；
  - PR 经 `gh pr checks composable-viewctx-spine --watch` 三作业（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` Android API 35 模拟器）全部通过并执行 `gh pr merge composable-viewctx-spine --merge`（不传 `--delete-branch`），验收者在 `origin/main` 干净克隆上完成终验。
- **验收命令**：
  - Step 1：`bash scripts/test-ui-native.sh` + 草稿 PR 远端 `ubuntu-24.04` Android API 35 模拟器作业全绿。
  - Step 2：`bash scripts/ci.sh` 本机全绿 + `gh pr checks composable-viewctx-spine --watch` 三作业全绿 + `gh pr merge composable-viewctx-spine --merge` + 验收者于 `origin/main` 干净克隆复验。
- **进度量**：`m04_missing_checks(down)`（`[1] android_ui 工程与本地 JNI 校验`, `[2] 远端 API 35 模拟器通过`, `[3] 本机全量 ci.sh 通过`, `[4] PR 三作业全绿合入 main`）。
- **初始步划分**：
  - **M-04 / Step 1**：实现 `platforms/android_ui/`、`scripts/check-ui-jni.py`、`scripts/build-android-ui.sh`、补全 `scripts/test-ui-native.sh` 并追加调用到 `scripts/test-native-hosts.sh` 末尾；本地跑通 `scripts/test-ui-native.sh`，推送分支并开启草稿 PR（`gh pr create --draft --base main --head composable-viewctx-spine --fill`），等待远端 CI 特别核验 `ubuntu-24.04` Android API 35 模拟器作业全绿（若有远端编译/测试错误在本步修绿）。
  - **M-04 / Step 2**：执行 `git fetch origin && git merge --no-edit origin/main`，本机运行完整 `bash scripts/ci.sh` 确认 Phase 1+2 及 `test-host-failures.sh` 零警告全绿，推送后转正 PR（`gh pr ready composable-viewctx-spine`），轮询等待 `gh pr checks composable-viewctx-spine --watch` 三作业全绿后 `gh pr merge composable-viewctx-spine --merge`（不删分支），标 M-04 `待审`。

## 7. 估算与硬预算

- **总圈数估算**：`C = 8`（基础规划 `M-01=2 + M-02=1 + M-03=1 + M-04=2 = 6` 圈 + 预留 `2` 圈用于双端原生/Android 远端 CI 返工缓冲；下一次核对点：M-01 结束时以实测单步墙钟与验收耗时校准）。
- **基于契约实测单位成本的推导与假设**：
  - **K-1 同构验证成本（实测）**：基线 5 样本实测中位数 **`97.8 ms`/样本**（`62.1–1394.2 ms`，见 `evidence/d1/unit-costs.txt`），M-01 两步（Step 1 协议+核心构建器+协调器，Step 2 边界与对抗测试）在单步验证耗时 `<5 s`，验收固定成本极低，适合拆成 2 步控制单次工作者上下文长度并把返工控制在半里程碑内。
  - **K-2 C11 往返与生命周期验证成本（实测）**：基线 6 样本实测中位数 **`28.5 ms`/样本**（`13.0–73.6 ms`，见 `evidence/d1/unit-costs.txt`），加上 `moon build --target native --release` 约数秒，M-02（`src/ui_native/` + `basis_text_pool` + `basis_ui_wire/host/roundtrip`）合并为 1 步，避免重复建干净克隆的固定开销。
  - **K-3 本地快速门禁与全量 CI 成本（实测）**：本地快速门禁 5 样本中位数 **`23.2 ms`/样本**，而全仓 `bash scripts/ci.sh`（含 6 套 Phase 1 iOS Simulator XCTest + `test-host-failures.sh`）实测 **`1013 s`（~16.9 min）**；由此推算单套独立 iOS Simulator XCTest（M-03 `scripts/test-ios-ui.sh`）约 `60–150 s`（假设：按 5 套 Phase 1 XCTest 在 1013s 中的均值推导），故 M-03 设为 1 步；M-04 拆为 2 步（Step 1 Android 工程 + 草稿 PR 远端 API 35 验证，Step 2 合并 `origin/main` + 运行一次完整 `1013 s` 本机 `ci.sh` + PR 三作业全绿合入），避免重复支付 `1013 s` 全量 CI 固定成本。
  - **工作者与远端 CI 墙钟（假设）**：本仓尚无 Phase 2 历史终止总结实测值，假设每步工作者墙钟 `10–20 min`、GitHub Actions 三作业（含 Android API 35 模拟器）每轮 `10–18 min`。
- **硬预算**：
  - 付费验证上限：`0 美元`（已用量 `0 美元`，来源：Task「价值判断」）。
  - 残余容忍：`0`（来源：Task「价值判断」）。
  - 无用户指定的硬圈数或墙钟上限；超出 `C` 不自动触发停止。

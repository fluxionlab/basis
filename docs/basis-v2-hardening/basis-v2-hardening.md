```text
status: 已完成
design-round: 0/3
cycle: 6/6
current-milestone: M-04
milestones: 4/4
risks: 4/4
progress: m04_missing_checks(down): 5, 0 || 4, 2, 0 || 4, 2, 0 || 3, 0
reentries: 0
next-step: 已完成
```

# 设计文档：basis-v2-hardening

## 1. 背景与基线

- **仓库与分支**：隔离 worktree `/Users/draco/Work/fluxionlab/basis/basis-v2-hardening`，分支 `basis-v2-hardening`（从 `main` 切出）。
- **起始基线提交**：`8c3b317cfb42d19342859b16e72f1860dcaee4d7`，工作树干净。
- **上游只读依赖与工具链**：
  - `.deps/delta`：`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`（工作树干净；但 `.github/workflows/ci.yml` L31 仍锁定旧提交 `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`）
  - `.deps/layout`：`aa7a0a9256890d2c204b3a7a5b3a4c9bd69b9bea`（工作树干净）
  - `.deps/locus`：`116f929ff7db6be05f254072a23500578aa8f9cd`（工作树干净）
  - 工具链：`moonc v1.0.0-rc2+ca74ebe6d`、`moon 0.1.20261207`、`node v26.13.0`、macOS Clang 与 Xcode iOS Simulator（本机无 Android SDK/NDK，Android 真库与 API 35 模拟器由 GitHub Actions `ubuntu-24.04` 作业覆盖）。
- **基线切片实测**（证据：`evidence/d0/baseline-slice.txt`、`evidence/d0/repo-facts.txt`、`evidence/d0/exp-r02-compatibility.txt`）：
  - `python3 scripts/check-ui-facade.py`（5 样本中位 `0.032s`）：通过，`ui_values=17 ui_types=33 ui_methods=359 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`。
  - `python3 scripts/check-ui-facade.py --self-test-mutations`（`0.03s`）：通过，`mutations_rejected=10`。
  - `bash scripts/test-moon.sh --target native ./src ./src/app ./src/button_native ./src/ui_wire ./src/ui ./src/ui_demos ./src/ui_native`（`8.78s`）：全量通过。
  - `bash scripts/test-ui-native.sh --c11-only`（`12.55s`）：通过，`moonbit_init=1 exports=9 callbacks=5`，C11 Release 200 轮 `rss_stable=1 clean=1`，Q-01/Q-02/Q-03 三份黄金 `exact_match=1`，ASan/UBSan `clean=1`。
  - `python3 scripts/check-ui-jni.py` + `clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum`（`0.12s`）：通过，`methods=36 callbacks=4 failed=0 unknown=0`。
- **Phase 1 锁定隔离红线**：严禁修改 `src/app/`、`platforms/ios/`、`platforms/android/`、`platforms/shared/{basis,canvas,editor}.h`、Phase 1 既有 `scripts/check-*.py`、`scripts/test-host-failures.sh` 或 `.deps/{delta,layout,locus}`。

## 2. 目标与完成定义

| 核心目标 / 编号要求 | 承重关系 | 确立方式（均属 A 类外部可执行判定器） |
|---|---|---|
| 核心目标 1 / `R-01` | 承重：核心目标 1 | `.github/workflows/ci.yml` `@delta` 默认 `ref` 精确等于 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e` 并在三平台远端 CI 检出通过（契约 `K-1`、`K-3`） |
| 核心目标 1 / `R-02` | 承重：核心目标 1 | `BasisUIHost.mountDefaultRoot` 不调用 `nativeSelectRoot`，`BasisUIActivity.mountIfNeeded()` 改调 `mountDefaultRoot`，`BasisUIHostInstrumentedTest` 新增 API 35 测试验证启动不覆盖预选/默认 `active_root`（契约 `K-1`、`K-3`） |
| 核心目标 1 / `R-03` | 承重：核心目标 1 | `build-ui-root.sh`（注释/字符串剥离 + 8 子包映射正负测试）、`build-android-ui.sh --custom-root` 与默认重建校验、`check-ui-facade.py` 双向方法相等 + `// private fields` & 字段禁词 + 字符串字面量感知 `ignore(` + `endurance_demo.mbt` 移入 `required` + 扩展 `--self-test-mutations`、`core.mbt` 7 个 `EffectHandle?` 清空与 `UiApp::is_clean()` 补齐、`endurance_demo.mbt` 增补自捕获诱饵后三后端与 C11 200 轮 RSS/ASan 全绿（契约 `K-1`） |
| 核心目标 2 / `R-04` | 承重：核心目标 2 | `SetBoxStyle` offset `+52` 复用为 `flags`（`BOX_STYLE_FLAG_POINTER_EVENTS=1`，未知位拒绝），同步四宿主；iOS `BasisUINodeView` 与 Android `NodeView` 真实原生触摸触发普通 `box.on_pointer(...)` 且无监听容器保持穿透；三份黄金保持 `exact_match=1`（契约 `K-2`） |
| 核心目标 2 / `R-05` | 承重：核心目标 2 | 普通 `scroll_view` `UiApp::scroll_to` 钳制至 `[0.0, max(0.0, content - viewport)]`；iOS `BasisUIScrollView` 禁用轴锁定；Android `ScrollNodeView` 支持 `horizontal(true)` 原生横向触控与程序化滚动；同构/iOS/Android 新增横向与越界测试全绿（契约 `K-2`） |
| 核心目标 2 / `R-06` | 承重：核心目标 2 | iOS/Android `applyTextInputProps` 在非隔离子树且 `wantFocused=true` 获焦失败或 `FLAG_FULL_SYNC` 后未持焦时，安装保护期结束后主动上发 `TextInputFocus(false)`，防失焦行滞留 `virtual_list` `pinned`（契约 `K-2`） |
| 核心目标 2 / `R-07` | 承重：核心目标 2 | iOS `BasisUIMultilineTextFieldView` 可见占位 `UILabel` XCTest 验证；`src/ui/builders.mbt` 补齐 7 个对称 `bind_*` 方法（`ui_methods: 359 -> 366`），`update-mbti.sh` 零漂移且 `check-ui-facade.py` 双向校验全绿（契约 `K-2`） |
| 核心目标 3 / `R-08` | 承重：核心目标 3 | iOS `setA11yIsolated:YES` 同步 `userInteractionEnabled = NO`（解封时 `BasisUIBottomSheetView` 恢复为 `isOpen`）且 `false -> true` 时释放子树活跃 `firstResponder`；Android `NodeView` 隔离态 `dispatchTouchEvent` 返回 `false`、`FOCUS_BLOCK_DESCENDANTS` 且释放/重定向活跃 `EditText` 焦点；保留逻辑焦点标记且 Q-03 19 步黄金 `exact_match=1`（契约 `K-3`） |
| 核心目标 3 / `R-09` | 承重：核心目标 3 | Android `findInteractiveBackTarget` 跳过 `isA11yIsolated()` 且仅选 `canPop()`（`depth > 1`）的 `NavStackNodeView` 或打开态 `BottomSheetNodeView`；`BasisUIActivity` 按需注册/注销 `OnBackAnimationCallback`（契约 `K-3`） |
| 核心目标 3 / `R-10` | 承重：核心目标 3 | 四宿主（`VirtualMobileHost`、`basis_ui_host.c`、iOS、Android）统一按父容器下存活打开态 `BottomSheet` 聚合重算兄弟 `a11y_isolated`（覆盖卸载、双抽屉关一、打开期 `InsertChild`/`ReorderChildren`），关闭恢复焦点按 `viewId` 升序遍历全部解封兄弟子树（契约 `K-3`） |
| 核心目标 3 / `R-11` | 承重：核心目标 3 | 增量新增 `basis_ui_reconnect_ext`（保留 `basis_ui_reconnect` 包装，同步 `basis_ui_host.c`/`basis_ui_roundtrip.c` 调用、`check-ui-abi.py`、`UiNative.java`/`bridge_ui.c`/`check-ui-jni.py`）与 Android `BasisUIHost` 动态 `scale` 同步；`validate_locus_wire_v1` 细粒度校验对齐 C11 + `SoftwareCanvasBacking` `16384` 上限饱和；`CanvasPrepareContext::measure_and_attach_text` 入口先查 `self.canvas.scene.contains(node)`（契约 `K-3`） |
| 核心目标 1–3 / `R-12` | 承重：核心目标 1、2、3 | 本机 7/7 `bash scripts/ci.sh` 全绿、Phase 1 与 `.deps/*` 零污染、`PR+CI` 三作业全绿合入 `main`、验收者在 `origin/main` 干净克隆上复验通过（契约 `K-1`、`K-2`、`K-3`） |

**完成定义**：全部核心目标契约（`K-1`、`K-2`、`K-3`）全部通过，全部风险（`R-01..R-04`）均标 `已退休`，全部里程碑（`M-01..M-04`）均标 `已完成`，分支已通过三平台绿灯 PR 合入 `main` 并经 `origin/main` 干净克隆终验。

## 3. 决定登记

- **D-01（`SetBoxStyle` 指针监听标志位零破坏复用方案，对应 `R-04`）**：
  - **结论**：复用 `SetBoxStyle` 记录 offset `+52` 的 4 字节保留字为 `flags`（`BOX_STYLE_FLAG_POINTER_EVENTS = 1`，有效掩码 `BOX_STYLE_FLAGS_VALID_MASK = 1`；任何未知位继续拒绝）。`WireBoxStyle` 增加带默认值的 `pointer_events : Bool = false` 字段与访问器；`UiCore::attach_pointer_handler` 设置 `rec.visual.pointer_events = true` 并标脏 `dirty_box_styles`；编码时若为 `false` 写 `0`，若为 `true` 写 `1`。
  - **理由**：记录总长度与所有字段偏移完全不变，且对不监听容器指针事件的全部既有 Q-01/Q-02/Q-03 黄金视图（`exp-r02-compatibility.txt` 实证 `0` 处非画布 `on_pointer`）保持 100% 字节一致。
  - **证据位置**：`evidence/d0/exp-r02-compatibility.txt`、`src/ui_wire/codec.mbt` L752–767 & L1068–1070、`platforms/shared/basis_ui_wire.c` L483–486。
  - **被否替代方案**：新增独立下行 opcode（会改变 opcode 表与四端解码器分发，且增加每帧多余记录开销）。
  - **错了的返工后果**：若错选新 opcode 或改变记录长度，会破坏四端解码器与黄金字节兼容性，导致 `M-02` 跨端返工。

- **D-02（Android `ScrollNodeView` 横向滚动与 iOS 禁用轴锁定方案，对应 `R-05`）**：
  - **结论**：
    1. 在 `src/ui/core.mbt` `UiApp::scroll_to` 中，对非 `virtual_list` 的普通 `scroll_view`，依据该节点已提交 `LayoutFrame` 的视口尺寸与 `ScrollState` 的 `content_width`/`content_height` 及 `horizontal_enabled`/`vertical_enabled` 开关，将目标偏移钳制到 `[0.0, max(0.0, content - viewport)]`（禁用轴强制钳制为 `0.0`）；并在帧布局求解后当 `content_size` 更新时同样确保偏移落在合法区间。
    2. 在 iOS `BasisUIScrollView` 中，按 `horizontal`/`vertical` 开关配置禁用轴内容尺寸与偏移锁定（`!horiz` 时 `x = 0`，`!vert` 时 `y = 0`；在 `applyScrollProps`、`setScrollOffset` 与 `scrollViewDidScroll` 中强制钳制禁用轴为 `0`）。
    3. 在 Android `ScrollNodeView` 中，保持 `InnerScrollView extends ScrollView` 及 `getInnerScrollView()` 公开返回类型不变，在 `InnerScrollView` 内实现 `horizontalEnabled`/`verticalEnabled` 感知的 `scrollTo(int x, int y)` 双轴钳制（覆盖 `ScrollView.scrollTo` 以精确支持横向/纵向/双轴边界与禁用轴归零）以及 `onInterceptTouchEvent` / `onTouchEvent` 原生横向触控拖拽（尊重 `touchSlop`、`disallowIntercept`、`canvasPreemptCount`，并在 `!verticalEnabled` 时禁止纵向滚动），确保既有纵向滚动、`virtual_list` 与 15 个 Android 测试零破坏。
  - **理由**：既满足原生横向触控与程序化滚动，又避免替换 `ScrollView` 基类导致 `BasisUIHostInstrumentedTest` 与既有手势仲裁代码大面积返工。
  - **证据位置**：`platforms/android_ui/.../BasisUIViews.java` L648–830、`platforms/ios_ui/BasisUIViews.m` L490–580、`src/ui/core.mbt` L2711–2745。
  - **被否替代方案**：在运行时动态切换 `ScrollView` / `HorizontalScrollView` 两个内部子视图（会导致子视图重挂、焦点与 `ComposingSpan` 丢失，并破坏 `getInnerScrollView()` 契约）。
  - **错了的返工后果**：若破坏 `getInnerScrollView()` 或纵向 `virtual_list` 惯性/锚点，将导致 `M-02` Android CI 全线回归失败。

- **D-03（焦点失败修正与隔离态焦点解绑的协同契约，对应 `R-06`、`R-08`）**：
  - **结论**：
    1. **焦点修正（`R-06`）**：在 iOS `BasisUITextInputNodeView::applyTextInputProps...` 与 Android `EditTextNodeView::applyTextInputProps...` 中，当 `(isFullSync || basisVersion >= localVersion)` 且 `wantFocused == true` 且 `![self isInIsolatedSubtree]` 时，尝试原生获焦（`becomeNativeFirstResponder` / `requestFocus`）后，若实际未持焦（`!isNativeFirstResponder` / `!innerEditText.isFocused()`），记下 `needsFocusCorrection = true`；在安装保护期结束（`_installing = NO` / `installing = false`）后立即主动上发 `dispatchTextInputFocus(..., false)`（同时保持 `_lastFocused = NO`），使 MoonBit 协调器清除 `ti.focused` 并解除 `virtual_list` 的无效 `pinned` 状态。
    2. **隔离态阻断与焦点解绑（`R-08`）**：
       - iOS `BasisUINodeView::setA11yIsolated:` 在 `YES` 时置 `accessibilityElementsHidden = YES` 且 `userInteractionEnabled = NO`（`NO` 时恢复 `userInteractionEnabled = YES`，`BasisUIBottomSheetView` 重写或联动恢复为 `isOpen`）；当状态由 `NO -> YES` 转换时，先置 `_a11yIsolated = YES`，再遍历自身及所有后代 `BasisUITextInputNodeView`，对当前持有原生 `firstResponder` 者在 `_installing = YES` 保护下保留 `_lastFocused = YES` 并调用 `resignNativeFirstResponder`（不触发虚假失焦事件）。
       - Android `NodeView::setA11yIsolated:` 在 `true` 时设 `IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS` 与 `setDescendantFocusability(FOCUS_BLOCK_DESCENDANTS)`，并在 `dispatchTouchEvent` 开头若 `a11yIsolated` 为真直接返回 `false`；`false` 时恢复 `FOCUS_AFTER_DESCENDANTS`（与原可访问性）；当由 `false -> true` 转换时，遍历自身及后代 `EditTextNodeView`，对当前 `innerEditText.isFocused()` 者在 `installing = true` 保护下保留 `lastFocused = true` 并将原生焦点移至 `RootContainerView`（或 `clearFocus()`）。
       - 因为双端 `captureLiveSnapshot` 在 `isInIsolatedSubtree` 时均返回 `_lastFocused` / `lastFocused`（`exp-r02-compatibility.txt` 已验证），该方案同时实现「原生键盘/焦点立即解绑」与「Q-03 19 步黄金快照 100% 逐字节一致 + 弹栈/关抽屉后精确恢复原生焦点」。
  - **理由**：彻底消除 `R-06` 与 `R-08` 之间的潜在冲突（隔离态不误报焦点修正，非隔离态获焦失败立即上报修正）。
  - **证据位置**：`evidence/d0/exp-r02-compatibility.txt`、`platforms/ios_ui/BasisUIViews.m` L108–111 / L907–930 / L1208 / L1480、`platforms/android_ui/.../BasisUIViews.java` L265–271 / L1303。
  - **被否替代方案**：在隔离态向 MoonBit 上报 `TextInputFocus(false)`（会抹除保存焦点并直接破坏 Q-03 19 步黄金快照与恢复语义）。
  - **错了的返工后果**：若隔离态触发误失焦事件，将破坏 Q-03 黄金测试并在 `M-03` 引起双端返工。

- **D-04（四宿主统一父容器多 `BottomSheet` 聚合隔离与多兄弟焦点恢复，对应 `R-10`）**：
  - **结论**：在 `VirtualMobileHost`（`src/ui/virtual_host.mbt`）、C11 共享宿主（`platforms/shared/basis_ui_host.c`）、iOS（`BasisUIHost.m` / `BasisUIViews.m`）与 Android（`BasisUIHost.java` / `BasisUIViews.java`）四端统一引入「按父容器聚合重算兄弟 `a11y_isolated`」函数：
    - 给定父容器，扫描其全部存活直接子视图，判断是否存在至少一个 `BottomSheet` 满足 `sheet_open && modal_a11y_isolate`（即 `isActivelyIsolatingSiblings`）；
    - 对父容器的每个直接子视图：若其自身是活跃隔离态的 `BottomSheet`，其 `a11y_isolated = false`；否则其 `a11y_isolated = has_any_isolating_sheet`（注意：若父容器本身是 `NavigationStack`，按 `NavigationStack` 的 `active_page` 规则处理，不互相覆盖）。
    - 在以下全部事件发生后触发该父容器聚合重算：`SetNavOverlayProps`（`BottomSheet`）、`InsertChild`、`RemoveChild`、`ReorderChildren`、`DestroyView`（对被删视图的原父容器重算）。
    - 当 `BottomSheet` 关闭且带 `NAV_FLAG_RESTORE_FOCUS`、且同父容器不再有其他活跃隔离态 `BottomSheet` 时，按 `viewId` 升序遍历该父容器下**全部**解封兄弟子树，依次调用 `restoreSavedFocusInSubtree`，并向首个解封兄弟发送屏幕变化无障碍通知。
  - **理由**：以单一聚合不变量取代零散的增删补丁，四端行为 100% 同构，杜绝卸载、双抽屉关一、打开期动态插子导致的隔离残留或遗漏。
  - **证据位置**：`src/ui/virtual_host.mbt` L1066–1085、`platforms/shared/basis_ui_host.c` L758–782、`platforms/ios_ui/BasisUIViews.m` L1894–1963、`platforms/android_ui/.../BasisUIViews.java` L1887–1949。
  - **被否替代方案**：仅在 `BottomSheet` 私有集合中增量追踪被隔离兄弟（无法自动覆盖打开期新插入兄弟，且多抽屉卸载顺序容易漂移）。
  - **错了的返工后果**：四端状态机语义分歧，导致多抽屉与动态子变更边界测试失败。

- **D-05（`basis_ui_reconnect_ext` 增量 ABI/JNI 扩展、Android 动态 `scale` 与门禁同步，对应 `R-01`、`R-03`、`R-11`）**：
  - **结论**：
    1. 在 `src/ui_native/entry.mbt` 与 `abi.h` 新增 `#export_name("basis_ui_reconnect_ext")`（接收 `instance, new_host_gen, width, height, scale, dark_mode, safe_top, safe_left, safe_bottom, safe_right, keyboard_inset, font_scale`），保留原 `basis_ui_reconnect` 作为 `keyboard_inset=0.0, font_scale=1.0` 的兼容包装；在 `platforms/shared/basis_ui_host.{h,c}` 与 `basis_ui_roundtrip.c` 中调用并测试 `basis_ui_reconnect_ext`（满足 `check-ui-abi.py` 全部导出均被引用断言）；同步更新 `scripts/check-ui-abi.py` `required_exports`；在 Android `UiNative.java`、`bridge_ui.c`、`BasisUIHost.java` 增补 `nativeReconnectExt` / `reconnectInstanceExt` 并同步更新 `scripts/check-ui-jni.py` `expected_native`（`36 -> 37`）；将 `BasisUIHost.scale` 改为可变字段并在 `updateScale(double)` / `enqueueEnvironment` / `reconnect` 时随最新密度同步更新。
    2. `scripts/build-ui-root.sh` 在扫描自定义根 `@<alias>.` 依赖前先用状态机剥离 `//` 注释、`#|` 多行字符串与 `"..."` 字符串字面量，并映射完整上游子包（`@ui_wire.` -> `fluxionlab/basis/ui_wire`、`@delta.` -> `fluxionlab/delta`、`@core.` -> `fluxionlab/delta/core`、`@list.` -> `fluxionlab/delta/list`、`@layout.` -> `fluxionlab/layout`、`@style.` -> `fluxionlab/layout/style`、`@text.` -> `fluxionlab/layout/text`、`@geom.` -> `fluxionlab/layout/geom`、`@locus.` -> `fluxionlab/locus`、`@scene.` -> `fluxionlab/locus/scene`、`@input.` -> `fluxionlab/locus/input`、`@math.` -> `fluxionlab/locus/math`，全部路径已在 `evidence/d0/repo-facts.txt` 核实存在）。
    3. `scripts/check-ui-facade.py` 增补：双向方法集合相等校验（报告 `missing_methods`）、不透明结构体清单校验（所有非公开字段结构体必须仅含 `// private fields`，防止意外公开内部字段）与全部公开字段禁词校验、字符串字面量感知的 `ignore(` 扫描（跳过 `"..."` 内的 `"ignore("` 与 `//` 注释，不跳过真实代码调用）、将 `src/ui_demos/endurance_demo.mbt` 移入 `required`，并扩展 `--self-test-mutations` 覆盖上述全部新增拦截。
  - **理由**：所有上游子包路径与符号白名单已在基线实证，增量兼容扩展保证零破坏既有调用方与黄金测试。
  - **证据位置**：`evidence/d0/repo-facts.txt`、`scripts/check-ui-abi.py` L57–71、`scripts/check-ui-jni.py` L84–125、`scripts/check-ui-facade.py` L766–888。
  - **被否替代方案**：直接修改 `basis_ui_reconnect` 签名（破坏 C-ABI 向后兼容与既有调用点）。
  - **错了的返工后果**：`check-ui-abi.py` 或 `check-ui-jni.py` 失败阻塞 C11/Android 构建。

- **D-06（`@locus` wire 校验对齐与 `SoftwareCanvasBacking` 16384 上限及悬空节点守卫，对应 `R-11`）**：
  - **结论**：
    1. 在 `src/ui_wire/codec.mbt` `validate_locus_wire_v1` 中，参照 `platforms/shared/basis_ui_canvas.c` L155–790，补齐全部 `@locus` 指令（opcodes `4, 5, 9..17`）的精确字段、颜色 `[0,1]`、圆角配对非负、画笔/描边/阴影/路径动词与坐标有限性、以及严格长度消费校验（无尾随冗余字节）。
    2. 在 `src/ui/canvas_raster.mbt` `SoftwareCanvasBacking::new` 与 `src/ui/virtual_host.mbt` 目标尺寸计算中，引入 `CANVAS_MAX_DIM_PX = 16384` 上限饱和（对齐 C11 `BASIS_UI_CANVAS_MAX_DIM_PX` / `DEF-06`），防止超大逻辑尺寸或缩放导致溢出/OOM。
    3. 在 `src/ui/canvas.mbt` `CanvasPrepareContext::measure_and_attach_text` 入口首行校验 `guard self.canvas.scene.contains(node) else { return 0 }`，避免对悬空/已删场景节点分配未追踪的 `Party 1` `ShapedTextId`。
  - **理由**：与 C11 共享解码器建立严格 1:1 校验等价，彻底封堵畸形 wire 与悬空节点泄漏路径。
  - **证据位置**：`platforms/shared/basis_ui_canvas.c` L65 / L524–790、`src/ui_wire/codec.mbt` L246–455、`src/ui/canvas_raster.mbt` L12–29、`src/ui/canvas.mbt` L285–311。
  - **被否替代方案**：仅保留长度下限检查（无法拒绝畸形颜色/路径/描边负载，与 C11 校验行为分歧）。
  - **错了的返工后果**：同构与 C11 对同一畸形 `@locus` 帧给出不同接受/拒绝结果。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 状态 | 消除方式与预决分支 |
|---|---|---|---|---|
| `R-01` | GitHub Actions `ubuntu-24.04` Android API 35 模拟器上新 `@delta` `7a803b7c` 检出、Android 14+ `OnBackAnimationCallback` 按需注册、真实 `MotionEvent` `NodeView` 触摸、`ScrollNodeView` 横向滚动与 `mountDefaultRoot` 仪器测试的真实运行行为 | `D-02`、`D-03`、`D-05` | 已退休（c6） | 已于 `c6` 独立核验 PR #6 run `49971485665` job `154042035185`（`check (ubuntu-24.04, true)`）日志确认：`@delta` 检出 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`，双 ABI APK 构建与 `BasisUIHostInstrumentedTest` `23/23`（含 `R-02`/`R-04`/`R-05`/`R-06`/`R-08`/`R-09`/`R-10`/`R-11` 全部新增与既有用例及 3/3 黄金 `exact_match=1`）全部通过并已合入 `origin/main`（`111855cf`）。 |
| `R-02` | `SetBoxStyle` 复用 offset `+52` 为 `flags` 对三份黄金轨迹的兼容性，以及隔离态释放原生输入焦点对 Q-03 19 步黄金快照的逐字节兼容性 | `D-01`、`D-03` | 已退休（d0） | 已在立项期通过 `evidence/d0/exp-r02-compatibility.txt` 实证：三份黄金蓝图 `0` 处非画布 `on_pointer`（offset `+52` 保持 `0`）；双端 `captureLiveSnapshot` 在 `isInIsolatedSubtree` 时返回保存的 `_lastFocused`/`lastFocused`。 |
| `R-03` | Android `ScrollNodeView`（保留 `InnerScrollView extends ScrollView`）的原生横向触控/程序化滚动与 iOS `BasisUIScrollView` 禁用轴锁定对既有滚动/虚拟列表/画布抢占测试的零回归影响 | `D-02` | 已退休（c6） | 已于 `c3` 完成同构/C11/iOS 验证，并于 `c6` 核验 PR #6 `ubuntu-24.04` API 35（job `154042035185` `scrollNodeViewHorizontalTouchDraggingDisabledAxisLockAndClamping` 及 23/23 全绿）与 `origin/main` 干净克隆 7/7 `ci.sh` 全绿后正式退休。 |
| `R-04` | `macos-latest` 与 `ubuntu-24.04` 远端 runner 排队时长及 Phase 1 既有 iOS 测试瞬态抖动对 `M-04` PR 合入墙钟的影响 | 圈计划 `M-04` | 已退休（c6） | 已于 `M-04` 经 `gh pr checks`（run `49971485665` attempt 2）确认 `ubuntu-latest`（`154042032779`）、`macos-latest`（`154042033063`）与 `ubuntu-24.04`（`154042035185`）三作业 100% `SUCCESS` 并合入 `origin/main`（`111855cf`）后正式退休。 |

## 5. 验收契约

本任务属 **A 类**，三份核心目标契约均基于仓库既有与扩展后的外部可执行门禁；残余容忍一律抄录自 Task 价值判断：`0`。

### K-1（对应核心目标 1：`R-01`、`R-02`、`R-03`、`R-12`）
- **适用条件与结束依据**：块 A 全部改动完成后，静态门面校验、负向变异全拒、自定义根构建脚本校验、三后端同构与 C11 200 轮 RSS/ASan 及 Android API 35 默认根启动测试全部零警告退出 `0` 且 Phase 1/`.deps/*` 零改动即结束。
- **人口的权威来源**：`.github/workflows/ci.yml`、`src/pkg.generated.mbti`、`src/app/pkg.generated.mbti`、`src/ui/pkg.generated.mbti`、`src/ui_demos/*.mbt`、`README.mbt.md`、`docs/ui-v2/*.mbt`、`scripts/build-ui-root.sh`、`scripts/build-android-ui.sh`、`platforms/android_ui/.../{BasisUIActivity,BasisUIHost,BasisUIHostInstrumentedTest}.java`。
- **信任基**：MoonBit `1.0.0-rc2+ca74ebe6d` 编译器与 `moon info`/`moon test`、Python 3、macOS/Linux Clang C11 + ASan/UBSan、GitHub Actions `ubuntu-24.04` Android API 35 模拟器。
- **未知即失败**：`check-ui-facade.py` 对未知声明/类型/方法/缺失方法/非法不透明结构体字段均直接失败退出非 0；`build-android-ui.sh` 对未知 `@Test` 声明直接失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：`python3 scripts/check-ui-facade.py --self-test-mutations` 证明每条新增拦截规则（含 `missing_methods`、不透明结构体公开字段泄漏、字符串内 `"ignore("` 合法放行与真实 `ignore(` 拒绝、`endurance_demo.mbt` 必选缺失拒绝）均正负可控；`scripts/build-ui-root.sh` 用含注释/字符串假 `@locus.` 与真实 `@style.`/`@list.` 自定义根做正负对照。
- **立项切片运行**（`evidence/d0/baseline-slice.txt`）：
  - `check-ui-facade.py`（5 样本中位）：`0.032s`，`passed=17 values / 33 types / 359 methods / 5 blueprints`，`failed=0`，`unknown=0`；
  - `check-ui-facade.py --self-test-mutations`：`0.03s`，`mutations_rejected=10`；
  - `test-ui-native.sh --c11-only`：`12.55s`，`endurance_rounds=200 rss_stable=1 clean=1`，`failed=0`，`unknown=0`；
  - `check-ui-jni.py` + Clang：`0.12s`，`methods=36 callbacks=4 failed=0 unknown=0`。

### K-2（对应核心目标 2：`R-04`、`R-05`、`R-06`、`R-07`、`R-12`）
- **适用条件与结束依据**：块 B 全部改动完成后，三后端 `test-moon.sh`、`check-ui-facade.py`（`ui_methods=366` 含 7 个新对称 `bind_*` 方法）、`test-ui-native.sh`（C11 往返 + 三份黄金 `exact_match=1` + 本机 iOS Simulator XCTest 新增真实触摸 `box.on_pointer` / 横向与越界滚动 / 焦点修正 / 多行占位 `UILabel` 用例全绿）及远端 `macos-latest` 与 `ubuntu-24.04` Android API 35 对应真实原生交互用例全绿即结束。
- **人口的权威来源**：`src/ui_wire/`、`src/ui/`、`src/ui_demos/`、`platforms/shared/basis_ui_*.{h,c}`、`platforms/ios_ui/`、`platforms/android_ui/` 与全部三份黄金校验脚本（`check-ui-golden.py`、`check-ui-list-editor-golden.py`、`check-ui-nav-canvas-golden.py`）。
- **信任基**：三后端 MoonBit 测试、C11 严格编译（`-std=c11 -Wall -Wextra -Werror -Wswitch-enum`）与 ASan/UBSan、Xcode iOS Simulator UIKit/CoreText XCTest、Android API 35 Views 仪器测试与三份黄金校验脚本。
- **未知即失败**：`SetBoxStyle` 未知标志位拒绝；`test-ios-ui.sh` 与 `build-android-ui.sh` 对编译与发现的测试方法集合执行严格相等校验与下限门控。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：对每项修复执行先红后绿回归验证（例如关闭 `SetBoxStyle` 标志位或关闭 `onTouchEvent` 时普通 `box.on_pointer` 失败，开启后通过；越界 `scroll_to` 未钳制失败，钳制后通过；获焦失败未上报修正时 `pinned` 滞留失败，修正后归零）。
- **立项切片运行**（`evidence/d0/baseline-slice.txt`）：
  - `test-moon.sh --target native`（全包）：`8.78s`，`failed=0`，`unknown=0`；
  - `test-ui-native.sh --c11-only`（含三份黄金对账）：`12.55s`，`exact_match=1 (3/3)`，`failed=0`，`unknown=0`；
  - 历史同仓实测参考（Q-04 `retro.md`）：完整 `test-ui-native.sh` 含本机 iOS Simulator XCTest `~4–6 min`。

### K-3（对应核心目标 3：`R-08`、`R-09`、`R-10`、`R-11`、`R-12`）
- **适用条件与结束依据**：块 C 全部改动完成后，三后端 `test-moon.sh`、`check-ui-abi.py`、`check-ui-jni.py`、本机完整 7/7 `bash scripts/ci.sh`（零警告，Phase 1 与 `.deps/*` 零改动）、PR 三平台 CI（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` API 35 模拟器）全绿合入 `main`，且验收者在 `origin/main` 干净克隆上复验通过即结束。
- **人口的权威来源**：全仓 `src/`、`platforms/shared/basis_ui_*.{h,c}`、`platforms/ios_ui/`、`platforms/android_ui/`、`scripts/ci.sh` 挂载的全部 7 个阶段门禁与 GitHub Actions `CI` workflow 全部 3 个矩阵作业。
- **信任基**：`scripts/ci.sh` 7/7 阶段（含 `test-host-failures.sh`）、`check-ui-abi.py`、`check-ui-jni.py`、GitHub Actions 三平台 CI 与干净克隆复验环境。
- **未知即失败**：`check-ui-abi.py` 对未调用导出或未知签名失败；`check-ui-jni.py` 对方法/回调集合漂移失败；`validate_locus_wire_v1` 对任何未知 opcode 或非法字段拒绝。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：对畸形 `@locus` 指令、`SoftwareCanvasBacking` 超大尺寸、悬空节点 `measure_and_attach_text`、隔离态点击/按键穿透、多 `BottomSheet` 卸载/动态插子及 Android 14+ 根态返回键分别以正负测试证明拦截有效。
- **立项切片运行**（`evidence/d0/baseline-slice.txt`）：
  - `check-ui-abi.py`（于 `test-ui-native.sh --c11-only` 内）：`moonbit_init=1 exports=9 callbacks=5 failed=0 unknown=0`；
  - `check-ui-jni.py` + Clang：`0.12s`，`methods=36 callbacks=4 failed=0 unknown=0`；
  - 历史同仓实测参考（Q-04 `retro.md`）：本机完整 7/7 `bash scripts/ci.sh` 约 `18m44s`–`18m50s`。

## 6. 圈计划

| 里程碑 | 状态 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|
| `M-01` | 已完成 | `R-01`, `R-02`, `R-03` | 无 | 部分验证 `R-01`（草稿 PR #6） | `m01_missing_checks(down)`: `5 -> 0` | `1` 圈（实测 `1` 圈） |
| `M-02` | 已完成 | `R-04`, `R-05`, `R-06`, `R-07` | `M-01` | `R-03`（iOS+同构+C11 已验） | `m02_missing_checks(down)`: `4 -> 0` | `2` 圈（实测 `2` 圈） |
| `M-03` | 已完成 | `R-08`, `R-09`, `R-10`, `R-11` | `M-02` | — | `m03_missing_checks(down)`: `4 -> 0` | `2` 圈（实测 `2` 圈） |
| `M-04` | 已完成 | `R-12`（合入 `main` 与终验） | `M-03` | `R-01`, `R-03`, `R-04` | `m04_missing_checks(down)`: `3 -> 0` | `1` 圈（实测 `1` 圈） |

### M-01：块 A — 上游 `@delta` 锁定升级、Android 自定义根启动修复与门禁/清理加固（竖切片）
- **可观察结果**：
  1. `.github/workflows/ci.yml` `@delta` 默认 `ref` 更新为 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`；
  2. `BasisUIHost.java` 新增不调 `nativeSelectRoot` 的 `mountDefaultRoot(...)`，`BasisUIActivity.mountIfNeeded()` 改调 `mountDefaultRoot`，`BasisUIHostInstrumentedTest.java` 新增验证默认 `active_root` 启动不被覆盖为 Showcase 的仪器测试（同步更新 `build-android-ui.sh` 用例发现下限 `>= 16`）；
  3. `scripts/build-ui-root.sh` 剥离注释/字符串后扫描 `@<alias>.` 并补全 8 子包映射；`scripts/build-android-ui.sh` 支持 `--custom-root <c-file>` 且未传参时每次按源码重建最新 `ui_native.c`；
  4. `scripts/check-ui-facade.py` 补齐 `missing_methods` 双向相等、不透明结构体 `// private fields` & 字段禁词、字符串字面量感知 `ignore(`、`endurance_demo.mbt` 移入 `required` 并扩展 `--self-test-mutations`；
  5. `src/ui/core.mbt` `register_view_cleanup` 显式清空 7 个 `EffectHandle?` 且 `UiApp::is_clean()` 增补 `virtual_lists.is_empty()` 与全部 8 个 `*_handlers.is_empty()`；`src/ui_demos/endurance_demo.mbt` 为 `bottom_sheet` / `navigation_stack` / `scroll_view` 挂上自捕获 `.on_dismiss` / `.on_transaction_{cancel,commit}` / `.on_scroll` 闭包诱饵；
  6. 推送 `origin basis-v2-hardening` 并开启草稿 PR（`gh pr create --draft --base main --head basis-v2-hardening --fill`）尽早触发远端 `ubuntu-24.04` API 35 验证。
- **验收命令**：`python3 scripts/check-ui-facade.py`、`python3 scripts/check-ui-facade.py --self-test-mutations`、`bash scripts/update-mbti.sh` + `git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`、`moon fmt --check ./src README.mbt.md`、三后端 `bash scripts/test-moon.sh`、`bash scripts/build-ui-root.sh`（含正负自定义根测试）、`bash scripts/test-ui-native.sh --c11-only`、`python3 scripts/check-ui-jni.py` + Clang 严格编译。
- **量反映不了的完成条件**：Phase 1 锁定路径与 `.deps/*` 零改动；`build-android-ui.sh --custom-root` 参数解析与缺失文件错误处理经本地脚本自测通过。
- **初始步划分**：
  - `M-01 / Step 1`：完成块 A 全部 5 项交付、负向对照自查、本地受影响门禁、推送分支并创建草稿 PR，标 `M-01` 为 `待审`。

### M-02：块 B — 非按钮原生指针事件、横向/越界滚动、焦点修正上发、iOS 多行占位与 Builder 对称性
- **可观察结果**：
  1. `SetBoxStyle` 复用 offset `+52` 为 `flags`（`BOX_STYLE_FLAG_POINTER_EVENTS=1`），同步四宿主；iOS `BasisUINodeView` 与 Android `NodeView` 真实原生触摸触发普通 `box.on_pointer(...)` 且无监听容器保持穿透；
  2. 普通 `scroll_view` `UiApp::scroll_to` 越界/非有限偏移钳制至 `[0.0, max(0.0, content - viewport)]`；iOS `BasisUIScrollView` 禁用轴锁定；Android `ScrollNodeView` 支持 `horizontal(true)` 原生横向触控与程序化滚动；
  3. 原生获焦失败或 `FLAG_FULL_SYNC` 未持焦时，iOS/Android 宿主在安装保护期后主动上发焦点修正，防 `virtual_list` 行滞留 `pinned`；
  4. iOS `BasisUIMultilineTextFieldView` 增加可见占位 `UILabel`；`src/ui/builders.mbt` 补齐 7 个对称响应式 `bind_*` 方法并同步 `check-ui-facade.py` 与 `pkg.generated.mbti`（`ui_methods = 366`）。
- **验收命令**：三后端 `bash scripts/test-moon.sh`、`python3 scripts/check-ui-facade.py` + `--self-test-mutations`、`bash scripts/test-ui-native.sh`（含 C11 Release/ASan、三份黄金 `exact_match=1`、Android JNI Clang + `check-ui-jni.py`、本机 iOS Simulator 全量 XCTest 含新增真实触摸/横向滚动/焦点修正/多行占位用例）。
- **量反映不了的完成条件**：Android 侧对应新增仪器测试静态语法、方法名与下限更新（`build-android-ui.sh`）无误；三份黄金 `exact_match=1` 零漂移；Phase 1 与 `.deps/*` 零污染。
- **初始步划分**：
  - `M-02 / Step 1`：完成同构协议/协调器/Builder 层与 C11 共享层（`src/ui_wire/`、`src/ui/`、`platforms/shared/basis_ui_{wire,host,roundtrip}.*`、`scripts/check-ui-facade.py`、`pkg.generated.mbti`），三后端与 `test-ui-native.sh --c11-only` 全绿（保持 `M-02` `开放`）。
  - `M-02 / Step 2`：完成 iOS & Android 原生宿主实现与真实原生交互测试，更新 `test-ios-ui.sh` 与 `build-android-ui.sh` 测试下限，完整 `bash scripts/test-ui-native.sh`（含本机 iOS Simulator）全绿，推送检查点并标 `M-02` 为 `待审`。

### M-03：块 C — 导航/抽屉隔离层触控焦点、Android 14+ 返回键按需注册、四宿主统一兄弟隔离与画布/重连加固
- **可观察结果**：
  1. iOS/Android `a11yIsolated` 阻断背景子树触控（iOS `userInteractionEnabled = NO` 且 `BasisUIBottomSheetView` 解封恢复为 `isOpen`；Android `dispatchTouchEvent` 返回 `false` + `FOCUS_BLOCK_DESCENDANTS`），进入隔离态（`false -> true`）释放子树活跃 `firstResponder` / 重定向 `EditText` 焦点同时保留逻辑焦点标记且 Q-03 19 步黄金 `exact_match=1`；
  2. Android `findInteractiveBackTarget` 跳过 `isA11yIsolated()` 且仅选 `canPop()`（`depth > 1`）的 `NavStackNodeView` 或打开态 `BottomSheetNodeView`；`BasisUIActivity` 仅在存在可回退/可关闭目标时注册 `OnBackAnimationCallback`，根态无弹窗自动注销；
  3. 四宿主统一父容器存活打开态 `BottomSheet` 聚合重算兄弟 `a11y_isolated`（覆盖卸载、双抽屉关一、打开期动态 `InsertChild`/`ReorderChildren`），关闭抽屉恢复焦点按 `viewId` 升序遍历父容器全部解封兄弟子树；
  4. 增量新增 `basis_ui_reconnect_ext`（保留 `basis_ui_reconnect` 包装，同步 C11 调用、`check-ui-abi.py`、`UiNative.java`/`bridge_ui.c`/`check-ui-jni.py`）与 Android `BasisUIHost` 动态 `scale` 同步；补齐 `validate_locus_wire_v1`、`SoftwareCanvasBacking` `16384` 上限饱和与 `CanvasPrepareContext::measure_and_attach_text` `scene.contains(node)` 前置守卫。
- **验收命令**：三后端 `bash scripts/test-moon.sh`、`python3 scripts/check-ui-facade.py` + `--self-test-mutations`、`python3 scripts/check-ui-abi.py`、`python3 scripts/check-ui-jni.py`、完整 `bash scripts/test-ui-native.sh`（C11 Release/ASan + 三份黄金 `exact_match=1` + Android JNI Clang + 本机 iOS Simulator 全量 XCTest）。
- **量反映不了的完成条件**：Android 侧对应新增仪器测试（隔离触控/焦点解绑、返回键按需注册/嵌套目标选择、多抽屉与多兄弟恢复、动态 `scale` 与 `nativeReconnectExt`）与下限更新核验无误；Q-03 19 步黄金逐字节一致；Phase 1 与 `.deps/*` 零污染。
- **初始步划分**：
  - `M-03 / Step 1`：完成同构/wire/C-ABI/C11 共享层（`validate_locus_wire_v1`、`SoftwareCanvasBacking` `16384`、`measure_and_attach_text` 守卫、`VirtualMobileHost` 与 `basis_ui_host.c` 聚合多抽屉隔离、`basis_ui_reconnect_ext`、`check-ui-abi.py`），三后端与 `test-ui-native.sh --c11-only` 全绿（保持 `M-03` `开放`）。
  - `M-03 / Step 2`：完成 iOS & Android 原生宿主实现、JNI `nativeReconnectExt` 与动态 `scale` 同步、双端新增完整用例及下限更新，完整 `bash scripts/test-ui-native.sh`（含本机 iOS Simulator）全绿，推送检查点并标 `M-03` 为 `待审`。

### M-04：全仓 7/7 CI、PR 三平台全绿合入 `main` 与 `origin/main` 干净克隆终验
- **可观察结果**：
  1. 合并最新 `origin/main`（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），本机完整 7/7 `bash scripts/ci.sh` 零警告通过，Phase 1 锁定路径与 `.deps/*` 零污染；
  2. `git push -u origin basis-v2-hardening`，创建或转正 PR（`gh pr ready basis-v2-hardening`），轮询确认检查已注册后 `gh pr checks basis-v2-hardening --watch` 确认 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35 模拟器）三作业 100% 绿色通过；
  3. 执行 `gh pr merge basis-v2-hardening --merge`（不传 `--delete-branch`）合入 `main`，归档 CI 日志与证据至 `evidence/cycle-<c>/`；
  4. 验收者在 `origin/main` 干净克隆上完成终验。
- **验收命令**：本机 7/7 `bash scripts/ci.sh`、`gh pr checks basis-v2-hardening --watch`、三平台作业日志核验、`origin/main` 干净克隆完整 `bash scripts/ci.sh`。
- **量反映不了的完成条件**：`git fetch origin && git merge-base --is-ancestor basis-v2-hardening origin/main` 成立（或主分支包含全部产品提交）；所有 PR 检查对应最终合入提交 SHA；全部风险 `R-01..R-04` 正式退休。
- **初始步划分**：
  - `M-04 / Step 1`：合并 `origin/main`、跑通本机 7/7 `bash scripts/ci.sh`、推送转正 PR、等待三平台全绿并合入 `main`，标 `M-04` 为 `待审`。

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**（`M-01`: 1 圈、`M-02`: 2 圈、`M-03`: 2 圈、`M-04`: 1 圈）。
- **单位成本依据**（优先引用同仓上一个任务 `docs/basis-v2-facade-and-endurance/retro.md` 终止总结的实测值，并结合本任务 `d0` 切片实测）：
  - 独立评审：`~4.0 min/次`（Q-04 实测均值，复评频率 `0/5 = 0.00`）；
  - 工作者纯编码与局部门禁步：`~12.0 min/步`（Q-04 实测均值；本任务 `M-01`–`M-03` 跨三端，预计 `12–20 min/步`）；
  - 定向验收圈：`~5.0 min/圈`（Q-04 实测均值；含 iOS Simulator 时 `~6–10 min/圈`）；
  - 全量 `M-04`（本地 7/7 `ci.sh` `~19m` + 远端三平台 CI 等待 `~15–45m`）与 `origin/main` 干净克隆终验（`~21m`）。
- **下一次核对点**：`M-02` 关闭（预计 `c3`）时核对前 3 圈实际耗时、返工数与 Android 草稿 PR 反馈，若偏差显著则提请独立评审修正 `C` 与计划。
- **硬预算**（来自 Task「价值判断」）：
  - 付费验证上限：`0 美元`（已用量：`0 美元`）；
  - 外部真机/付费签名要求：`无`；
  - 圈数与墙钟无用户硬上限（`C = 6` 为估算，非硬限）。

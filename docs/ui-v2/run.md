# 运行 Phase 2 通用 `ViewCtx` 业务根与外部独立多包打包（`src/ui/`）

本指南说明如何基于 `fluxionlab/basis` Phase 2 公开门面（[src/ui/pkg.generated.mbti](../../src/ui/pkg.generated.mbti)）编写任意深度递归组合的业务界面（零 `ignore(...)`，以 `.mount() -> Unit` 或 `.handle() -> @ui.ViewHandle` 终结），在不修改任何 C11 / UIKit / JNI / Java 宿主代码的前提下，将**仓库外独立多包 `moon.mod` 业务工程**或单文件自定义根编译为单一 `--release` 归档（`moonbit_init == 1`），并打包为独立 iOS Simulator `.app` 与 Android 双 ABI `.apk` 运行验证。

## 环境准备

从仓库根执行。使用与 [CI](../../.github/workflows/ci.yml) 一致的工具链（`moonc 1.0.0-rc2+ca74ebe6d` 位于 `$HOME/.moon`）、Node 22+、Python 3.10+、Clang、Git 与 `nm`。将锁定提交的 `delta`、`layout`、`locus` 检出放在同级目录，或通过环境变量指定绝对路径：

```bash
export PATH="$HOME/.moon/bin:$PATH"
DELTA_DIR=/path/to/delta LAYOUT_DIR=/path/to/layout LOCUS_DIR=/path/to/locus \
  bash scripts/ensure-deps.sh
```

验证仓库基础三后端测试（含 `README.mbt.md` 中 3 个 doctest：`'readme: workspace baseline'`、`'readme: press and close three business roots'` 及 `'readme: composable ui card with zero ignore'`）：

```bash
for target in native js wasm-gc; do
  moon test --target "$target" ./src -v || exit 1
done
```

## 方式一（推荐）：外部独立多包 `moon.mod` 业务仓库接入与双端独立打包

真实移动端业务工程应独立于 `basis` 仓库之外，拥有自有 `moon.mod`、多个子包（如 `src/models/`、`src/pages/`、`src/components/`）与静态资源目录（如 `assets/`）。

1. **配置外部仓库 `moon.mod` 与多子包结构**：

   ```text
   <external-app>/
     moon.mod
     src/
       models/
         moon.pkg
         models.mbt
       pages/
         moon.pkg
         pages.mbt          # 导出 pub fn field_notes_root(ctx : @ui.ViewCtx) -> Unit
   <external-assets>/
     icons/
       badge.png            # 对应 MoonBit 中的 "asset://icons/badge.png"
   ```

   `<external-app>/moon.mod` 声明对 `basis` 及其上游的只读依赖：

   ```text
   name = "acme/field_notes"
   version = "0.1.0"
   source = "src"

   import {
     "fluxionlab/basis@0.1.0",
     "fluxionlab/delta@0.1.0",
     "fluxionlab/layout@0.1.0",
     "fluxionlab/locus@0.1.0",
   }
   ```

   业务蓝图中使用 `@ui.image(ctx, "asset://icons/badge.png")` 引用外部资产，使用 `ctx.request_frame()` 触发异步刷帧（Android 侧外部回调亦可通过静态入口 `BasisUIHost.requestFrameForInstance(instanceId)` / `UiNative.requestFrameForInstance(instanceId)` 唤醒），并保持业务蓝图 0 非注释 `ignore(`。

2. **通过公开 `@ui_native.register_app_root` 与只读薄包装构建单一 `--release` 归档**：

   MoonBit `1.0.0-rc2` C 后端仅发射最终 `foreign_library` 根包自身声明的 `#export_name` 符号（依赖子包中的 `#export_name` 会被 DCE 裁剪）。使用 `scripts/build-ui-root.sh --external-mod` 可在临时 `_build` 目录自动生成薄 `foreign_library` 包装包（在 `fn init` 调用 `@ui_native.register_app_root(@app_entry_pkg.<fn>)` 并转发全部 9 个 `basis_ui_*` 导出），对外部仓库与 `basis` 源码树均严格只读：

   ```bash
   bash scripts/build-ui-root.sh \
     --external-mod /path/to/external-app \
     --entry-pkg acme/field_notes/pages \
     --entry-fn field_notes_root \
     --out _build/hosts/external_app
   ```

   该命令以 `--deny-warn` 执行 `moon build --target native --release`，运行 `scripts/check-ui-abi.py` 校验 `moonbit_init=1 exports=10 callbacks=7` 与 `#borrow` 边界，并链接 C11 验证器 `_build/hosts/external_app/basis_ui_roundtrip`：

   ```bash
   _build/hosts/external_app/basis_ui_roundtrip --verify-default-root
   ```

   > 若外部仓库希望自持 `foreign_library` 根包，可在自有包 `moon.pkg` 中配置 `supported_targets = "native"` 与 `pkgtype(kind: "foreign_library")`、导入 `"fluxionlab/basis/ui_native"`，在 `fn init` 调用 `@ui_native.register_app_root(...)` 并转发 9 个 `#export_name("basis_ui_*")` 函数，再将构建生成的 `.c` 文件直接传给下方 `--custom-root`。

3. **打包独立 iOS Simulator `.app` 与外部资产并运行 `--smoke-test`（macOS）**：

   ```bash
   bash scripts/build-ios-ui.sh \
     --custom-root _build/hosts/external_app/ui_native.c \
     --assets-dir /path/to/external-assets \
     --bundle-id lab.fluxion.external.fieldnotes \
     --app-name FieldNotes \
     --expect-asset asset://icons/badge.png \
     --smoke-test
   ```

   - 仅构建独立 `BasisUI.app`（不挂载依赖内置 Showcase `select_root(1..4)` 的 `BasisUIHostTests.xctest`），产出位于 `_build/hosts/ui_ios_standalone/FieldNotes.app`（可用 `--out <dir>` 覆盖）；
   - 将 `--assets-dir` 内全部文件保留相对路径复制到 `<App>.app/assets/`，执行 ad-hoc 重签并核验 `_moonbit_init == 1`、`Info.plist` 与预期资产；
   - `--smoke-test` 在本机 Simulator 真实安装启动应用，断言 `BASIS_UI_IOS_SMOKE mounted=1`、`asset://` 解码非零尺寸及存活零崩溃后自动卸载清理。

4. **打包独立 Android 双 ABI APK 与外部资产并运行 API 35 `smoke`（需要 JDK 17、Gradle 8.9、`ANDROID_HOME` 及 API 35 工具链）**：

   ```bash
   # 仅构建并核验双 ABI（arm64-v8a / x86_64）libbasis_ui.so（moonbit_init == 1 + check-ui-jni.py）与 APK assets/
   bash scripts/build-android-ui.sh build \
     --custom-root _build/hosts/external_app/ui_native.c \
     --assets-dir /path/to/external-assets \
     --application-id lab.fluxion.external.fieldnotes \
     --expect-asset asset://icons/badge.png

   # 连接 API 35 模拟器/设备后，安装启动 APK 并验证首屏挂载、资产解码与零崩溃
   bash scripts/build-android-ui.sh smoke \
     --custom-root _build/hosts/external_app/ui_native.c \
     --assets-dir /path/to/external-assets \
     --application-id lab.fluxion.external.fieldnotes \
     --expect-asset asset://icons/badge.png
   ```

   `--assets-dir` 经 Gradle `-PbasisAssetsDir=<abs_dir>` 只读合入 `sourceSets.main.assets.srcDir`，绝不向 `platforms/android_ui/app/src/main/assets/` 写入临时文件。

5. **一键运行内置仓外多包综合端到端验证**：

   ```bash
   bash scripts/test-external-app.sh
   ```

   该脚本严格在 `basis` 仓库目录之外的临时目录生成多包工程 `acme/field_notes`（含粗体标题、`secure` 密码框 + `on_submit`、`asset://icons/badge.png` 真实 PNG、可触控 `@ui.canvas_view`、`NavStack` + `BottomSheet`、异步 `wake` 刷新），锁定外部目录只读（`chmod -R a-w`），并依次完成 `--external-mod` 构建、C11 交互/特性探针验证、macOS iOS `.app` `--smoke-test` 与（`BASIS_ANDROID=required` 时）Android API 35 `smoke` 验证。

## 方式 A：零改动工作树单文件快捷模式（向后兼容）

模板文件 [docs/ui-v2/custom_root_template.mbt](custom_root_template.mbt) 定义了一个 4 层嵌套的多组件业务根 `pub fn custom_orders_root(ctx : @ui.ViewCtx) -> Unit`（包含弹性卡片、头部状态徽章叠层、响应式标题 `Order Summary`、交互按钮 `Add Order` / `Toggle Receipt` 与条件动态子树 `mount_dynamic`，全程零 `ignore(`）。

1. **在隔离临时构建副本中注入自定义根，编译单一 `--release` 归档并校验 ABI（`moonbit_init == 1` + `#borrow`）**：

   ```bash
   bash scripts/build-ui-root.sh \
     --custom docs/ui-v2/custom_root_template.mbt custom_orders_root
   ```

   该脚本自动在 `native`、`js`、`wasm-gc` 三后端以 `--deny-warn` 检查自定义根，编译单一归档 `_build/hosts/ui_custom/ui_native.{a,c}`，调用 `scripts/check-ui-abi.py` 核验 `moonbit_init=1 exports=10 callbacks=7`，并链接严格 C11 验证器 `_build/hosts/ui_custom/basis_ui_roundtrip`（不修改工作树及 `.deps/*`）。

2. **运行 C11 通用默认根验证（动态树遍历、空闲零工作量、点击变更、跨代重连与严格卸载归零）**：

   ```bash
   _build/hosts/ui_custom/basis_ui_roundtrip \
     --verify-default-root \
     --expect-button "Add Order" \
     --expect-label "Order Summary" \
     --expect-before "Orders: 0" \
     --expect-after "Orders: 1"
   ```

   预期输出包含 `C11 default root verification passed: ... reconnect=1 label_matched=1 clean=1`。

3. **在 macOS 本机 iOS Simulator 运行真实 UIKit / CoreText 交互验证（零修改 Objective-C 宿主代码）**：

   ```bash
   bash scripts/test-ios-ui.sh \
     --custom-root _build/hosts/ui_custom/ui_native.c \
     --expect-button "Add Order" \
     --expect-label "Order Summary" \
     --expect-before "Orders: 0" \
     --expect-after "Orders: 1"
   ```

   该命令同时编译 `iphoneos` 与 `iphonesimulator` 双 SDK 归档（分别核验 `_moonbit_init == 1`），运行通用测试类 `BasisUICustomRootTests`（动态遍历真实 `UIView` 树、验证真实 CoreText 绘制 `reShapeDuringDrawCount == 0`、触发真实 `BasisUIButtonView` 点击并断言 `"Orders: 0" -> "Orders: 1"`、验证 `host_gen=2` 重连与严格归零），预期输出包含 `BASIS_UI_IOS_CUSTOM_ROOT ... reconnect=1 label_matched=1 clean=1` 与 `iOS UI custom root verification passed: sdks=2 moonbit_init=1 ... failed=0 unknown=0`。

## 方式 B：在独立业务仓库 / 干净克隆中直接替换默认入口

若在干净克隆或新业务仓库中直接将默认应用切换为自己的业务根（**0 行 C11 / Objective-C / JNI / Java 宿主代码改动**）：

1. **创建业务包并放入自定义根（零 `ignore(`）**（按自定义根实际使用导入 `"fluxionlab/basis/ui"`、`"fluxionlab/basis/ui_wire"`、`"fluxionlab/delta"`、`"fluxionlab/layout"`、`"fluxionlab/locus"`，避免 `--deny-warn` 下出现未使用包警告）：

   ```bash
   mkdir -p src/custom_root
   cat > src/custom_root/moon.pkg <<'EOF'
   import {
     "fluxionlab/basis/ui",
     "fluxionlab/basis/ui_wire",
     "fluxionlab/layout",
   }
   EOF
   cp docs/ui-v2/custom_root_template.mbt src/custom_root/root.mbt
   ```

2. **在 `src/ui_native/` 中仅替换默认根引用（不改动任何 C / Objective-C / Java 文件）**：

   - 在 `src/ui_native/moon.pkg` 的 `import` 列表加入 `"fluxionlab/basis/custom_root",`；
   - 在 `src/ui_native/entry.mbt` 中将默认根：
     ```moonbit
     let active_root : Ref[(@ui.ViewCtx) -> Unit] = Ref(@custom_root.custom_orders_root)
     ```
     替换原来的 `Ref(@ui_demos.showcase_card_root)`。

3. **三后端静态检查与 README 示例验证**：

   ```bash
   for target in native js wasm-gc; do
     moon check --deny-warn --target "$target" ./src/custom_root ./src || exit 1
     moon test --target "$target" ./src -v || exit 1
   done
   ```

4. **编译单一 `--release` 归档并运行 C11 与 iOS Simulator 交互验证**：

   ```bash
   bash scripts/build-ui-root.sh
   _build/hosts/ui_custom/basis_ui_roundtrip \
     --verify-default-root \
     --expect-button "Add Order" \
     --expect-label "Order Summary" \
     --expect-before "Orders: 0" \
     --expect-after "Orders: 1"
   bash scripts/test-ios-ui.sh \
     --custom-root _build/hosts/ui_custom/ui_native.c \
     --expect-button "Add Order" \
     --expect-label "Order Summary" \
     --expect-before "Orders: 0" \
     --expect-after "Orders: 1"
   ```

5. **Android API 35 宿主构建与验证**（需要 JDK 17、Gradle 8.9、`ANDROID_HOME` 及 `platforms;android-35`、`build-tools;35.0.0`、`ndk;27.2.12479018`、`cmake;3.22.1`）：

   ```bash
   bash scripts/build-android-ui.sh build --custom-root _build/hosts/ui_custom/ui_native.c
   ```

   产物 APK 位于 `_build/hosts/ui_native/android/outputs/apk/debug/app-debug.apk`（含 `arm64-v8a` 与 `x86_64` 两份 `libbasis_ui.so`，均核验恰好 1 个 `moonbit_init`）。在主仓未替换默认根时，接入 API 35 设备或模拟器并执行 `BASIS_ANDROID=required bash scripts/test-ui-native.sh` 可运行全部单元、仪器测试（含 API 33 `OnBackInvokedCallback` 兼容、静态 `requestFrameForInstance`、黄金对账及 200 轮真实 View/StaticLayout/JNI 长稳测试）以及仓外多包 APK 烟测。

## 免模拟器 Web 实时预览与调样式（`scripts/preview-web-ui.sh`）

无需启动 iOS Simulator 或 Android Emulator，即可在浏览器中实时预览与调试布局、排版、主题、安全区、键盘避让、`@locus` `CanvasView` 及无障碍交互。Web 预览宿主（`platforms/web_ui/`）与本地 HTTP+SSE 热重载服务（`tools/basis_tool` POSIX C11 server）运行期**零 `python3` / 零 `npm` 依赖**，且对外部业务仓库严格只读。

### 一键启动命令

```bash
# 1. 预览内置演示根（支持 --watch 增量热重编与 --open 自动打开浏览器）
bash scripts/preview-web-ui.sh --watch --open

# 2. 预览单文件自定义 ViewCtx 业务根
bash scripts/preview-web-ui.sh \
  --custom docs/ui-v2/custom_root_template.mbt custom_orders_root \
  --watch --open

# 3. 预览仓外只读独立多包工程及外部静态资源（推荐）
bash scripts/preview-web-ui.sh \
  --external-mod /path/to/external-app \
  --entry-pkg acme/field_notes/pages \
  --entry-fn field_notes_root \
  --assets-dir /path/to/external-assets \
  --watch --open

# 4. 仅编译 --target js bundle 而不启动 HTTP 服务
bash scripts/preview-web-ui.sh \
  --external-mod /path/to/external-app \
  --entry-pkg acme/field_notes/pages \
  --entry-fn field_notes_root \
  --build-only --out _build/hosts/web_preview
```

默认监听 `127.0.0.1:8080`（可通过 `--port <port>` 指定，`--port 0` 自动分配空闲端口），静态资产挂载在 `/__assets/<rel_path>` 并拦截越界与隐藏元数据文件。

### 开发者调试工具栏与 `@locus` 画布调试

- **HMR 状态保持重放（`replay.js`）**：按 14 类 `UplinkKind` 显式分类策略自动录制交互轨迹（含 `Press`、`PointerDown/Up/Cancel`、`EnvironmentChanged`、`ScrollChanged`、`TextInputSnapshot`/`TextInputFocus`/`TextInputSubmit`、`NavTransaction` 及 `CanvasA11yAction`；排除 `ImageLoaded`/`ImageFailed`/`CanvasBackingLost` 瞬态事件），在 `--watch` 热重编后默认勾选 Preserve State 自动重放以恢复当前输入、抽屉/弹窗与画布无障碍状态，并支持 `Step` / `Reset` / `Export` / `Import` JSON 轨迹文件。
- **环境模拟控制栏（`toolbar.js`）**：内置 5 个设备预设（`iPhone SE`、`iPhone 14`、`iPhone 16 Pro`、`iPhone 16 Pro Max`、`Android`）、横竖屏旋转、Fit-to-Window 等比缩放（正确消除指针坐标与 Inspector 拾取缩放偏差）、Light/Dark 主题切换（快捷键 `Alt+D`）、安全区叠加层与 `T/L/B/R` 数值编辑、键盘高度滑块（`0–360pt`）与 `300pt` 一键开关、动态字号缩放（`0.85x–2.0x` 及 `1.0x`/`1.35x` 快捷按钮）。
- **可视化检查器与 UX 审计（`inspector.js`）**：
  - `Inspect` 模式提供盒模型、父/兄弟间距标尺、可搜索视图树、双色值格式展示，并阻断点击穿透；
  - `Audit` 模式在当前活跃无障碍层执行热区尺寸（`< 44pt`）与 WCAG 对比度（正文 `4.5:1` / 大字 `3.0:1`）检查（隔离层 `BottomSheet`/`ModalDialog` 背景不产生误报）；
  - 选中 `CanvasView` 时可查看其 `SetCanvasA11yNodes` 虚拟无障碍代理节点，点击高亮焦点框并展示 `itemId`/`role`/`label`/`value`/`actionsMask`，点击 `Activate` / `Increment` / `Decrement` / `Delete` 按钮直接派发 `CanvasA11yAction`（自动纳入 `replay.js` 录制与 HMR 重放）。
- **一键 `CanvasBackingLost` 恢复**：顶部工具栏 `Backing Lost` 按钮（对应宿主 API `triggerCanvasBackingLost()`）立即清空并丢弃活跃画布的持久 `<canvas>` 背板像素、上行发送 `UplinkKind::CanvasBackingLost` 并触发全量重绘恢复。
- **全量自动化验证**：`bash scripts/test-web-ui.sh`（纯 Node 22+ 确定性通过，不强依赖浏览器，已接入 `scripts/test-ui-native.sh` 与 `scripts/ci.sh` `[7/7]`）覆盖 14 类 `ViewKind`、17 条 `DownlinkOp`、`"LCDS"` v1 全 17 条指令与像素回读、损伤并集增量契约、同步 `canvasPointer` 仲裁、虚拟无障碍与 `Backing Lost` 恢复、内置双画布根以及仓外只读多包全特性工程端到端像素与 `--watch` HMR 验证。

### 与真机 / 模拟器的平台差异边界（封版前必须回归）

Web 实时预览用于日常快速迭代与协议验证，**不能替代**封版前在真实宿主上的验收：
- **字体排版与测量**：浏览器使用 Canvas 2D 字体测量器与 CSS 排版；iOS 使用 CoreText、Android 使用 StaticLayout，字体回退、基线、硬换行及动态字号精确像素存在平台差异。
- **输入法与凭据**：浏览器 `<input>`/`<textarea>` 无法完整等价替代 UIKit/Android 的原生 IME 组合态候选词、选区手柄、验证码自动填充与 Passkey 认证。
- **滚动惯性、手势与返回键**：浏览器滚轮/指针事件不完全等价原生 `UIScrollView`/RecyclerView 弹性阻尼、iOS 侧滑返回及 Android Predictive Back（API 33+ `OnBackInvokedCallback`）。
- **内存、线程与渲染管线**：JS 运行时无 Perceus RC 物理释放/RSS/ASan 内存错误检测及 Android ART GC / JNI 引用计数压力；封版前必须执行 `scripts/test-ui-native.sh`（含 C11 Release RSS + ASan/UBSan）、iOS Simulator（`scripts/test-ios-ui.sh` / `scripts/build-ios-ui.sh --smoke-test`）与 Android API 35 模拟器（`BASIS_ANDROID=required bash scripts/build-android-ui.sh test` / `smoke`），真机帧率与功耗需单独实测。

## 完整 Phase 2 与全仓统一门禁

在主仓（保持默认 `src/ui_native/entry.mbt` 未被临时替换）运行：

```bash
# 1. 公开门面与 0 ignore( 结构门禁（含 17 项负向变异自测）
python3 scripts/check-ui-facade.py
python3 scripts/check-ui-facade.py --self-test-mutations

# 2. Web 实时预览宿主自动化套件（纯 Node 22+，含 LCDS 17/17 像素、仓外全特性工程与 --watch HMR）
bash scripts/test-web-ui.sh

# 3. 仓外独立多包综合业务端到端验证（C11 + macOS iOS .app --smoke-test + Android API 35 smoke）
bash scripts/test-external-app.sh

# 4. Phase 2 完整原生套件（C11 Release 200 轮 RSS + ASan/UBSan + Q-01/Q-02/Q-03 黄金 + Android JNI Clang 42 方法 + 本机 iOS Simulator 全量用例 + test-external-app.sh + test-web-ui.sh）
bash scripts/test-ui-native.sh

# 5. 全仓 7/7 阶段统一门禁（覆盖 Phase 1 + Phase 2 全部回归）
bash scripts/ci.sh
```

> 注意：`scripts/test-ios.sh`、`scripts/test-ios-ui.sh` 与 `scripts/build-ios-ui.sh --smoke-test` 独占本机已启动的 iPhone 模拟器，请串行运行，避免并发启动多个模拟器测试进程。

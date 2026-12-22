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

## iOS Simulator 进程内热重载、状态重放与原生 Dev HUD（macOS）

针对日常 UI 样式与交互迭代，`scripts/preview-ios-ui.sh` 提供**零 `python3` / 零 `npm` 运行依赖**的真实 iOS Simulator 开发态热重载预览工作流（由纯 MoonBit 原生工具 `tools/basis_tool` 提供文件监听指纹、资产安全校验与 JSON 核验）。首次构建并安装开发态 `BasisUI.app` 后，`--watch` 模式通过 `MOON_CC`/`MOON_AR` 垫片、隔离 `--target-dir`（默认 `_build/preview/<key>/`，零污染 `_build/native/`）与预编译缓存的 `iphonesimulator` 运行时 `.o` 文件，增量产出并签名独立 `app_v<N>.dylib`（经 `dlopen(RTLD_NOW | RTLD_LOCAL)` 双层命名空间隔离热切），或原子推送外部 `assets_v<M>/` 资源覆盖，**无需重跑 `xcodebuild`、`simctl install` 或重启模拟器进程（`PID` 恒定）**。

支持三种入口模式（对外部工程与资产目录严格只读零写入）：

```bash
# 1. 默认内置根（showcase_card_root）
bash scripts/preview-ios-ui.sh --watch

# 2. 单文件自定义根（不修改调用方文件）
bash scripts/preview-ios-ui.sh --custom docs/ui-v2/custom_root_template.mbt custom_orders_root --watch

# 3. 仓外只读多包工程（若未显式传 --assets-dir 且 <dir>/assets 存在则自动挂载；可追加 --no-open）
bash scripts/preview-ios-ui.sh \
  --external-mod /path/to/external-app \
  --entry-pkg acme/field_notes/pages \
  --entry-fn field_notes_root \
  --assets-dir /path/to/external-assets \
  --bundle-id lab.fluxion.external.fieldnotes \
  --app-name FieldNotes \
  --watch
```

- **开发态与真机隔离**：所有 `dlopen`、沙盒信箱（`<AppData>/Library/Caches/BasisPreview/`）与 Dev HUD 逻辑均在编译期受 `#if TARGET_OS_SIMULATOR` 隔离，在运行期仅当显式传入 `BASIS_DEV_MODE=1` 时启用；生产构建与 `iphoneos` 真机 SDK 保持零 `dl*` / 开发态符号及 `_moonbit_init == 1`。
- **确定性交互重放（`BasisUIDevReplay`）**：开发态自动录制上行交互事件（按钮按压、指针、`TextField`/`MultilineTextField` 快照、滚动偏移、`NavigationStack`/`BottomSheet`/`ModalDialog` 事务、画布无障碍动作与同步画布指针），执行连续同类事件有界合并（队列上限 `512`），热重载后先按严格排空顺序销毁并验证旧实例（`basis_ui_unregister_wake_all` -> `destroyAllViews` -> `basis_ui_dispose == 1` -> `isPoolClean` -> `dlclose == 0`），再挂载新代并按序重放（ID 漂移按 `(a11yLabel, viewKind)` 回退，删改节点安全跳过不崩溃，支持一键重置回首屏）。
- **原生 UIKit Dev HUD（`BasisUIDevHUD`）**：挂接在独立兄弟层（与 `businessContainerView` 严格分离，不污染 `activeViewCount` 与 `root_children`，折叠态悬浮胶囊外 100% 穿透），展开后提供真实 UIKit/CoreText 线框与点选属性检查、对齐 `modalA11yIsolate` 活跃交互层的 `< 44×44pt` 触控热区审计，以及跨热重载与重置持久保持的 Dark Mode / Dynamic Type `fontScale` 实时覆盖与重载/重置控制。
- **端到端回归与门禁接线**：`scripts/test-ios-preview.sh`（支持 `--phase m01|m02|m03|all`，默认 `all`）覆盖前置毒化 `python3`/`npm` 依赖检验、10 项负向判别自检、只读仓外多包工程（自动/显式资产）、单文件 `--custom` 与默认内置根、编译错误恢复、资产热刷、10 轮热重载洁净度、深层状态重放/容错/重置与 Dev HUD 几何/热区/环境覆盖，并已在 macOS 下接入 `scripts/test-native-hosts.sh` 与 `bash scripts/ci.sh`。

## 完整 Phase 2 与全仓统一门禁

在主仓（保持默认 `src/ui_native/entry.mbt` 未被临时替换）运行：

```bash
# 1. 公开门面与 0 ignore( 结构门禁（含 17 项负向变异自测）
python3 scripts/check-ui-facade.py
python3 scripts/check-ui-facade.py --self-test-mutations

# 2. 仓外独立多包综合业务端到端验证（C11 + macOS iOS .app --smoke-test + Android API 35 smoke）
bash scripts/test-external-app.sh

# 3. Phase 2 完整原生套件（C11 Release 200 轮 RSS + ASan/UBSan + Q-01/Q-02/Q-03 黄金 + Android JNI Clang 42 方法 + 本机 iOS Simulator 全量用例 + test-external-app.sh）
bash scripts/test-ui-native.sh

# 4. 全仓 7/7 阶段统一门禁（覆盖 Phase 1 + Phase 2 全部回归，macOS 下含 test-ios-preview.sh）
bash scripts/ci.sh
```

> 注意：`scripts/test-ios.sh`、`scripts/test-ios-ui.sh`、`scripts/test-ios-preview.sh` 与 `scripts/build-ios-ui.sh --smoke-test` 独占本机已启动的 iPhone 模拟器，请串行运行，避免并发启动多个模拟器测试进程。

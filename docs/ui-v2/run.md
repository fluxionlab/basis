# 运行 Phase 2 通用 `ViewCtx` 业务根（`src/ui/`）

本指南说明如何基于 `fluxionlab/basis` Phase 2 公开门面（[src/ui/pkg.generated.mbti](../../src/ui/pkg.generated.mbti)）编写任意深度递归组合的业务界面（零 `ignore(...)`，以 `.mount() -> Unit` 或 `.handle() -> @ui.ViewHandle` 终结），在不修改任何 C11 / UIKit / JNI / Java 宿主代码的前提下替换默认业务根，编译单一 `--release` 归档（`moonbit_init == 1`），并依次完成三后端、C11、iOS Simulator 与 Android API 35 验证。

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

## 方式 A：零改动工作树快速编译并验证自定义根

模板文件 [docs/ui-v2/custom_root_template.mbt](custom_root_template.mbt) 定义了一个 4 层嵌套的多组件业务根 `pub fn custom_orders_root(ctx : @ui.ViewCtx) -> Unit`（包含弹性卡片、头部状态徽章叠层、响应式标题 `Order Summary`、交互按钮 `Add Order` / `Toggle Receipt` 与条件动态子树 `mount_dynamic`，全程零 `ignore(`）。

1. **在隔离临时构建副本中注入自定义根，编译单一 `--release` 归档并校验 ABI（`moonbit_init == 1` + `#borrow`）**：

   ```bash
   bash scripts/build-ui-root.sh \
     --custom docs/ui-v2/custom_root_template.mbt custom_orders_root
   ```

   该脚本自动在 `native`、`js`、`wasm-gc` 三后端以 `--deny-warn` 检查自定义根，编译单一归档 `_build/hosts/ui_custom/ui_native.{a,c}`，调用 `scripts/check-ui-abi.py` 核验 `moonbit_init=1 exports=9 callbacks=5`，并链接严格 C11 验证器 `_build/hosts/ui_custom/basis_ui_roundtrip`（不修改工作树及 `.deps/*`）。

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
   mkdir -p _build/hosts/ui_native
   cp _build/hosts/ui_custom/ui_native.c _build/hosts/ui_native/ui_native.c
   bash scripts/build-android-ui.sh build
   ```

   产物 APK 位于 `_build/hosts/ui_native/android/outputs/apk/debug/app-debug.apk`（含 `arm64-v8a` 与 `x86_64` 两份 `libbasis_ui.so`，均核验恰好 1 个 `moonbit_init`）。在主仓未替换默认根时，接入 API 35 设备或模拟器并执行 `BASIS_ANDROID=required bash scripts/test-ui-native.sh` 可运行全部单元、黄金对账及 200 轮真实 View/StaticLayout/JNI 长稳测试。

## 完整 Phase 2 与全仓统一门禁

在主仓（保持默认 `src/ui_native/entry.mbt` 未被临时替换）运行：

```bash
# 1. 公开门面与 0 ignore( 结构门禁（含 10 类负向变异自测）
python3 scripts/check-ui-facade.py
python3 scripts/check-ui-facade.py --self-test-mutations

# 2. Phase 2 完整原生套件（C11 Release 200 轮 RSS + ASan/UBSan + Q-01/Q-02/Q-03 黄金 + Android JNI Clang + 本机 iOS Simulator >= 16 用例）
bash scripts/test-ui-native.sh

# 3. 全仓 7/7 阶段统一门禁（覆盖 Phase 1 + Phase 2 全部回归）
bash scripts/ci.sh
```

> 注意：`scripts/test-ios.sh` 与 `scripts/test-ios-ui.sh` 独占本机已启动的 iPhone 模拟器，请串行运行，避免并发启动多个模拟器测试进程。

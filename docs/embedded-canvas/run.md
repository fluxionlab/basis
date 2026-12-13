# 在滚动页里拖动图表

选择 [`@app.canvas`](../../src/app/canvas.mbt)。上下拖动蓝色方块，方块应沿竖线移动，页面保持不动。松开后在空白处向上、向下滑动，页面应能滚动往返。图表和页面共用[普通应用入口](../../src/button_native/entry.mbt)，图表以自己的局部坐标接收触摸。

## iOS

需要 Xcode 和可用的 iOS 17 或更新版本的 iPhone 模拟器。以下命令在仓库根运行，构建设备和模拟器版本，并在模拟器运行两项图表测试。把 `device` 设为脚本输出的模拟器 UDID。其它样例使用同一应用标识和产物目录，切换样例后需要重新构建。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
bash scripts/build-button-root.sh canvas
bash scripts/test-ios.sh "$PWD/_build/hosts/canvas/button_native.c" canvas
device="<模拟器 UDID>"
app="$PWD/_build/hosts/DerivedData/Build/Products/Release-iphonesimulator/Basis.app"
xcrun simctl install "$device" "$app"
xcrun simctl launch --terminate-running-process "$device" lab.fluxion.basis
```

## Android

按 [CI 配置](../../.github/workflows/ci.yml) 准备 JDK 17、Gradle 8.9、API 35、Build Tools 35.0.0、NDK 27.2.12479018 和 CMake 3.22.1，设置 `ANDROID_HOME`。在已授权的 arm64-v8a 或 x86_64 测试设备或模拟器上运行。

```bash
bash scripts/build-android.sh canvas
adb="$ANDROID_HOME/platform-tools/adb"
"$adb" install -r _build/hosts/canvas/android/outputs/apk/debug/app-debug.apk
"$adb" shell am start -n lab.fluxion.basis/.CounterActivity
```

## 回放

在 macOS 运行 `bash scripts/ci.sh`。Android 专用作业连接 API 35 模拟器后运行 `BASIS_ANDROID=required bash scripts/ci.sh`。两者都从[同一输入表](../../src/app/canvas_wbtest.mbt)生成平台回放，按 [E1](reference/replay.md#e1) 检查 11 帧、6 次同步回调、局部重绘、拒收后恢复、原生滚动和无后续帧的销毁。平台首次挂载后应能直接拖动。完整帧记录见 `_build/hosts/canvas/` 的 `memory.txt`、`roundtrip.txt`、`ios.txt` 或 `android-run.txt`。缺少 Android SDK、NDK、Gradle 和设备时，本地 Java 和 JNI 编译仅验证接口，Android 设备行为须由上述专用作业另验。

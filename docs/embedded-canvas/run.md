# 在同一滚动页操作图表和白板

选择 [`@app.canvas`](../../src/app/canvas.mbt)。上下拖动蓝色方块，方块应沿竖线移动，页面保持不动。松开后在空白处向上、向下滑动，页面应能滚动往返。图表和白板共用[普通应用入口](../../src/button_native/entry.mbt)，各自在自己的局部坐标中接收触摸。

图表下方是白板。依次点「底图」「红块」「蓝块」，能看到灰色底图上有两块相互重叠的半透明色块。按住红块左侧向右拖一点，然后把蓝块向右拖开，原来的重叠处应只剩红色。图表的标记保持原位。「撤销」按添加顺序倒退，每次删除一层。三次撤销后白板透明，再点「红块」会回到初始位置。每种图元同时最多一份，重复点对应按钮不会再叠一层。

## iOS

需要 Xcode 和可用的 iOS 17 或更新版本的 iPhone 模拟器。以下命令在仓库根运行，构建设备和模拟器版本，并在模拟器运行三项画布测试。把 `device` 设为脚本输出的模拟器 UDID。其它样例使用同一应用标识和产物目录，切换样例后需要重新构建。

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

在 macOS 运行 `bash scripts/ci.sh`。Android 专用作业连接 API 35 模拟器后运行 `BASIS_ANDROID=required bash scripts/ci.sh`。两者都从[同一输入表](../../src/app/canvas_wbtest.mbt)生成平台回放，按 [E1](reference/replay.md#e1) 检查 11 帧、6 次同步回调、局部重绘、拒收后恢复、原生滚动和无后续帧的销毁。[E2](reference/replay.md#e2) 连续回放 13 帧，覆盖增删图元、两次拖动、尺度翻倍、单块背板丢失和恢复。缩放和丢失由回放触发。确认后按同尺度全量重绘对照两块画布的像素。完整帧记录见 `_build/hosts/canvas/` 的 `memory.txt`、`roundtrip.txt`、`ios.txt` 或 `android-run.txt`。缺少 Android SDK、NDK、Gradle 和设备时，本地 Java 和 JNI 编译仅验证接口，Android 设备行为须由上述专用作业另验。

Android 的 `ChartTest.surfaceLoss` 还会在红块和空白处按下，分别在正常、背板丢失待恢复、背板恢复后抬起或取消。每次回调返回时检查触点、捕获、父级拦截和同号重按，日志中应有 12 条 `ChartLoss`。iOS 的白板测试还会在丢失后向图表和白板重复发送按下，检查原触点仍能结束、迟到的抬起无效。

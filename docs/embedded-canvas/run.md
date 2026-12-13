# 在同一滚动页操作图表和白板

选择 [`@app.canvas`](../../src/app/canvas.mbt)。左右两个蓝色标记分别为 P 和 Q。用两根手指同时上下拖动，标记应沿各自的竖线移动，页面保持不动。先放开一根，另一根仍能独立拖动。全部放开后在图表空白处向上、向下滑动，页面应能滚动往返。图表和白板共用[普通应用入口](../../src/button_native/entry.mbt)，各自在自己的局部坐标中接收触摸。

图表下方是白板。依次点「底图」「红块」「蓝块」，能看到灰色底图上有两块相互重叠的半透明色块。按住红块左侧向右拖一点，然后把蓝块向右拖开，原来的重叠处应只剩红色。图表的标记保持原位。「撤销」按添加顺序倒退，每次删除一层。三次撤销后白板透明，再点「红块」会回到初始位置。每种图元同时最多一份，重复点对应按钮不会再叠一层。

图表顶部两个标记之间有一个「甲」字。向上滚动，在白板下方还能看到独立的原生标签「甲」。两处使用同一份已排版的文字。拖动标记或操作白板时，两个字都应保持不变。

## iOS

需要 Xcode 和可用的 iOS 17 或更新版本的 iPhone 模拟器。以下命令在仓库根运行，构建设备和模拟器版本，并在模拟器运行五项画布测试。把 `device` 设为脚本输出的模拟器 UDID。其它样例使用同一应用标识和产物目录，切换样例后需要重新构建。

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

## 使用读屏操作

开启 VoiceOver 或 TalkBack，依次浏览「标记 P」「标记 Q」「白板操作区」。P 和 Q 可用增减操作沿竖轴移动，每次 16 个逻辑单位。减小 P 的值，确认它从 80 变成 64，Q 保持 80。激活「白板操作区」添加红块，接着应能访问「红色方块」。在它的自定义操作中选「向右移动」，确认位置由 (40,48) 变成 (48,48)。选「删除」后，方块消失，焦点应回到白板操作区，可以再次添加。红、蓝两块都支持上下左右每次 8 个单位的移动和单独删除。原生工具栏的「撤销」仍按添加顺序删除。

## 回放

在 macOS 运行 `bash scripts/ci.sh`。Android 专用作业连接 API 35 模拟器后运行 `BASIS_ANDROID=required bash scripts/ci.sh`。两者都从[同一输入表](../../src/app/canvas_wbtest.mbt)生成平台回放，按 [E1](reference/replay.md#e1) 检查 11 帧、6 次同步回调、局部重绘、拒收后恢复、原生滚动和无后续帧的销毁。[E2](reference/replay.md#e2) 连续回放 13 帧，覆盖增删图元、两次拖动、尺度翻倍、单块背板丢失和恢复。缩放和丢失由回放触发。确认后按同尺度全量重绘对照两块画布的像素。完整帧记录见 `_build/hosts/canvas/` 的 `memory.txt`、`roundtrip.txt`、`ios.txt` 或 `android-run.txt`。缺少 Android SDK、NDK、Gradle 和设备时，本地 Java 和 JNI 编译仅验证接口，Android 设备行为须由上述专用作业另验。

Android 的 `ChartTest.surfaceLoss` 还会在红块和空白处按下，分别在正常、背板丢失待恢复、背板恢复后抬起或取消。每次回调返回时检查触点、捕获、父级拦截和同号重按，日志中应有 12 条 `ChartLoss`。iOS 的白板测试还会在丢失后向图表和白板重复发送按下，检查原触点仍能结束、迟到的抬起无效。

[E3](reference/replay.md#e3) 的六段回放覆盖两种结束顺序、越界、父级接管、取消全部、局部卸载，以及触摸和辅助操作对照。每段重新挂载。局部卸载由回放发送，不需要手动找到卸载按钮。统一门禁核对 32 帧、38 个外部输入回调和 6 次关根。观察 `ChartE3` 中最后一列的原生保护状态或语义元素顺序。帧末的 `PQBR` 表示 P、Q、白板操作区和红色方块。系统读屏开启时的实际播报和焦点移动仍需在设备上按上一节追验。

[E4 a](reference/replay.md#e4) 在 iOS 的 `testSharedParagraph` 和 Android 的 `sharedParagraph` 中模拟换绑、延迟绘制、先移除标签再卸载图表。观察 `ChartE4 frame` 后的帧号、标签 ID、图认领、图退役、测量、测量退役和最终回收累计数。第 1 帧短暂出现的「乙」已回收，第 2 帧移除原生标签后图中仍有「甲」，第 3 帧只剩未结束的绘制，第 4 帧最终回收累计数变为 2。另有两行 `ChartPool`，分别验证拒收即关闭和重试后换池。详见[逐帧记录及复验步骤](evidence/cycle-7/README.md)。

[E4 b、c](reference/replay.md#e4) 在同一组测试中继续执行。查看 `ChartE4 state` 的运行号、帧号、当帧提交次数，后接与 `frame` 相同的资源计数。运行 0 先拒收从甲到乙的改变，下一次没有输入的帧恢复乙，完成旧绘制后才回收甲。随后页面变宽、尺度加倍、丢弃白板背板、替换宿主和文本池。过期按下无效，新代将 P 拖到 64，最后一帧没有提交。运行 1、2、3 各在按住 P 且绘制尚未结束时关闭，随后结束该次绘制。每次都应出现 `ChartE4 closed`，其中 `freed=1 clean=1`。这些故障与重连由自动回放注入，普通页面无需手动触发。参见[复跑命令、核对表与设备待验项](evidence/cycle-9/README.md)。

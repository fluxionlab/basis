# M-01 S2 模拟器复验

在仓根执行下列命令。工具链版本、依赖和本机缺项在 [environment.txt](environment.txt)。[interfaces.txt](interfaces.txt) 和 [ci.txt](ci.txt) 记录最终检查结果。CI 摘录保留实际用例发现、W1 判定、资格化及退出码。完整原始输出在本轮工作树的 `_build/s2-final-ci.log`。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/update-mbti.sh
git diff --exit-code -- 'src/**/*.mbti' 'src/*.mbti'
bash scripts/ci.sh
python3 scripts/check-editor-coverage.py --ios _build/hosts/editor/ios.txt
```

## 共同回放

- 输入来自 `src/app/editor_wbtest.mbt` 的 `window_sizes`、`w1`，经 `scripts/editor-journey.py` 生成原生表。三后端内存与 C11 的 W1 输出相同，分别留存 [memory.txt](memory.txt)、[c11.txt](c11.txt)。[ios.txt](ios.txt) 取自两种密度的 UIKit 实测和独立的手势测试，单独核对该文件可用 `python3 scripts/check-editor-coverage.py --ios docs/windowed-list/evidence/cycle-2/ios.txt`。
- 各规模各档 8 帧含首挂、空闲、5 次位置报告和 key 1 离场后按原 tag 投递「旧」。action 为半点，-1 为空 tick，-2 为迟到输入。UIKit 的 mode=2 使用 2 倍显示特征，mode=0 使用窗口实际密度。scale 是本次实际求解比例。offset、content、rows 的几何量都为物理像素。rows 按 key、tag、行顶、高、宽、屏幕行顶排列。最后一项取自 UIKit 坐标转换。行高由独立累计并对齐的上下边相减。3 倍下 482.5 点取 1448 像素，首见 key 11。
- work 依次为该帧提交次数、累计宿主文本测量、框写入、编辑值安装、物理分配、物理重绑、该帧重绑和控件峰值。stats 按 C 枚举 0 至 EDITOR_FIRST 读取。UIKit native 依次累计 UITextField 的 layoutSubviews、intrinsicContentSize 和 sizeThatFits 合计、快照、输入判定、送入应用的滚动和显式偏移写回。各位置检查子视图、存续对象和新旧 tag、委托、焦点、原生快照、逻辑作用域和行节点身份。每次销毁前再触发滚动，检查未 tick 时的释放、弱引用和调度。
- 小表每帧在独立 Runtime 按同一显示比例完整冷求解，对照实际布局根与每个物化行的框和内容。另在 `testWindowBounds` 检查前 28 个行尾及其前一物理像素、滚到底后视口从 120 改成 200 再恢复 120。扩大后位置为 1344，恢复不跳动。
- `testWindow` 用直接设位置验证固定输入。`WindowGestureTests/testInertialScroll` 由独立 XCUITest 进程向运行中应用发送快速上滑，回放专用启动参数选 1000 行。coast 行依次记录系统开始拖动次数、减速中滚动回调、减速中窗口批次、正常结束减速次数、物理重绑、显式偏移写回、首见 key 和结束位置（点）。速度和帧数可变。要求拖动、结束各一次，减速期间存在多次滚动和多批窗口提交，发生重绑且无校正写回。各条测试由编译出的两个 bundle 符号和实际 xcresult 对账。
- [precision-red.json](precision-red.json) 记录首次 3 倍密度把转换前后的浮点 CGSize 逐位比较导致的验证失败。改为两边分别验证物理像素整数性（误差不超过百万分之一像素）并比较整数，仍按逐边独立参考核对。首次脱离 CI 单独调用 Python 时未加入 MoonBit PATH，补入后复跑。五个 UIKit 变异由 `scripts/test-host-failures.sh` 对本次真实输出执行，要求错边、旧 tag、漏帧、未知帧、缺失减速各自退出 1。再从最终记录单独变异二次平移、首见 key、控件峰值、多余保留、旧输入、空闲遍历、清理和减速批次，均拒绝并在恢复后通过，见 [qualify.txt](qualify.txt)。

## 卸载顺序回归

[prior-ci.txt](prior-ci.txt) 是自查修复前的门禁摘录。旧 E 系列检查提交后状态，未覆盖同步失焦回调。在普通三行编辑器聚焦 C，执行已有 action 10，把该位置替换为 E。在系统 UITextFieldTextDidEndEditingNotification 内读同一位置。初版提前拆除所有离场控件，通知仍读到 C，见 [resign-red.txt](resign-red.txt)。直接重绑只取本次离场中即将再用的对象，其余移除恢复到安装新框、值之后。[resign-green.txt](resign-green.txt) 是同一断言改后复跑。最终门禁还核对通知内新框。任务基线 d7507e9 在仓内独立克隆仅加入该用例后跑原 editor 归档和 XCTest，见 [resign-baseline.txt](resign-baseline.txt)。

同类检查覆盖 editor 唯一批量应用入口。交集保留，窗口进出只在本批次换绑，未复用的真正删除遵循末尾卸载。初装失败、新旧宿主交接和整体销毁没有同一棵树上的替换目标，沿用已有释放断言。W1 没有焦点保留动作，W3 跨窗口保焦交错归 M-02。

## 未实测

Linux 的 `bash scripts/ci.sh`、完整 Android 的 `BASIS_ANDROID=required bash scripts/ci.sh`、iOS 和 Android 真机仍留待对应平台。Android 本机只执行 Clang C/JNI 语法、ABI 和既有脚本门禁，W1 Views 仍归 M-03。未用模拟器结果推断真机性能。

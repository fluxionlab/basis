# c4 M-02 S3 复验

产品检查点 e49ad67。完整 G 日志为仓内 _build/window-s3-ci.log。在仓根执行以下命令。版本见 [tools.txt](tools.txt)，接口结果见 [interfaces.txt](interfaces.txt)。只读上游，未新增接口。尺寸输入沿用 Column.windowed_editors 的按 key 回调。尺寸改变时对该项发 RxList.set，可保持原文本。重排沿用既有尺寸。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh
bash docs/windowed-list/evidence/cycle-4/run-anchor-probe.sh
```

[ci.txt](ci.txt) 摘录各道发现、判定、负例和退出结果。原始逐帧输出见 [memory.txt](memory.txt)、[c11.txt](c11.txt)、[ios.txt](ios.txt)。memory.txt 为 native，js 与 wasm-gc 另在门禁独立回读。W1、W2、W4Head 和 W4Batch 来自 src/app/editor_wbtest.mbt 的输入表，脚本生成原生测试输入。W4Head 是 120 点头插的结构结果。W4Batch 对照同批写入、替换、重排、重复拒绝、修正、全替换、清空。仅作 W4 的结构子集。提交拒绝与重连等 S4 再核对。

## 判定

- check-editor-coverage.py 用整表序列计算独立坐标、交集、锚点、框、值、指令与工作量。按轨迹、规模和步号逐项对账。每个记录的 offset、content、rows 用物理像素，行依次列出 key、tag、内容 y、高度、宽度、屏幕 y。新增轨迹再列一个 UTF-16 单元，空值为 0。原生 UIKit 用实际坐标转换。内存、C11、UIKit 还直接核对各层身份、字段与资源，fixture 90 比较已提交布局及映射，初始 32 行的样本每帧另建全量树验证。
- work 和 stats 沿用 c2 的口径，详见 editor.h 和 App.stat。stats[34] 是实际访问重建索引项的累计数，区分首挂、后缀传播和单项变更。stats[35:37] 是二分探测及窗口投影累计。stats[37:41] 是行与节点峰值、当前间距节点、当前首见 key。实际宿主应用框和值另计。UIKit native 列为累计 layoutSubviews、intrinsicContentSize 与 sizeThatFits、快照、同步决策、上报滚动及显式偏移写入。初次校验将 Clear 的校正命令误计为实际 setter。UIKit 缩小内容后自动归零，两种密度实际均保持累计写入 2，已区分下行指令和真实调用。
- 业务文本、尺寸与边界补丁按整批验证，旧投影直到恢复唯一才改变。2 倍下 W2 头插、首行加高、跨窗移动的偏移为 111、123、171.5 点。两档大表峰值均为 5 行、8 节点，累计投影 56 行。尾项两次 SetAt 各访问 1 项，第一次无求解和提交，第二次仅变 1 框，新增创建与测量均 0。两档大表累计重建 5001、50001 项，含初装、头插和变高后的实际累计高度传播、两次跨窗移动、删除和两次单项宽度更新。普通滚动无索引重建。W4Batch 的全替换输入和索引更新均为 4 项，旧键表解绑仍按旧长度计。
- G 从共用原始数据注入错位、漏行和额外行。新增头插丢锚、额外测量、旧宽、拒绝时串写、ReplaceAll 身份变化、头插漏帧及 UIKit 的错锚、串写。附加 [自查](anchor-probe.mbt.txt) 从八行、两个显示密度、全部首见行、行内 0 与 13、全部单项移动和删除组合验证锚点、身份和退出。每个后端 2304 次，见 [matrix.txt](matrix.txt)。范围限上述输入。

## 先红后绿

- [red.txt](red.txt) 和 [green.txt](green.txt) 是同一插入、变高与局部宽度用例。在 a3fe8c3 的产品代码上头插后仍是 61，应为 111。修后以相同测试核对 111、123 和仅一次局部读取。
- [ios-red.txt](ios-red.txt) 为加入 W2 时初次 XCTest 的失败，W2 n=32 step=7 在 3 倍密度下根内容底边为 4672.5 像素，末行实际对齐到 4673。上游 .deps/layout/src/geom/pixel_grid.mbt 的 round_layout_frame_to_pixel_grid 只对齐 rect。滚动范围下发和夹紧都要用相同的绝对边缘对齐规则。以 [bottom-red.txt](bottom-red.txt) 中相同原因的 3 倍末边、密度来回变更用例独立复现，修后见 [bottom-green.txt](bottom-green.txt) 与 ios.txt。现在 4673 像素的内容，360 像素的视口，实际到底偏移 4313，最后的屏幕底边正好 360。既有 W1 总高度为整点，未触发此差异。与 c2 行交集边界问题同属绝对边缘规则，影响的是原始内容尺寸和滚动上限。本步在三端对照首挂、局部更新、整表替换、清空和上下边缘，在内存另做密度切换。未改变上游。
- 本机未运行 Android 设备与 Linux、真实手机。Android 仅执行 Clang C/JNI 及 ABI。Android 系统控件与窗口化自动化属于 M-03，环境移交沿用设计 G。

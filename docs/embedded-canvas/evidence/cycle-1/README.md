# M-01 S1 复验

产品检查点 `b0900a3`。工作区和版本见 [environment.txt](environment.txt)。在干净克隆按任务文件配置三个上游路径和 BASIS_JAVA_DEPS 后，从根运行以下命令。CI 依次跑三后端、真实归档及负对照，最后三条分别复核两路记录、重做实现扰动和测量已编译的程序。

```sh
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
bash scripts/ci.sh
python3 scripts/check-canvas.py c11 _build/hosts/canvas/roundtrip.txt _build/hosts/canvas/memory.txt
bash docs/embedded-canvas/evidence/cycle-1/qualify.sh
python3 docs/embedded-canvas/evidence/cycle-1/measure.py
```

## 证据读法

- [gates.txt](gates.txt) 摘录真实运行。另见 [完整 E1 输出](records.txt) 和 [负对照](mutants.txt)。两路都消费 `src/app/canvas_wbtest.mbt` 中的 canvas_e1，C 由 `scripts/canvas-journey.py` 生成，走 `scripts/build-button-root.sh canvas` 的普通入口。第 0–10 帧在同一实例内连续执行。表中的坏帧变异用于另一组独立测试。最初用 0 改宽度最高字节仍是有限正数，不能证明非法，改为负数后才纳入 27 项同源变异。
- 结构路径用 render_frame，自编码后以 decode_frame 与原结构比较。真实归档走 render_frame_wire。两路完整数据由 `scripts/check-canvas.py` 逐字对照独立计算的帧头、布局、损伤、变换、颜色和指令顺序，并交叉比对输出。每次尝试一个 520 字节下行批次，共四次，确认三次。第 0、5 帧分别因首挂、拒收恢复全绘。第 3、4 帧为 24×40，后者拒收。其它七次 tick 无下行。两端每次 tick 都对持久背板的 40960 像素检查固定场景的独立冷绘，实际图元中心与预期另验。
- `input` 每行依次为帧号、指针、输入类型、局部 x 和 y、即时响应位、路由中指针与捕获数、该类事件累计送达数。第 8 帧前的 Down 和 Cancel 分别记录。响应位低三位依次为消费、捕获和阻止父级。外部轮事件不属移动触摸。Enter、Leave 由路由生成。退出还检查关根时仍在捕获的流，关闭后拒收回调，无后续 tick。
- `frame` 后依次为帧号、批次数、已确认基准、展示中心、滚动量、屏幕中心、同步测量次数。末列累计字段 0–16 取 `basis.h`，17–30 取 `canvas.h`。一次构建、一次布局、0 缓存命中、2 次未命中、2 个变化框、6 次直接仲裁、0 文本测量、0 订阅或列表补丁。此切片无原生文本排版、平台视图、段落或异步任务。宿主视图操作与平台排版计数待 S2。
- K1 按上游 17 种 RenderOp 核对。当前只接收一层平移、弹出及不透明纯色矩形。其余 14 个操作码和未知 0、18 分别拒收，另查合法但未支持的平衡裁剪。K2 按上游 7 种 PointerEventKind 及 Clang 解析的 4 个触摸类型核对，拒收输入 8 项及重复 Down。两条路径合计各 23 行，包含退出与非法输入汇总。计时单位为每行，`check-canvas.py` 只计判定器，`measure.py` 含进程启动及输出，均取五次中位。无需将其外推为设备帧耗时。
- `qualify.sh` 在仓内副本里改实际实现。省略恢复重绘会漏掉第 5 帧提交。省略 remove_pointer 时第 6 帧 Up 后仍有 1 个指针，两次关根失败。还原后再跑同一判定器。CI 对两路另做损伤与指针记录扰动、未知输入和整个原生门禁缺失检查。

本步只报告 Memory 和本机 macOS C11 的 E1 结果。iOS 现有其它样例继续作回归。Android 此机仅检查 JNI、Java 编译和所有权，SDK、NDK、Gradle、设备及 Linux 作业未实跑。画布双端接线、实际滚动手势和原生像素属于 S2；其后的白板、共享文字、恢复交错见设计计划。

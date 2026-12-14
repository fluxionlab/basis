# c2 M-01 S1 续修复验

检查点 `e4ba18d`。在任务约定的干净克隆设置三个上游和 BASIS_JAVA_DEPS 后运行以下命令。环境见 [environment.txt](environment.txt)。

```sh
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
bash scripts/ci.sh
bash docs/embedded-canvas/evidence/cycle-1/accept1.sh
bash docs/embedded-canvas/evidence/cycle-2/qualify.sh
python3 docs/embedded-canvas/evidence/cycle-1/measure.py
moon test --target native ./src/app/canvas_boundary_wbtest.mbt -v > _build/tmp/bounds.txt
python3 scripts/check-canvas.py moon-bounds _build/tmp/bounds.txt
python3 scripts/check-canvas.py bounds _build/hosts/canvas/bounds.txt
```

## 先红后绿

原验收探针保持相同输入和判据。[修前](red.txt) 三后端各有命中 8/16 错、尺寸 6/15 卡帧、滚动 3/4 越界，C11 命中错 8、卡帧 6，脚本退出 1。[修后](green.txt) 三后端各三项通过，C11 两类失配为 0，脚本退出 0。原尺寸 15 组里 12 组接受，宽 0.125、比例 2 的三种入口均在变更前拒绝。已接受的都能连续 tick。

[Memory](memory.txt) 与 [C11](c11.txt) 的常驻回归按 `scripts/check-canvas.py` 独立期望判定。除原 E1 外，前者覆盖 71 组，后者覆盖共同的 55 组。

- EC-C1-01。命中用已展示场景，Move 只写业务值，进入禁止输入重入的提交段才更新场景。失败时恢复原矩形，保留业务值和原捕获。16 组为已确认、待提交、拒绝、恢复 × Up 或 Cancel × 局部 64 或 48。按背板色值和固定轨迹双重核对下一次 Down，继续检查再确认后的捕获、业务值和退出。
- EC-C1-02。历史 FR-03、WL-C5-01 的普查对象是标签或行。画布的首挂、调整和换代共用一处视口预检及布局约束。任一轴没有可用物理像素时拒绝，旧宿主仍能继续拖动。其它场景用布局保证图表至少一个物理像素，解码仍严格检查正尺寸。13 组宽、高、密度在三个入口各跑一次，包括半像素、整像素、上限、极低密度及按中心对齐后两边重合的情形。
- EC-C1-02 另查出浮点共同边缘反例。宽 450.4、高 480、比例 0.0072，右边界与页面相同，但逻辑原点加宽度比页面多一个浮点步长。见 [Memory 修前](rounding-red.txt)、[C11 修前](rounding-red-c.txt)、[C11 修后](rounding-green-c.txt)。C11 额外复现以此三元组替换旧探针首个输入，三入口卡帧从 3 降到 0。现已作为固定尺寸行 12 纳入回归。两端比较共享边缘的差值，不放宽尺寸或引入容差。
- EC-C1-03。历史 WL-C1-01 只含编辑列表。Memory 在确认后发布页面和滚动上限，并以同一上限校正偏移。拒收时保持原上限和偏移。16 组覆盖四种高度、两种初始偏移和正常或拒收恢复两支，480 高度不变时两支均为空闲对照。检查越界滚动被拒绝以及实际命中。C11 的 Screen 是测试回放，未提供独立滚动入口。真实平台手势留待 S2。

[实现扰动与还原](mutants.txt) 含原 E1 的两个扰动和三个缺陷的五个变体。旧 cycle-1/qualify.sh 的 K1 扰动会使拒收后的第 5 帧缺失。修复确认前命中后，错误版本还会在第 8 帧 Down 处提前触发真实断言，旧脚本原先要求执行成功后再检出 22/23，因此以退出 2 结束。本轮用 [更新的验证脚本](qualify.sh) 保留同一实现扰动，直接核对缺帧、原展示 64、错误的第 8 帧响应和判定器拒绝，再还原通过。c1 的原始证据保持不变。

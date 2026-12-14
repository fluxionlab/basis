# KE-C7-01 的独立复现

检出 097eba2。先运行 G，再在另一个仓内隔离克隆中使用同一个 editor 回放入口。附加片段只调用现有应用和 XCTest 辅助函数。这里的 `E` 为主仓本证据目录的绝对路径。在克隆内准备依赖后复制 G 的 `_build/hosts/editor/button_native.c` 到克隆根，或用 `bash scripts/build-button-root.sh editor replay` 生成同一入口并改用对应路径。

```sh
cp "$E/accept-memory.mbt" src/app/accept7_wbtest.mbt
for target in native js wasm-gc; do
    moon test --deny-warn --target "$target" src/app/accept7_wbtest.mbt
done
for part in extra variants; do
    python3 - "$E/accept-$part.m" <<'PY'
from pathlib import Path
import subprocess, sys
path = Path("platforms/ios/EditorTests.m")
base = subprocess.check_output(["git","show","HEAD:"+str(path)], text=True)
path.write_text(base.replace("- (void)testReplay",Path(sys.argv[1]).read_text()+"\n- (void)testReplay"))
PY
    bash scripts/test-ios.sh button_native.c 3
done
```

`accept-probe.txt` 和 `accept-probe.json` 为 extra 片段的输出及 xcresult 摘要。testMarkedHandover 从 E1 的输入 0、1、2 到 E3 的 80，再按新宿主当前版本写 74。系统输入已无标记，业务仍认为存在，回写留在暂存队列。testMarkedRejectedHandover 与 testFocusMoves 是正常对照。

`accept-variants.txt`、`accept-variants.json` 和 `accept-variants-tests.json` 为 variants 输出、摘要和完整测试结论，摘要只列首个失败。第二次执行后 shell 包装尝试赋值只读的 status，直接从已完成的同一 xcresult 用 `xcrun xcresulttool get test-results summary` 和 `tests` 读取。每条路径核对换宿主后首帧加 3 个空闲 tick。与同输入的 `accept-memory.txt` 对照，内存三后端均通过。首次用文件过滤器未选到测试，已用显式测试文件路径核验每端实跑 1 项、各 6 条路径。

| path | 换宿主之前 | 内存与业务 | UIKit |
| --- | --- | --- | --- |
| 0 | 已组合，已暂存 | ni v2 [0,2) | ni v2 无标记 |
| 1 | 同 0 再重排拒帧 | ni v2 [0,2) | ni v2 无标记 |
| 2 | 组合事件尚未刷新 | ni v2 [0,2) | ni v2 无标记 |
| 3 | 同 0，再结束保留原文 | ni v3 无标记 | 相同 |
| 4 | 同 0，再取消 | 空 v3 无标记 | 相同 |
| 5 | 同 0，再提交 | 你 v3 无标记 | 相同 |

基线 5a4c760 无编辑根和该换代入口的编辑路径。这里验证的是宿主交接后实际编辑状态与已确认业务快照一致，未实测真机键盘候选栏。

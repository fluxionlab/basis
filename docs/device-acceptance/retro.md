# Q-10 双平台设备验收与原生对照 · 2026-12-14

本任务属于队列 `prompt/basis-mobile.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）向用户报告之后，使用 `prompt/skill/new-codex-session.md` 中的方法启动一个新的 chat，prompt 为 `Please execute prompt/basis-mobile.md`，启动参数 `-w /Users/draco/Work/fluxionlab/basis/main --model gpt-6.3-astra --effort high`，只要启动就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

<!-- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-14 -->

## d0 主 agent

gpt-6.3-astra High，用量无，活动墙钟约 17 分钟（含基线门禁 16 分 20 秒）。首次立项，无上轮预期。按 [任务](device-acceptance-task.md) 和 [设计](device-acceptance.md) 组织 B 类两份契约，首次实测及正反例见 evidence/d0。统一门禁退出 0，本机未具备的实测项不计通过。预计评审可亲自重跑 K1 的 93 条与 K2 的 43 条，并核实两处漏项均被拒绝，约 5 分钟。下一步独立审查四条件。

### 06:55:23 派发 d0 独立评审

首次立项，跨层观测、输入时序和资源，gpt-6.3-astra High，用量无，派发耗时不足 1 分钟。等待账本结论。

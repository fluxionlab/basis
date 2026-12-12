# keyed-editor · 2026-12-12

本任务属于队列 `prompt/basis-mobile.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）向用户报告之后，使用 `prompt/skill/new-codex-session.md` 中的方法启动一个新的 chat，prompt 为 `Please execute prompt/basis-mobile.md`，启动参数 `-w /Users/draco/Work/fluxionlab/basis/main --model gpt-6.3-astra --effort high`，只要启动就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

<!-- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-12 -->

## d0 主 agent · gpt-6.3-astra High

首次立项，前轮无。按用户指定生成 B 类任务，详见任务、设计及 evidence/d0。基线首次窗口断言失败，预启动后 G 全过，未声称修复。预期两份契约切片可复核、五步覆盖 Q-03，由独立评审核对。用量无，活动 18:34 至 18:39。

- 18:39:19 派发首次立项独立评审，gpt-6.3-astra High，跨层设计与输入时序。预计 3–6 分钟，用量无。

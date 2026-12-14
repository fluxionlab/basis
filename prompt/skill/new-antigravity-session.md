# 启动新的 Antigravity 会话

在当前 Antigravity 环境中通过本地 `ConversationService`（Connect HTTP+JSON）创建新的独立会话并提交提示词。

## 前置环境变量

在 Antigravity agent 的 shell 中由运行时自动注入：

- `ANTIGRAVITY_LS_ADDRESS`：`host:port`（无协议前缀）
- `ANTIGRAVITY_CSRF_TOKEN`：CSRF 令牌
- `ANTIGRAVITY_PROJECT_ID`：当前所属项目 ID

## 启动命令

启动独立会话执行队列或新任务（以 `Please execute prompt/basis-mobile.md` 为例）：

```bash
curl -sS -X POST \
  "http://$ANTIGRAVITY_LS_ADDRESS/product.v1.ConversationService/CreateConversation" \
  -H "Content-Type: application/json" \
  -H "Connect-Protocol-Version: 1" \
  -H "x-antigravity-csrf-token: $ANTIGRAVITY_CSRF_TOKEN" \
  -d '{
    "projectId": "'"$ANTIGRAVITY_PROJECT_ID"'",
    "model": "pro",
    "prompt": [{"text": "Please execute prompt/basis-mobile.md"}]
  }'
```

## 说明

- 目标模型要求为 **Gemini 4 Neon High**（复杂任务可上升至 **Gemini 4 Neon Extra High**）。`ConversationService/CreateConversation` 的 `model` 字段支持模型 ID 或档位别名（如 `"pro"`）；在无法通过接口单独选择 `Extra High` 时，以 `"pro"` 或默认高档启动，并在会话内或运行记录中注明实际模型配置。
- 主从编排任务内的子 agent（工作者、验收者、独立评审）不使用 `ConversationService`，而是使用 Antigravity 原生 `invoke_subagent`（`TypeName="self"`，`Model="inherit"` 继承主会话的 Gemini 4 Neon High；复杂任务可按平台能力升级）与 `send_message` 续用/双工通信。
- 收到返回的 `conversation.id` 即表示新会话已启动，调用方可结束当前轮次，不要重复派发。

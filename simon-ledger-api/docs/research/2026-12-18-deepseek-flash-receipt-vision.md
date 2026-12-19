# DeepSeek-Flash 视觉小票直连评估（2026-12-18）

## 结论

`deepseek-flash` 可通过 Responses API 直接接收小票/收据图片（`input_image`，base64 data URL），
并按现有 draft-v2 JSON Schema 输出草稿。该路径为**可选开关**，默认关闭；默认仍走
「腾讯 OCR + 文本语义解析」管道。

## 请求结构

- `input` 为内容数组，包含：
  - `{"type":"input_text","text":"<账本上下文 JSON>"}`
  - `{"type":"input_image","image_url":"data:<mime>;base64,<encoded>","detail":"auto"}`
- `text.format` 复用 `ai/draft-v2.schema.json`，输出字段与文本解析一致。
- 用量响应：`usage.input_tokens`、`usage.output_tokens`、`usage.total_tokens`；
  `total_tokens` 缺失时回退为 `input + output`。

## 成本与限额

- 单张图片视觉编码最多按 **1024 个图像 token** 计；文本 token 另计。
- 复用现有图片每日配额（`ledger.ai.daily-image-user-limit` / `daily-image-global-limit`），
  不新增独立配额。
- 图片仅在请求内存中传递；不落盘、不记录 base64 或小票原文到日志/诊断记录。

## 延迟与风险

- **延迟**：视觉链路通常高于 OCR + 文本链路，受图片大小与网络影响；上线前需在真机测量 P95。
- **识别可靠性**：模糊、低光、裁切的小票可能漏识别金额/币种；看不清的字段按「无法确定」处理，
  不得补全商户、地址、时刻或人员。
- **隐私**：与现有 OCR 一致，图片不进入长期存储；直连路径同样不回传用户描述给下游。
- **回退**：视觉调用失败（网络/上游/校验）按原逻辑退配额并抛错，不会无限重试。

## 试点建议

1. 先在小范围白名单成员开启，对比视觉直连与 OCR 管道的解析成功率、字段匹配率与平均延迟。
2. 观察一个记账周期后，再决定是否扩大默认范围。
3. 若视觉链路延迟或成本不达预期，关闭开关即恢复 OCR 管道，无需改代码。

## 启用方法

配置项（环境变量或 `application-prod.yml`）：

```yaml
ledger:
  ai:
    vision-receipt-enabled: true   # 默认 false
```

对应代码：`AiProviderConfig.visionReceiptAvailable()`、
`DeepSeekDraftClient.parseReceiptImage(...)`、`AiBookkeepingService.parseImage(...)`。

## 模型升级回归

- 离线回归集：`src/test/resources/ai/regression-cases.json`（匿名合成样例，固定参考日期与时区）。
- 基线 fixture：`src/test/resources/ai/regression-baseline.json`（记录基线模型输出与 token/延迟）。
- 评估器：`com.simon.ledger.ai.evaluation.AiRegressionEvaluator`，输出成功率、字段匹配率、
  平均延迟、token 总消耗。
- 回归测试：`AiRegressionBaselineTests`。默认只回放基线 fixture，不调用付费接口；
  仅当 `AI_EVAL_REAL=1` 且 `DEEPSEEK_API_KEY` 存在时才走真实模型入口。
- 升级模型时：跑 `mvn -B -ntp test -Dtest=AiRegressionBaselineTests`；
  若接入真实模型，对比候选与基线的成功率/字段匹配率，降幅超过阈值（建议 10%）不得上线。

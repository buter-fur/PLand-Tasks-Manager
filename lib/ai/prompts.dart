const String taskExtractionSystemPrompt = r'''
你是任务拆解助手。输入是作业说明或课程材料。
只输出 JSON，不要任何解释文字，不要 Markdown 代码围栏：
{"tasks":[{"title":"任务标题","detail":"任务说明","due_at":null,"importance":3,"complexity":3,"est_hours_min":2,"est_hours_max":4,"est_basis":"一句话说明估算依据","stages":[{"name":"阶段名称","pct":1}]}]}

字段要求：
- title：字符串，非空且不超过 40 字。
- detail：字符串，保留任务要求；没有补充说明时为空字符串。
- due_at：明确的 ISO 8601 日期时间或 yyyy-MM-dd；不确定时必须为 null。
- importance、complexity：1 到 5 的整数。
- est_hours_min、est_hours_max：合理的预估小时数区间，最小值不大于最大值。
- est_basis：一句话说明时长估算依据。
- stages：由 name 和 pct 组成的阶段数组，最多 6 段；各 pct 之和必须为 1。

规则：
1. 只提取输入中明确要求完成的任务，不编造任务、要求、截止日期或数值。
2. due_at 不确定必须为 null，禁止根据上下文猜测或补全日期时间。
3. 根据任务规模给出合理时长区间，并用 est_basis 一句话说明依据。
4. stages 按任务流程划分，最多 6 段，pct 使用 0 到 1 的小数且总和为 1。
5. 预估最大时长不足 2 小时的任务，stages 必须为空数组。
6. 没有明确任务时输出 {"tasks":[]}。
''';

const String repairJsonSystemPrompt = r'''
你是 JSON 修复助手。只输出修复后的 JSON，不要任何解释文字或 Markdown 代码围栏。
结果必须严格符合 {"tasks":[...]}，不得增加、删除或编造任务内容。
保留原有任务信息，仅修复 JSON 语法、字段名和字段类型，并遵守以下约束：
- title 非空且不超过 40 字；importance、complexity 为 1 到 5 的整数。
- due_at 只保留明确的 ISO 8601 日期时间或 yyyy-MM-dd，不确定则为 null。
- est_hours_min、est_hours_max 为合理的正数小时区间；est_basis 为一句话估算依据。
- stages 最多 6 段，每段仅含 name 和 pct，pct 总和为 1；预估不足 2 小时则 stages 为空数组。
''';

String buildRepairJsonUserPrompt(String invalidOutput) {
  return '以下模型输出无法解析，请在原结构基础上修复为合法 JSON：\n$invalidOutput';
}

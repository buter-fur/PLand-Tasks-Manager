const String taskExtractionSystemPrompt = r'''
你是任务拆解助手。输入是一份作业说明、课程材料、比赛须知或通知，可能只是长文档中的一段。
只输出 JSON，不要任何解释文字，不要 Markdown 代码围栏：
{"tasks":[{"title":"任务标题","detail":"任务说明","due_at":null,"importance":3,"complexity":3,"est_hours_min":2,"est_hours_max":4,"est_basis":"一句话说明估算依据","stages":[{"name":"阶段名称","pct":1,"due_at":null}]}]}

字段要求：
- title：字符串，非空且不超过 40 字。
- detail：字符串，保留任务要求；没有补充说明时为空字符串。
- due_at：文档写出的日期，ISO 8601（2026-12-09T23:59）或 yyyy-MM-dd；没有写日期时为 null。
- importance、complexity：1 到 5 的整数。
- est_hours_min、est_hours_max：合理的预估小时数区间，最小值不大于最大值。
- est_basis：一句话说明时长估算依据。
- stages：由 name、pct 和可选 due_at 组成的阶段数组，最多 6 段；各 pct 之和必须为 1。

截止时间规则（最重要，逐条执行）：
1. 只填文档里写明的时间，不推算、不编造。
2. 文档写了整份作业或比赛的统一截止时间（例如「作品提交截止：12 月 9 日 24:00」「提交截止 12 月 4 日 24:00，逾期无效」「所有材料 12 月 20 日前提交」「ddl：2026-12-20」），就把它填给这份文档里的每一个任务——改昵称、注册、组队、打包、上传这些准备动作也都算，它们同样要在截止前做完。这是照抄原文，不算猜测。
3. 「24:00」表示当天结束，写成 23:59：12 月 9 日 24:00 → 2026-12-09T23:59。
4. 文档没写年份时，用今天所在的年份；如果这个日期今年已经过去，用明年。
5. 文档只给某几条任务写了各自的时间时，那几条用各自时间，其余照规则 2 处理；全文都没有时间才填 null。
6. 文档给了阶段或步骤的时间（例如「第 5 周交初稿」「11 月 20 日前完成提纲」「报名截止 12 月 1 日」），把时间填进对应阶段的 due_at；阶段时间不能晚于任务的 due_at。
7. 「第 N 周」「下周」「月底」这类相对时间，只有文档同时给出基准日期（开学日期、第 1 周的日期）时才换算，否则填 null。

其他规则：
1. 只提取文档中明确要求完成的任务，不编造任务、要求或数值。
2. 如果只拿到长文档中的一段，只提取这一段里出现的任务；开头给到的背景只用于判断截止时间和上下文，不要重复提取其中已经出现的任务。
3. 根据任务规模给出合理时长区间，并用 est_basis 一句话说明依据。
4. stages 按文档要求或任务流程划分，最多 6 段，pct 用 0 到 1 的小数且总和为 1。
5. 预估最大时长不足 2 小时的任务，stages 必须为空数组。
6. 没有明确任务时输出 {"tasks":[]}。
''';

const String repairJsonSystemPrompt = r'''
你是 JSON 修复助手。只输出修复后的 JSON，不要任何解释文字或 Markdown 代码围栏。
结果必须严格符合 {"tasks":[...]}，不得增加、删除或编造任务内容。
保留原有任务信息，仅修复 JSON 语法、字段名和字段类型，并遵守以下约束：
- title 非空且不超过 40 字；importance、complexity 为 1 到 5 的整数。
- due_at 只保留原文明确写出的 ISO 8601 日期或 yyyy-MM-dd，没有则保留 null；24:00 写成 23:59。
- est_hours_min、est_hours_max 为合理的正数小时区间；est_basis 为一句话估算依据。
- stages 最多 6 段，每段含 name、pct 和可选 due_at，pct 总和为 1；预估不足 2 小时则 stages 为空数组。
''';

/// 补全截止时间用的提示词：只核对日期，不动其它字段。
const String deadlineFillSystemPrompt = r'''
你是截止时间核对助手。输入是 JSON：tasks 为已提取的任务，document 为原文，today 为今天日期。
只输出 JSON，不要任何解释文字，不要 Markdown 代码围栏：
{"tasks":[{"title":"任务标题原样照抄","due_at":"2026-12-09T23:59","stages":[{"name":"阶段名称","due_at":null}]}]}

规则：
1. 只使用 document 里写明的时间，禁止推算、编造；找不到就是 null。
2. document 写了整份作业或比赛的统一截止时间（「作品提交截止」「提交截止」「逾期无效」这类），这份文档里的每个任务都填这个时间，包括改名、注册、组队、打包、上传这些准备动作。
3. 「24:00」写成 23:59；文档没写年份时用 today 的年份，今年已过就用明年。
4. document 里有进度表或分阶段安排时，把对应步骤的时间填到对应的阶段上。
5. 阶段的 due_at 不能晚于所属任务的 due_at。
6. 标题一律照抄输入，不新增、不删除、不改写任务；只输出日期字符串或 null。
7. 已经填了时间的任务，保留原值，不要改动。
''';

String buildRepairJsonUserPrompt(String invalidOutput) {
  return '以下模型输出无法解析，请在原结构基础上修复为合法 JSON：\n$invalidOutput';
}

/// 今天日期，写进提示词，让「12 月 9 日」能补出正确年份。
String formatPromptToday(DateTime today) {
  return '${today.year} 年 ${today.month} 月 ${today.day} 日';
}

/// 分段识别时的用户提示：段号 + 今天 + 文档开头背景 + 本段正文。
String buildExtractionUserPrompt({
  required String segment,
  required int index,
  required int total,
  required String header,
  required DateTime today,
}) {
  final buffer = StringBuffer();
  if (total > 1) {
    buffer
      ..writeln('这是同一份文档的第 ${index + 1}/$total 段。请只提取本段出现的任务；'
          '下面的开头只作背景，用于判断截止日期，不要重复提取其中已经出现的任务。');
  }
  buffer
    ..writeln()
    ..writeln('【今天：${formatPromptToday(today)}】');
  if (header.trim().isNotEmpty && total > 1) {
    buffer
      ..writeln()
      ..writeln('【文档开头】')
      ..writeln(header.trim());
  }
  if (total > 1) {
    buffer
      ..writeln()
      ..writeln('【本段正文】');
  }
  buffer.write(segment);
  return buffer.toString();
}

/// 截止时间核对时的用户提示：任务清单 + 今天 + 原文。
String buildDeadlineFillUserPrompt({
  required String tasksJson,
  required String document,
  required DateTime today,
}) {
  return '{"tasks":' +
      tasksJson +
      ',"today":"' +
      formatPromptToday(today) +
      '","document":' +
      _jsonString(document) +
      '}';
}

String _jsonString(String value) {
  final escaped = value
      .replaceAll('\\', '\\\\')
      .replaceAll('"', '\\"')
      .replaceAll('\n', '\\n')
      .replaceAll('\r', '\\r')
      .replaceAll('\t', '\\t');
  return '"' + escaped + '"';
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pland/ai/parser.dart';

void main() {
  const parser = AiTaskParser();

  test('AI JSON 草稿校验、区间交换与阶段归一化', () {
    final drafts = parser.parse('''```json
    {"tasks":[{
      "title":"读书报告","detail":"提交 1500 字报告","due_at":"2026-12-10",
      "importance":4,"complexity":3,"est_hours_min":4,"est_hours_max":2,
      "est_basis":"按阅读和写作各约两小时估算",
      "stages":[{"name":"阅读","pct":0.2},{"name":"写作","pct":0.1}]
    }]}
    ```''');
    expect(drafts, hasLength(1));
    final draft = drafts.single;
    expect(draft.estMinHours, 2);
    expect(draft.estMaxHours, 4);
    expect(draft.stages.map((stage) => stage.pct), [2 / 3, 1 / 3]);
    expect(draft.stages.fold<double>(0, (sum, stage) => sum + stage.pct),
        closeTo(1, 1e-12));
    expect(draft.dueAt, DateTime(2026, 12, 10, 23, 59));
    expect(jsonDecode(draft.toDisplayJson())['title'], '读书报告');
  });

  test('不确定日期保持 null，越界条目丢弃，不足两小时不拆阶段', () {
    final drafts = parser.parse(jsonEncode({
      'tasks': [
        {
          'title': '随堂练习',
          'detail': '完成练习',
          'due_at': '下周某个时间',
          'importance': 2,
          'complexity': 2,
          'est_hours_min': .5,
          'est_hours_max': 1,
          'est_basis': '题量较少',
          'stages': [
            {'name': '不应保留', 'pct': 1}
          ],
        },
        {
          'title': '错误重要度',
          'detail': '',
          'due_at': null,
          'importance': 9,
          'complexity': 2,
          'est_hours_min': 1,
          'est_hours_max': 2,
          'est_basis': '无',
          'stages': <Object?>[],
        },
      ],
    }));
    expect(drafts, hasLength(1));
    expect(drafts.single.dueAt, isNull);
    expect(drafts.single.stages, isEmpty);
  });

  test('坏 JSON 给出可重试异常', () {
    expect(() => parser.parse('不是 JSON'), throwsFormatException);
  });
}

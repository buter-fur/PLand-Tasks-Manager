import 'package:flutter_test/flutter_test.dart';
import 'package:pland/ai/client.dart';
import 'package:pland/data/db.dart';
import 'package:pland/state/app_state.dart';
import 'package:pland/ai/merge.dart';
import 'package:pland/ai/parser.dart';
import 'package:pland/ai/segmenter.dart';

class _FakeClient extends AiClient {
  final List<String> outputs;
  final List<String> prompts = <String>[];
  int calls = 0;

  _FakeClient(this.outputs);

  @override
  Future<String> complete({
    required String apiBase,
    required String model,
    required String systemPrompt,
    required String userPrompt,
    dynamic imageBytes,
    String? imageMimeType,
  }) async {
    prompts.add(userPrompt);
    final output = outputs[calls < outputs.length ? calls : outputs.length - 1];
    calls++;
    return output;
  }
}

String _taskJson({
  required String title,
  String detail = '',
  String? due,
  String stages = '[]',
}) {
  return '{"tasks":[{"title":"' +
      title +
      '","detail":"' +
      detail +
      '","due_at":' +
      (due == null ? 'null' : '"' + due + '"') +
      ',"importance":3,"complexity":3,"est_hours_min":3,"est_hours_max":5,' +
      '"est_basis":"按同类作业估算","stages":' +
      stages +
      '}]}';
}

void main() {
  group('分段', () {
    test('短文本不切段，长文本分段且不丢内容', () {
      expect(splitForExtraction('只有一段作业要求'), ['只有一段作业要求']);

      final paragraph = '第四章要求：整理田野笔记并写出一份 3000 字的分析报告。' * 8;
      final document = List<String>.filled(6, paragraph).join('\n\n');
      final segments = splitForExtraction(document, maxChars: 1200);
      expect(segments.length, greaterThan(1));
      for (final segment in segments) {
        expect(segment.length, lessThanOrEqualTo(1200));
      }
      final joined = segments.join().replaceAll(RegExp(r'\s'), '');
      final original = document.replaceAll(RegExp(r'\s'), '');
      expect(joined, original);
    });

    test('文档开头作为背景带出，且不切断汉字', () {
      final document = List<String>.filled(4, '第五章：提交实验报告，含数据表。').join('\n\n');
      final header = documentHeader(document, maxChars: 20);
      expect(header.endsWith('…'), isTrue);
      expect(header.length, lessThanOrEqualTo(21));
    });
  });

  group('合并', () {
    const parser = AiTaskParser();

    test('同一任务被两段各识别一次时合并为一条，并补上缺的截止时间', () {
      final first = parser.parse(_taskJson(title: '读书报告'));
      final second = parser.parse(_taskJson(
        title: '读书报告 ',
        detail: '不少于 1500 字',
        due: '2026-12-20',
        stages: '[{"name":"阅读","pct":0.5,"due_at":"2026-12-10"},'
            '{"name":"写作","pct":0.5}]',
      ));
      final merged = mergeTaskDrafts([...first, ...second]);
      expect(merged, hasLength(1));
      expect(merged.single.detail, '不少于 1500 字');
      expect(merged.single.dueAt, DateTime(2026, 12, 20, 23, 59));
      expect(merged.single.stages, hasLength(2));
      expect(merged.single.stages.first.dueAt, DateTime(2026, 12, 10, 23, 59));
    });
  });

  group('截止时间补齐', () {
    const parser = AiTaskParser();

    test('核对结果只填空缺，不覆盖已有日期，阶段时间不晚于任务', () {
      final drafts = parser.parse('{"tasks":[' +
          '{"title":"开题报告","detail":"","due_at":null,"importance":3,' +
          '"complexity":3,"est_hours_min":2,"est_hours_max":4,"est_basis":"查阅文献",' +
          '"stages":[{"name":"选题","pct":0.5},{"name":"写提纲","pct":0.5}]},' +
          '{"title":"期末展示","detail":"","due_at":"2026-12-01","importance":3,' +
          '"complexity":3,"est_hours_min":2,"est_hours_max":4,"est_basis":"做幻灯片",' +
          '"stages":[]}' +
          ']}');
      final patches = const AiDeadlineParser().parse('''\x60\x60\x60json
      {"tasks":[
        {"title":"开题报告","due_at":"2026-11-30",
         "stages":[{"name":"选题","due_at":"2026-11-10"},
                   {"name":"写提纲","due_at":"2026-12-15"}]},
        {"title":"期末展示","due_at":"2026-12-25"}
      ]}
      \x60\x60\x60''');
      final updated = applyDeadlinePatches(drafts, patches);
      expect(updated.first.dueAt, DateTime(2026, 11, 30, 23, 59));
      expect(updated.first.stages.first.dueAt, DateTime(2026, 11, 10, 23, 59));
      // 晚于任务截止时间的阶段时间被丢掉
      expect(updated.first.stages.last.dueAt, isNull);
      // 已有日期不被覆盖
      expect(updated.last.dueAt, DateTime(2026, 12, 1, 23, 59));
    });

    test('标题被改写时用包含关系兜底匹配', () {
      final drafts = parser.parse(_taskJson(title: '第三章 市场调研'));
      final patches = const AiDeadlineParser().parse(
        '{"tasks":[{"title":"市场调研","due_at":"2026-12-08"}]}',
      );
      final updated = applyDeadlinePatches(drafts, patches);
      expect(updated.single.dueAt, DateTime(2026, 12, 8, 23, 59));
    });

    test('阶段时间晚于任务截止时间时解析阶段直接丢弃', () {
      final drafts = parser.parse(_taskJson(
        title: '课程论文',
        due: '2026-12-01',
        stages: '[{"name":"初稿","pct":1,"due_at":"2026-12-10"}]',
      ));
      expect(drafts.single.stages.single.dueAt, isNull);
    });
  });

  group('24:00 与年份', () {
    test('「12 月 9 日 24:00」按当天 23:59 解析', () {
      expect(
        AiTaskParser.parseDate('2026-12-09T24:00:00'),
        DateTime(2026, 12, 9, 23, 59),
      );
      expect(
        AiTaskParser.parseDate('2026-12-09 24:00'),
        DateTime(2026, 12, 9, 23, 59),
      );
      expect(AiTaskParser.parseDate('2026-12-09T24:30:00'), isNull);
    });

    test('模型把年份写成过去时，顺延到下一次同月日', () {
      final drafts = const AiTaskParser().parse(_taskJson(
        title: '交作品',
        due: '2025-12-09T23:59',
      ));
      final rolled = rollPastDeadlinesForward(drafts, DateTime(2026, 12, 9));
      expect(rolled.single.dueAt, DateTime(2026, 12, 9, 23, 59));
    });

    test('只有两三天的过期时间不动', () {
      final drafts = const AiTaskParser().parse(_taskJson(
        title: '交作业',
        due: '2026-12-06T23:59',
      ));
      final rolled = rollPastDeadlinesForward(drafts, DateTime(2026, 12, 9));
      expect(rolled.single.dueAt, DateTime(2026, 12, 6, 23, 59));
    });
  });

  group('落库', () {
    test('导入时把阶段时间写进阶段表', () {
      final state = AppState(AppDatabase.inMemory())..initialize();
      final drafts = const AiTaskParser().parse(_taskJson(
        title: '课程论文',
        due: '2026-12-20',
        stages: '[{"name":"提纲","pct":0.5,"due_at":"2026-11-15"},'
            '{"name":"正文","pct":0.5}]',
      ));
      final task = state.importAiDraft(
        drafts.single,
        dueAt: DateTime(2026, 12, 20, 23, 59),
      );
      final stages = state.taskRepo.stages(task.id);
      expect(stages, hasLength(2));
      expect(
        stages.first.dueAt,
        DateTime(2026, 11, 15, 23, 59).millisecondsSinceEpoch,
      );
      expect(stages.last.dueAt, isNull);
      state.dispose();
    });
  });

  group('连续识别', () {
    test('长文档逐段调用模型，合并后补全截止时间', () async {
      final paragraph = '本周作业：整理第四章笔记并写出一页摘要。' * 120;
      final document =
          List<String>.filled(6, paragraph).join('\n\n') + '\n\n截止时间：2026-12-20。';
      final segments = splitForExtraction(document);
      expect(segments.length, greaterThan(1));

      final client = _FakeClient(<String>[
        for (var i = 0; i < segments.length; i++) _taskJson(title: '整理笔记'),
        '{"tasks":[{"title":"整理笔记","due_at":"2026-12-20"}]}',
      ]);
      final service = AiImportService(client: client);
      final result = await service.importDrafts(
        apiBase: 'https://api.example.com',
        model: 'demo',
        text: document,
        now: DateTime(2026, 12, 9),
      );
      expect(client.calls, segments.length + 1);
      expect(result.drafts, hasLength(1));
      expect(result.drafts.single.dueAt, DateTime(2026, 12, 20, 23, 59));
      expect(result.segments, segments.length);
      expect(result.failedSegments, 0);
    });

    test('第一段就失败时直接报错，不返回半截结果', () async {
      final client = _FailingClient();
      final service = AiImportService(client: client);
      await expectLater(
        service.importDrafts(
          apiBase: 'https://api.example.com',
          model: 'demo',
          text: '整理第三章笔记并提交。',
          now: DateTime(2026, 12, 9),
        ),
        throwsA(isA<AiClientException>()),
      );
    });
  });
}

class _FailingClient extends AiClient {
  @override
  Future<String> complete({
    required String apiBase,
    required String model,
    required String systemPrompt,
    required String userPrompt,
    dynamic imageBytes,
    String? imageMimeType,
  }) async {
    throw const AiClientException('网络连接失败，请检查网络或接口地址。');
  }
}

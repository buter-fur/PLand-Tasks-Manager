import 'dart:convert';

import '../data/models/profile.dart';
import '../data/models/question.dart';
import '../data/models/task.dart';
import 'client.dart';

/// 按用户过往任务，重新生成 7 道节奏问卷的文案。
/// 只换措辞，不换结构：每个槽位的选项数量固定，答案到参数的映射保持不变。
class PcQuestionPersonalizer {
  PcQuestionPersonalizer(this.client);

  final AiClient client;

  static const List<int> _slots = kPcSlotOptionCounts;

  bool ready(Profile profile) {
    final String? base = profile.apiBase;
    final String? model = profile.apiModel;
    return profile.modelConsent &&
        base != null &&
        base.trim().isNotEmpty &&
        model != null &&
        model.trim().isNotEmpty;
  }

  Future<List<PcQuestion>?> generate({
    required Profile profile,
    required List<Task> tasks,
  }) async {
    if (!ready(profile)) return null;
    final String context = _contextOf(tasks);
    try {
      final String raw = await client.complete(
        apiBase: profile.apiBase!,
        model: profile.apiModel!,
        systemPrompt: _systemPrompt,
        userPrompt: context,
      );
      return _parse(raw);
    } on AiClientException {
      return null;
    }
  }

  String _contextOf(List<Task> tasks) {
    if (tasks.isEmpty) return '用户还没有历史任务。';
    final List<String> titles = <String>[];
    for (final Task task in tasks.take(12)) {
      if (task.title.trim().isEmpty) continue;
      titles.add(task.title.trim());
    }
    if (titles.isEmpty) return '用户还没有历史任务。';
    return '用户最近的任务名称：' + titles.join('、') + '。';
  }

  static const String _systemPrompt =
      '你在为一款大学生任务规划工具写问卷文案。'
      '请重写 7 道题，让题目贴合给出的用户任务，读起来像同学在问同学，不要用专业术语，也不要出现「赋能」「闭环」这类词。'
      '结构必须严格保持：7 道题，每题选项数量分别为 3、4、4、3、5、3、3。'
      '7 道题依次问：开始时机、一次能坐多久、没完成时怎么处理、考试复习时机、每天能投入多久、先做紧急还是重要、计划乱了希望软件介入多深。'
      '只输出 JSON 数组，不要解释。格式：'
      '[{"title":"题干","subtitle":"一句说明为什么问这个","options":[{"title":"选项","detail":"一句补充"}]}]';

  static List<PcQuestion>? _parse(String raw) {
    String text = raw.trim();
    final int start = text.indexOf('[');
    final int end = text.lastIndexOf(']');
    if (start == -1 || end == -1 || end <= start) return null;
    text = text.substring(start, end + 1);
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (decoded is! List || decoded.length != _slots.length) return null;

    final List<PcQuestion> result = <PcQuestion>[];
    for (int i = 0; i < _slots.length; i++) {
      final Object? item = decoded[i];
      if (item is! Map) return null;
      final Object? title = item['title'];
      final Object? subtitle = item['subtitle'];
      final Object? options = item['options'];
      if (title is! String || title.trim().isEmpty) return null;
      if (options is! List || options.length != _slots[i]) return null;
      final List<PcOption> parsedOptions = <PcOption>[];
      for (final Object? option in options) {
        if (option is! Map) return null;
        final Object? optionTitle = option['title'];
        if (optionTitle is! String || optionTitle.trim().isEmpty) return null;
        final Object? detail = option['detail'];
        parsedOptions.add(PcOption(
          optionTitle.trim(),
          detail is String && detail.trim().isNotEmpty ? detail.trim() : null,
        ));
      }
      result.add(PcQuestion(
        title.trim(),
        subtitle is String && subtitle.trim().isNotEmpty ? subtitle.trim() : '这决定你每天的计划怎么排。',
        parsedOptions,
      ));
    }
    return result;
  }
}

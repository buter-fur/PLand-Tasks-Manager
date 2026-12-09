import 'dart:convert';

import 'parser.dart';

/// 标题比对用的键：只留下汉字、字母和数字。
/// 「第 2 章 读书报告」和「第2章读书报告」会被当成同一条。
String draftTitleKey(String title) {
  return title
      .toLowerCase()
      .replaceAll(RegExp(r'[^\u4e00-\u9fa5a-z0-9]'), '');
}

/// 分段识别会产生重复任务，合并时保留信息更全的一条，并把缺的补上。
List<AiTaskDraft> mergeTaskDrafts(List<AiTaskDraft> drafts) {
  final order = <String>[];
  final byKey = <String, AiTaskDraft>{};
  for (final draft in drafts) {
    final key = draftTitleKey(draft.title);
    if (key.isEmpty) {
      continue;
    }
    final existing = byKey[key];
    if (existing == null) {
      order.add(key);
      byKey[key] = draft;
      continue;
    }
    byKey[key] = _mergePair(existing, draft);
  }
  return List<AiTaskDraft>.unmodifiable(
    order.map((key) => byKey[key]!),
  );
}

AiTaskDraft _mergePair(AiTaskDraft a, AiTaskDraft b) {
  final primary = _richness(b) > _richness(a) ? b : a;
  final secondary = identical(primary, a) ? b : a;
  var merged = primary;
  if (merged.dueAt == null && secondary.dueAt != null) {
    merged = merged.copyWith(dueAt: secondary.dueAt);
  }
  if (merged.stages.isEmpty && secondary.stages.isNotEmpty) {
    merged = merged.copyWith(stages: secondary.stages);
  } else if (merged.stages.isNotEmpty && secondary.stages.isNotEmpty) {
    merged = merged.copyWith(
      stages: _mergeStages(merged.stages, secondary.stages),
    );
  }
  if (merged.detail.length < secondary.detail.length) {
    merged = merged.copyWith(detail: secondary.detail);
  }
  return merged;
}

int _richness(AiTaskDraft draft) {
  return draft.stages.length * 1000 +
      (draft.dueAt != null ? 500 : 0) +
      (draft.detail.length > 200 ? 200 : draft.detail.length);
}

List<AiStageDraft> _mergeStages(
  List<AiStageDraft> primary,
  List<AiStageDraft> secondary,
) {
  final byName = <String, AiStageDraft>{
    for (final stage in secondary) draftTitleKey(stage.name): stage,
  };
  return <AiStageDraft>[
    for (final stage in primary)
      stage.dueAt == null && byName[draftTitleKey(stage.name)]?.dueAt != null
          ? stage.copyWith(dueAt: byName[draftTitleKey(stage.name)]!.dueAt)
          : stage,
  ];
}

/// 模型核对截止时间后返回的一条结果。
class AiDeadlinePatch {
  final String title;
  final DateTime? dueAt;
  final Map<String, DateTime> stageDue;

  const AiDeadlinePatch({
    required this.title,
    this.dueAt,
    this.stageDue = const <String, DateTime>{},
  });
}

/// 解析「只补截止时间」的模型输出。
class AiDeadlineParser {
  const AiDeadlineParser();

  List<AiDeadlinePatch> parse(String source) {
    final text = _stripFence(source.trim());
    final dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const FormatException('截止时间结果不是合法 JSON。');
    }
    final List<dynamic> rawTasks;
    if (decoded is Map<String, dynamic>) {
      final tasks = decoded['tasks'];
      if (tasks is! List) {
        throw const FormatException('截止时间结果缺少 tasks 数组。');
      }
      rawTasks = tasks;
    } else if (decoded is List) {
      rawTasks = decoded;
    } else {
      throw const FormatException('截止时间结果格式不对。');
    }

    final patches = <AiDeadlinePatch>[];
    for (final raw in rawTasks) {
      if (raw is! Map<String, dynamic>) {
        continue;
      }
      final rawTitle = raw['title'];
      if (rawTitle is! String || rawTitle.trim().isEmpty) {
        continue;
      }
      final stages = <String, DateTime>{};
      final rawStages = raw['stages'];
      if (rawStages is List) {
        for (final rawStage in rawStages) {
          if (rawStage is! Map<String, dynamic>) {
            continue;
          }
          final name = rawStage['name'];
          final due = AiTaskParser.parseDate(rawStage['due_at']);
          if (name is String && name.trim().isNotEmpty && due != null) {
            stages[draftTitleKey(name)] = due;
          }
        }
      }
      final dueAt = AiTaskParser.parseDate(raw['due_at']);
      if (dueAt == null && stages.isEmpty) {
        continue;
      }
      patches.add(AiDeadlinePatch(
        title: rawTitle.trim(),
        dueAt: dueAt,
        stageDue: stages,
      ));
    }
    return List<AiDeadlinePatch>.unmodifiable(patches);
  }

  static String _stripFence(String text) {
    final match = RegExp(
      r'^\x60\x60\x60(?:json)?[ \t]*\r?\n([\s\S]*?)\r?\n[ \t]*\x60\x60\x60[ \t]*$',
      caseSensitive: false,
    ).firstMatch(text);
    return match?.group(1)?.trim() ?? text;
  }
}

/// 把核对结果补进草稿：只填空缺，不覆盖已经识别出来的日期。
List<AiTaskDraft> applyDeadlinePatches(
  List<AiTaskDraft> drafts,
  List<AiDeadlinePatch> patches,
) {
  if (patches.isEmpty) {
    return List<AiTaskDraft>.unmodifiable(drafts);
  }
  final byKey = <String, AiDeadlinePatch>{
    for (final patch in patches) draftTitleKey(patch.title): patch,
  };
  final result = <AiTaskDraft>[];
  for (final draft in drafts) {
    final patch = byKey[draftTitleKey(draft.title)] ??
        _fuzzy(patches: patches, draft: draft);
    if (patch == null) {
      result.add(draft);
      continue;
    }
    var updated = draft;
    if (updated.dueAt == null && patch.dueAt != null) {
      updated = updated.copyWith(dueAt: patch.dueAt);
    }
    if (updated.stages.isNotEmpty && patch.stageDue.isNotEmpty) {
      final dueLimit = updated.dueAt;
      updated = updated.copyWith(
        stages: <AiStageDraft>[
          for (final stage in updated.stages)
            _stageWithPatch(stage, patch, dueLimit),
        ],
      );
    }
    result.add(updated);
  }
  return List<AiTaskDraft>.unmodifiable(result);
}

AiStageDraft _stageWithPatch(
  AiStageDraft stage,
  AiDeadlinePatch patch,
  DateTime? dueLimit,
) {
  if (stage.dueAt != null) {
    return stage;
  }
  final due = patch.stageDue[draftTitleKey(stage.name)];
  if (due == null) {
    return stage;
  }
  if (dueLimit != null && due.isAfter(dueLimit)) {
    return stage;
  }
  return stage.copyWith(dueAt: due);
}

/// 标题被模型改写时，用包含关系兜底匹配，但只在唯一命中时采用。
AiDeadlinePatch? _fuzzy({
  required List<AiDeadlinePatch> patches,
  required AiTaskDraft draft,
}) {
  final key = draftTitleKey(draft.title);
  if (key.isEmpty) {
    return null;
  }
  AiDeadlinePatch? hit;
  for (final patch in patches) {
    final patchKey = draftTitleKey(patch.title);
    if (patchKey.isEmpty) {
      continue;
    }
    if (patchKey.contains(key) || key.contains(patchKey)) {
      if (hit != null) {
        return null;
      }
      hit = patch;
    }
  }
  return hit;
}

/// 模型把年份写错成很早以前的日期时（文档只写「12 月 9 日」这种情况），
/// 把时间顺延到下一次出现的同月日。只处理明显跨年的错误，不动正常的过期时间。
List<AiTaskDraft> rollPastDeadlinesForward(
  List<AiTaskDraft> drafts,
  DateTime now,
) {
  return List<AiTaskDraft>.unmodifiable(drafts.map((draft) {
    final due = _roll(draft.dueAt, now);
    final stages = <AiStageDraft>[
      for (final stage in draft.stages) stage.copyWith(dueAt: _roll(stage.dueAt, now)),
    ];
    return draft.copyWith(dueAt: due, stages: stages);
  }));
}

DateTime? _roll(DateTime? value, DateTime now) {
  if (value == null) return null;
  if (now.difference(value).inDays <= 300) {
    return value;
  }
  var candidate = value;
  var guard = 0;
  while (candidate.isBefore(now.subtract(const Duration(days: 1))) &&
      guard < 8) {
    candidate = DateTime(
      candidate.year + 1,
      candidate.month,
      candidate.day,
      candidate.hour,
      candidate.minute,
    );
    guard++;
  }
  return candidate;
}

/// 文档里完全没有日期样式的内容时，就不必再花一次调用去核对。
bool mayContainDates(String text) {
  final pattern = RegExp(
    r'\d{1,2}\s*月\s*\d{1,2}\s*[日号]'
    r'|\d{4}\s*[-/.年]\s*\d{1,2}\s*[-/.月]\s*\d{1,2}'
    r'|\d{1,2}\s*[/.]\s*\d{1,2}'
    r'|第\s*[一二三四五六七八九十\d]+\s*周'
    r'|\d{1,2}\s*[:：]\s*\d{2}'
    r'|[dD][dD][lL]',
  );
  return pattern.hasMatch(text);
}

/// 送给「核对截止时间」这一步的任务清单。
String buildDeadlineTasksJson(List<AiTaskDraft> drafts) {
  return jsonEncode(<Map<String, Object?>>[
    for (final draft in drafts)
      <String, Object?>{
        'title': draft.title,
        'detail': draft.detail.length > 120
            ? draft.detail.substring(0, 120)
            : draft.detail,
        'due_at': draft.dueAt?.toIso8601String(),
        'stages': <Map<String, Object?>>[
          for (final stage in draft.stages)
            <String, Object?>{'name': stage.name},
        ],
      },
  ]);
}

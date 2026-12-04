import 'dart:convert';

class AiStageDraft {
  final String name;
  final double pct;

  const AiStageDraft({
    required this.name,
    required this.pct,
  });

  Map<String, Object?> toJson() => <String, Object?>{
        'name': name,
        'pct': pct,
      };
}

class AiTaskDraft {
  final String title;
  final String detail;

  /// ISO date-times retain their parsed zone semantics; date-only values are
  /// represented as 23:59 in the device's local time zone.
  final DateTime? dueAt;
  final int importance;
  final int complexity;
  final double estMinHours;
  final double estMaxHours;
  final String estBasis;
  final List<AiStageDraft> stages;

  AiTaskDraft({
    required this.title,
    required this.detail,
    required this.dueAt,
    required this.importance,
    required this.complexity,
    required this.estMinHours,
    required this.estMaxHours,
    required this.estBasis,
    List<AiStageDraft> stages = const <AiStageDraft>[],
  }) : stages = List<AiStageDraft>.unmodifiable(stages);

  Map<String, Object?> toJson() => <String, Object?>{
        'title': title,
        'detail': detail,
        'due_at': dueAt?.toIso8601String(),
        'importance': importance,
        'complexity': complexity,
        'est_hours_min': estMinHours,
        'est_hours_max': estMaxHours,
        'est_basis': estBasis,
        'stages': stages.map((stage) => stage.toJson()).toList(growable: false),
      };

  String toDisplayJson() =>
      const JsonEncoder.withIndent('  ').convert(toJson());
}

class AiTaskParser {
  static const double maxEstHours = 1000;

  static final RegExp _dateOnlyPattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})$',
  );
  static final RegExp _isoDateTimePattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})[Tt](\d{2}):(\d{2})'
    r'(?::(\d{2})(?:\.\d{1,6})?)?'
    r'(?:[Zz]|([+-])(\d{2}):?(\d{2}))?$',
  );

  const AiTaskParser();

  List<AiTaskDraft> parse(String source) {
    final text = _stripJsonFence(source.trim());
    final dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const FormatException('AI 输出不是合法 JSON。');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('AI 输出必须是 JSON 对象。');
    }
    final rawTasks = decoded['tasks'];
    if (rawTasks is! List) {
      throw const FormatException('AI 输出缺少 tasks 数组。');
    }

    final drafts = <AiTaskDraft>[];
    for (final rawTask in rawTasks) {
      if (rawTask is! Map<String, dynamic>) {
        continue;
      }
      final draft = _parseTask(rawTask);
      if (draft != null) {
        drafts.add(draft);
      }
    }
    return List<AiTaskDraft>.unmodifiable(drafts);
  }

  AiTaskDraft? _parseTask(Map<String, dynamic> json) {
    final rawTitle = json['title'];
    final rawDetail = json['detail'];
    final rawBasis = json['est_basis'];
    if (rawTitle is! String || rawDetail is! String || rawBasis is! String) {
      return null;
    }
    final title = rawTitle.trim();
    final estBasis = rawBasis.trim();
    if (title.isEmpty || title.runes.length > 40 || estBasis.isEmpty) {
      return null;
    }

    final importance = _integerInRange(json['importance']);
    final complexity = _integerInRange(json['complexity']);
    var minHours = _validHours(json['est_hours_min']);
    var maxHours = _validHours(json['est_hours_max']);
    if (importance == null ||
        complexity == null ||
        minHours == null ||
        maxHours == null) {
      return null;
    }
    if (maxHours < minHours) {
      final temporary = maxHours;
      maxHours = minHours;
      minHours = temporary;
    }

    final rawStages = json['stages'];
    if (rawStages != null && rawStages is! List) {
      return null;
    }
    final stageList = rawStages as List? ?? const <Object?>[];
    if (stageList.length > 6) {
      return null;
    }
    final stages =
        maxHours < 2 ? const <AiStageDraft>[] : _parseStages(stageList);

    return AiTaskDraft(
      title: title,
      detail: rawDetail.trim(),
      dueAt: _parseDueAt(json['due_at']),
      importance: importance,
      complexity: complexity,
      estMinHours: minHours,
      estMaxHours: maxHours,
      estBasis: estBasis,
      stages: stages,
    );
  }

  List<AiStageDraft> _parseStages(List<dynamic> rawStages) {
    final validStages = <AiStageDraft>[];
    var total = 0.0;
    for (final rawStage in rawStages) {
      if (rawStage is! Map<String, dynamic>) {
        continue;
      }
      final rawName = rawStage['name'];
      final rawPct = rawStage['pct'];
      if (rawName is! String || rawPct is! num) {
        continue;
      }
      final name = rawName.trim();
      final pct = rawPct.toDouble();
      if (name.isEmpty || !pct.isFinite || pct <= 0 || pct > 1) {
        continue;
      }
      validStages.add(AiStageDraft(name: name, pct: pct));
      total += pct;
    }
    if (validStages.isEmpty || total <= 0) {
      return const <AiStageDraft>[];
    }

    final normalized = <AiStageDraft>[
      for (final stage in validStages)
        AiStageDraft(name: stage.name, pct: stage.pct / total),
    ];
    final sum = normalized.fold<double>(
      0,
      (current, stage) => current + stage.pct,
    );
    final last = normalized.last;
    normalized[normalized.length - 1] = AiStageDraft(
      name: last.name,
      pct: last.pct + (1 - sum),
    );
    return List<AiStageDraft>.unmodifiable(normalized);
  }

  static int? _integerInRange(Object? value) {
    if (value is! num) {
      return null;
    }
    final number = value.toDouble();
    if (!number.isFinite || number != number.roundToDouble()) {
      return null;
    }
    final result = number.toInt();
    return result >= 1 && result <= 5 ? result : null;
  }

  static double? _validHours(Object? value) {
    if (value is! num) {
      return null;
    }
    final hours = value.toDouble();
    if (!hours.isFinite || hours <= 0 || hours > maxEstHours) {
      return null;
    }
    return hours;
  }

  static DateTime? _parseDueAt(Object? value) {
    if (value == null) {
      return null;
    }
    if (value is! String) {
      return null;
    }
    final text = value.trim();
    final dateOnly = _dateOnlyPattern.firstMatch(text);
    if (dateOnly != null) {
      final year = int.parse(dateOnly.group(1)!);
      final month = int.parse(dateOnly.group(2)!);
      final day = int.parse(dateOnly.group(3)!);
      if (!_isValidDate(year, month, day)) {
        return null;
      }
      return DateTime(year, month, day, 23, 59);
    }

    final dateTime = _isoDateTimePattern.firstMatch(text);
    if (dateTime == null || !_hasValidDateTimeComponents(dateTime)) {
      return null;
    }
    return DateTime.tryParse(text);
  }

  static bool _hasValidDateTimeComponents(RegExpMatch match) {
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (!_isValidDate(year, month, day)) {
      return false;
    }
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    final second = int.tryParse(match.group(6) ?? '0') ?? -1;
    if (hour > 23 || minute > 59 || second > 59) {
      return false;
    }
    final offsetHour = int.tryParse(match.group(8) ?? '0') ?? -1;
    final offsetMinute = int.tryParse(match.group(9) ?? '0') ?? -1;
    return offsetHour <= 23 && offsetMinute <= 59;
  }

  static bool _isValidDate(int year, int month, int day) {
    final value = DateTime.utc(year, month, day);
    return value.year == year && value.month == month && value.day == day;
  }

  static String _stripJsonFence(String text) {
    final match = RegExp(
      r'^```(?:json)?[ \t]*\r?\n([\s\S]*?)\r?\n[ \t]*```[ \t]*$',
      caseSensitive: false,
    ).firstMatch(text);
    return match?.group(1)?.trim() ?? text;
  }
}

List<AiTaskDraft> parseAiTaskDrafts(String source) =>
    const AiTaskParser().parse(source);

String aiTaskDraftsToDisplayJson(List<AiTaskDraft> drafts) {
  return const JsonEncoder.withIndent('  ').convert(<String, Object?>{
    'tasks': drafts.map((draft) => draft.toJson()).toList(growable: false),
  });
}

import '../core/clock.dart';
import 'scorer.dart';

enum PlanMode { ddl, balanced, sprint, fragment, frontload }

class ModePolicy {
  final PlanMode mode;
  final int batchCapMin;
  final int dailyBatchLimit;
  final double leadWindowRatio;
  final double bufferRatio;
  final ScoreWeights weights;
  final bool reorderMiddle;

  const ModePolicy({
    required this.mode,
    required this.batchCapMin,
    required this.dailyBatchLimit,
    required this.leadWindowRatio,
    required this.bufferRatio,
    required this.weights,
    this.reorderMiddle = false,
  });

  static const ddl = ModePolicy(
    mode: PlanMode.ddl,
    batchCapMin: 90,
    dailyBatchLimit: 2,
    leadWindowRatio: .35,
    bufferRatio: .15,
    weights: ScoreWeights.ddl,
  );
  static const balanced = ModePolicy(
    mode: PlanMode.balanced,
    batchCapMin: 45,
    dailyBatchLimit: 3,
    leadWindowRatio: 1,
    bufferRatio: .25,
    weights: ScoreWeights.balanced,
  );
  static const sprint = ModePolicy(
    mode: PlanMode.sprint,
    batchCapMin: 120,
    dailyBatchLimit: 1,
    leadWindowRatio: .60,
    bufferRatio: .20,
    weights: ScoreWeights.sprint,
  );
  static const fragment = ModePolicy(
    mode: PlanMode.fragment,
    batchCapMin: 25,
    dailyBatchLimit: 5,
    leadWindowRatio: .70,
    bufferRatio: .30,
    weights: ScoreWeights.fragment,
  );
  static const frontload = ModePolicy(
    mode: PlanMode.frontload,
    batchCapMin: 60,
    dailyBatchLimit: 2,
    leadWindowRatio: .50,
    bufferRatio: .30,
    weights: ScoreWeights.frontload,
    reorderMiddle: true,
  );

  static ModePolicy parse(String value) => parseModePolicy(value);

  /// Lead windows use remaining/total-span ratios, not elapsed-time ratios.
  /// An invalid creation span is safely treated as entered; overdue tasks are
  /// still independently excluded by the planner.
  bool isInLeadWindow({
    required int createdAt,
    required int dueAt,
    required int now,
  }) {
    if (mode == PlanMode.balanced) {
      return true;
    }
    final totalSpan = dueAt - createdAt;
    if (totalSpan <= 0) {
      final rawDays = ((dueAt - now) / 86400000).ceil();
      final daysLeft = rawDays < 1 ? 1 : rawDays;
      return daysLeft >= 1;
    }
    final remaining = dueAt - now;
    return remaining <= totalSpan * leadWindowRatio;
  }
}

ModePolicy parseModePolicy(String value) {
  switch (value.trim().toLowerCase()) {
    case 'ddl':
    case '截止':
    case '截止型':
    case '死线':
      return ModePolicy.ddl;
    case 'balanced':
    case '均匀':
    case '均衡':
      return ModePolicy.balanced;
    case 'sprint':
    case '一鼓作气':
    case '冲刺':
      return ModePolicy.sprint;
    case 'fragment':
    case '零敲碎打':
    case '碎片':
      return ModePolicy.fragment;
    case 'frontload':
    case '先冲后拖':
    case '前置':
      return ModePolicy.frontload;
    default:
      throw ArgumentError.value(value, 'value', 'Unknown planning mode.');
  }
}

bool isInLeadWindow({
  required ModePolicy policy,
  required int createdAt,
  required int dueAt,
  required int now,
}) {
  return policy.isInLeadWindow(
    createdAt: createdAt,
    dueAt: dueAt,
    now: now,
  );
}

class PlannerTask {
  final String id;
  final String title;
  final int? estMin;
  final int? doneMin;
  final List<DoneBatch> doneBatches;
  final int dueAt;
  final int createdAt;
  final int? earliestStart;
  final int? availableBatchCount;
  final List<int>? availableBatchMinutes;
  final bool active;
  final int importance;
  final int complexity;

  const PlannerTask({
    required this.id,
    required this.estMin,
    required this.dueAt,
    required this.createdAt,
    this.title = '',
    this.doneMin,
    this.doneBatches = const [],
    this.earliestStart,
    this.availableBatchCount,
    this.availableBatchMinutes,
    this.active = true,
    this.importance = 3,
    this.complexity = 3,
  });

  int get effectiveDoneMin => doneMin ?? sumDoneMin(doneBatches);
}

/// Existing cards occupy daily batch slots and contribute to today's minutes.
class TodayBatch {
  final String taskId;
  final int minutes;

  const TodayBatch({
    required this.taskId,
    required this.minutes,
  });
}

class ScoredTask {
  final PlannerTask task;
  final ScoreResult score;
  final ModePolicy policy;
  final bool inLeadWindow;
  final bool schedulable;
  final String? holdReason;

  const ScoredTask({
    required this.task,
    required this.score,
    required this.policy,
    required this.inLeadWindow,
    required this.schedulable,
    this.holdReason,
  });
}

class PlanCard {
  final String taskId;
  final String title;
  final int minutes;
  final int existingMinutes;
  final int newMinutes;
  final List<int> newBatchMinutes;
  final int existingBatchCount;
  final ScoreResult score;
  final int dueAt;
  final bool forced;
  final bool urgent;
  final bool dueToday;
  final bool multipleDueToday;
  final int sameDayDueCount;
  final String explanation;
  final String why;

  const PlanCard({
    required this.taskId,
    required this.title,
    required this.minutes,
    required this.existingMinutes,
    required this.newMinutes,
    required this.newBatchMinutes,
    required this.existingBatchCount,
    required this.score,
    required this.dueAt,
    required this.forced,
    required this.urgent,
    required this.dueToday,
    required this.multipleDueToday,
    required this.sameDayDueCount,
    required this.explanation,
    required this.why,
  });

  int get batchCount => existingBatchCount + newBatchMinutes.length;
  bool get hasSameDayDueCluster => sameDayDueCount > 1;
}

class PlanResult {
  final List<PlanCard> cards;
  final List<ScoredTask> scoredTasks;
  final bool overload;
  final double overloadMinutes;
  final double capacityMinutes;
  final int totalMinutes;
  final List<String> explanations;
  final bool hasMultipleDueToday;

  const PlanResult({
    required this.cards,
    required this.scoredTasks,
    required this.overload,
    required this.overloadMinutes,
    required this.capacityMinutes,
    required this.totalMinutes,
    required this.explanations,
    required this.hasMultipleDueToday,
  });
}

PlanResult planTasks({
  required List<PlannerTask> tasks,
  required int now,
  ModePolicy policy = ModePolicy.ddl,
  Map<String, ModePolicy> taskPolicies = const {},
  Map<String, double> bufferOverrides = const {},
  Map<String, int> batchCapOverrides = const {},
  ScoreWeights? weightsOverride,
  List<TodayBatch> todayBatches = const [],
  int capacityMin = 180,
  double calibration = 1,
}) {
  final explanations = <String>[];
  final scored = <ScoredTask>[];

  for (final task in tasks) {
    final label = task.title.isEmpty ? task.id : task.title;
    if (!task.active) {
      explanations.add('$label：非活动任务，不排批次。');
      continue;
    }
    if (task.estMin == null || task.estMin! <= 0) {
      explanations.add('$label：缺少有效预估时长，不排批次。');
      continue;
    }
    if (task.earliestStart != null && task.earliestStart! > now) {
      explanations.add('$label：尚未到最早开始时间，不排批次。');
      continue;
    }
    if (isOverdueAt04(task.dueAt, DateTime.fromMillisecondsSinceEpoch(now))) {
      explanations.add('$label：已逾期，不排批次。');
      continue;
    }

    final taskPolicy = taskPolicies[task.id] ?? policy;
    final result = scoreTask(
      estMin: task.estMin!,
      doneMin: task.effectiveDoneMin,
      dueAt: task.dueAt,
      now: now,
      importance: task.importance,
      complexity: task.complexity,
      capacityMin: capacityMin,
      calibration: calibration,
      bufferRatio: bufferOverrides[task.id] ?? taskPolicy.bufferRatio,
      weights: weightsOverride ?? taskPolicy.weights,
    );
    final inWindow = taskPolicy.isInLeadWindow(
      createdAt: task.createdAt,
      dueAt: task.dueAt,
      now: now,
    );
    final canSchedule = inWindow && result.R > 0;
    final holdReason = !inWindow
        ? '未进入提前量窗口，仅计分。'
        : result.R <= 0
            ? '剩余时长为 0，无需排批次。'
            : null;
    if (holdReason != null) {
      explanations.add('$label：$holdReason');
    }
    scored.add(ScoredTask(
      task: task,
      score: result,
      policy: taskPolicy,
      inLeadWindow: inWindow,
      schedulable: canSchedule,
      holdReason: holdReason,
    ));
  }

  scored.sort((a, b) {
    final byScore = b.score.score.compareTo(a.score.score);
    if (byScore != 0) {
      return byScore;
    }
    final byDue = a.task.dueAt.compareTo(b.task.dueAt);
    if (byDue != 0) {
      return byDue;
    }
    return a.task.id.compareTo(b.task.id);
  });

  final existingCounts = <String, int>{};
  final existingMinutes = <String, int>{};
  for (final batch in todayBatches) {
    if (batch.minutes < 0) {
      throw ArgumentError.value(
        batch.minutes,
        'todayBatches.minutes',
        'Must not be negative.',
      );
    }
    existingCounts.update(
      batch.taskId,
      (value) => value + 1,
      ifAbsent: () => 1,
    );
    existingMinutes.update(
      batch.taskId,
      (value) => value + batch.minutes,
      ifAbsent: () => batch.minutes,
    );
  }

  final dueCounts = <String, int>{};
  for (final item in scored) {
    final key = _businessDateKey(item.task.dueAt);
    dueCounts.update(key, (value) => value + 1, ifAbsent: () => 1);
  }
  final currentDateKey = _businessDateKey(now);
  final todayDueCount = dueCounts[currentDateKey] ?? 0;
  final effectiveCapacity = capacityMin * calibration;
  var sumRemaining = 0.0;
  var sumSupply = 0.0;
  for (final item in scored) {
    sumRemaining += item.score.R;
    sumSupply += item.score.D * item.score.pEff;
  }
  final overloadGap = sumRemaining - sumSupply;

  final eligible = scored.where((item) => item.schedulable).toList();
  final cardsById = <String, PlanCard>{};

  PlanCard? buildCard(ScoredTask item) {
    final task = item.task;
    final result = item.score;
    final taskPolicy = item.policy;
    final batchCap = batchCapOverrides[task.id] ?? taskPolicy.batchCapMin;
    final count = existingCounts[task.id] ?? 0;
    final alreadyMinutes = existingMinutes[task.id] ?? 0;
    final remaining = result.R.round();
    final rawDailyNeed = (result.R / result.D).ceil();
    final dailyNeed = rawDailyNeed < remaining ? rawDailyNeed : remaining;
    final availableSlots = taskPolicy.dailyBatchLimit - count;
    final remainingSlots = availableSlots > 0 ? availableSlots : 0;
    final availableBatches = task.availableBatchCount;
    final actualBatchMinutes = task.availableBatchMinutes;
    final slots = availableBatches == null
        ? remainingSlots
        : availableBatches < remainingSlots
            ? (availableBatches > 0 ? availableBatches : 0)
            : remainingSlots;
    final needAfterExisting = dailyNeed - alreadyMinutes;
    final remainingAfterExisting = remaining - alreadyMinutes;
    var newMinutes = needAfterExisting < remainingAfterExisting
        ? needAfterExisting
        : remainingAfterExisting;
    final slotCapacity = slots * batchCap;
    if (newMinutes > slotCapacity) {
      newMinutes = slotCapacity;
    }
    if (newMinutes < 0) {
      newMinutes = 0;
    }
    final newBatches = actualBatchMinutes == null
        ? _splitTodayMinutes(newMinutes, batchCap, slots)
        : _pickActualBatches(
            targetMinutes: newMinutes,
            availableMinutes: actualBatchMinutes,
            maximumBatches: slots,
            maximumMinutes: remainingAfterExisting,
          );
    if (newBatches.isNotEmpty) {
      newMinutes = newBatches.fold<int>(0, (sum, value) => sum + value);
    }
    final minutes = alreadyMinutes + newMinutes;
    if (minutes <= 0) {
      return null;
    }
    final dueToday = _businessDateKey(task.dueAt) == currentDateKey;
    final forced = dueToday || result.T > 1;
    final urgent = (dueToday && minutes < remaining) ||
        (result.T > 1 && minutes < dailyNeed);
    final sameDayCount = dueCounts[_businessDateKey(task.dueAt)] ?? 0;
    final needText =
        remaining < 60 ? '$remaining 分钟' : '${format1(remaining / 60)} 小时';
    final explanation = '还剩 ${result.days} 天 · 需 $needText · 今日排 $minutes 分钟';
    final modeName = _modeLabel(taskPolicy.mode);
    final why = '$explanation。评分 ${format1(result.score)}，'
        "T'=${format1(result.Tprime)}，重要度 ${task.importance}/5，"
        '复杂度 ${task.complexity}/5；剩余 $remaining 分钟，'
        '原始窗口 ${result.days} 天，缓冲 ${result.buf} 天'
        '（${format1(taskPolicy.bufferRatio * 100)}%），有效窗口 ${result.D} 天；'
        '有效日产能 ${format1(result.pEff)} 分钟，'
        '日需 ${format1(result.requiredDailyMin)} 分钟；'
        '采用$modeName模式，单批上限 $batchCap 分钟，'
        '今日已有 $count 批，新增 ${newBatches.length} 批。';

    return PlanCard(
      taskId: task.id,
      title: task.title,
      minutes: minutes,
      existingMinutes: alreadyMinutes,
      newMinutes: newMinutes,
      newBatchMinutes: List.unmodifiable(newBatches),
      existingBatchCount: count,
      score: result,
      dueAt: task.dueAt,
      forced: forced,
      urgent: urgent,
      dueToday: dueToday,
      multipleDueToday: dueToday && todayDueCount > 1,
      sameDayDueCount: sameDayCount,
      explanation: explanation,
      why: why,
    );
  }

  // Mandatory and existing cards share the same deterministic global hard cap.
  for (final item in eligible) {
    if (cardsById.length >= 5) break;
    final task = item.task;
    final dueToday = _businessDateKey(task.dueAt) == currentDateKey;
    final hasExisting = (existingMinutes[task.id] ?? 0) > 0;
    if (dueToday || item.score.T > 1 || hasExisting) {
      final card = buildCard(item);
      if (card != null) {
        cardsById[task.id] = card;
      }
    }
  }

  var totalMinutes = cardsById.values.fold<int>(
    0,
    (sum, card) => sum + card.minutes,
  );
  for (final item in eligible) {
    if (cardsById.length >= 5) break;
    if (cardsById.containsKey(item.task.id)) {
      continue;
    }
    final card = buildCard(item);
    if (card == null) {
      continue;
    }
    if (cardsById.isNotEmpty &&
        totalMinutes + card.minutes > effectiveCapacity * 1.1) {
      continue;
    }
    cardsById[item.task.id] = card;
    totalMinutes += card.minutes;
  }

  // A valid, schedulable backlog always produces at least one card when a
  // daily slot is available; zero-minute/degenerate existing data is skipped.
  if (cardsById.isEmpty) {
    for (final item in eligible) {
      final card = buildCard(item);
      if (card != null) {
        cardsById[item.task.id] = card;
        totalMinutes = card.minutes;
        break;
      }
    }
  }

  final cards = <PlanCard>[];
  for (final item in scored) {
    final card = cardsById[item.task.id];
    if (card != null) {
      cards.add(card);
    }
  }
  if (overloadGap > 0) {
    explanations.add(
      '总剩余 ${format1(sumRemaining)} 分钟，超过有效供给 '
      '${format1(sumSupply)} 分钟，超载 ${format1(overloadGap)} 分钟。',
    );
  }

  return PlanResult(
    cards: List.unmodifiable(cards),
    scoredTasks: List.unmodifiable(scored),
    overload: overloadGap > 0,
    overloadMinutes: overloadGap > 0 ? overloadGap : 0,
    capacityMinutes: effectiveCapacity,
    totalMinutes: totalMinutes,
    explanations: List.unmodifiable(explanations),
    hasMultipleDueToday: todayDueCount > 1,
  );
}

List<int> _pickActualBatches({
  required int targetMinutes,
  required List<int> availableMinutes,
  required int maximumBatches,
  required int maximumMinutes,
}) {
  if (targetMinutes <= 0 || maximumBatches <= 0 || maximumMinutes <= 0) {
    return <int>[];
  }
  final selected = <int>[];
  var selectedMinutes = 0;
  for (final minutes in availableMinutes) {
    if (selected.length >= maximumBatches ||
        selectedMinutes >= targetMinutes ||
        selectedMinutes + minutes > maximumMinutes) {
      break;
    }
    if (minutes <= 0) continue;
    selected.add(minutes);
    selectedMinutes += minutes;
  }
  return selected;
}

List<int> _splitTodayMinutes(int minutes, int cap, int availableSlots) {
  if (minutes <= 0 || availableSlots <= 0) {
    return <int>[];
  }
  var count = (minutes / cap).ceil();
  if (count < 1) {
    count = 1;
  }
  if (count > availableSlots) {
    count = availableSlots;
  }
  final base = minutes ~/ count;
  final extra = minutes % count;
  return List<int>.generate(
    count,
    (index) => base + (index < extra ? 1 : 0),
  );
}

String _businessDateKey(int epochMs) =>
    todayKey(DateTime.fromMillisecondsSinceEpoch(epochMs));

String _modeLabel(PlanMode mode) {
  switch (mode) {
    case PlanMode.ddl:
      return 'DDL';
    case PlanMode.balanced:
      return '均匀';
    case PlanMode.sprint:
      return '一鼓作气';
    case PlanMode.fragment:
      return '零敲碎打';
    case PlanMode.frontload:
      return '先冲后拖';
  }
}

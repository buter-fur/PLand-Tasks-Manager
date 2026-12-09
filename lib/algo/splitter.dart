class BatchDraft {
  final int seq;
  final int stageSeq;
  final String name;
  final int minutes;
  final String? plannedDate;
  final bool isCompleted;
  final int? doneMin;
  final int carry;

  const BatchDraft({
    required this.seq,
    required this.minutes,
    this.stageSeq = 0,
    this.name = '执行',
    this.plannedDate,
    this.isCompleted = false,
    this.doneMin,
    this.carry = 0,
  });

  int get effectiveDoneMin {
    if (!isCompleted) {
      return 0;
    }
    return doneMin ?? minutes;
  }

  BatchDraft copyWith({
    int? seq,
    int? stageSeq,
    String? name,
    int? minutes,
    String? plannedDate,
    bool? isCompleted,
    int? doneMin,
    int? carry,
  }) {
    return BatchDraft(
      seq: seq ?? this.seq,
      stageSeq: stageSeq ?? this.stageSeq,
      name: name ?? this.name,
      minutes: minutes ?? this.minutes,
      plannedDate: plannedDate ?? this.plannedDate,
      isCompleted: isCompleted ?? this.isCompleted,
      doneMin: doneMin ?? this.doneMin,
      carry: carry ?? this.carry,
    );
  }
}

class StageDraft {
  final int seq;
  final String name;
  final double pct;
  final int estMin;
  final List<BatchDraft> batches;

  /// 文档给这一阶段写了时间时才有值（epoch 毫秒）。
  final int? dueAt;

  const StageDraft({
    required this.name,
    required this.pct,
    this.seq = 0,
    this.estMin = 0,
    this.batches = const [],
    this.dueAt,
  });

  StageDraft copyWith({
    int? seq,
    String? name,
    double? pct,
    int? estMin,
    List<BatchDraft>? batches,
    int? dueAt,
  }) {
    return StageDraft(
      seq: seq ?? this.seq,
      name: name ?? this.name,
      pct: pct ?? this.pct,
      estMin: estMin ?? this.estMin,
      batches: batches ?? this.batches,
      dueAt: dueAt ?? this.dueAt,
    );
  }
}

class SplitResult {
  final List<StageDraft> stages;
  final List<BatchDraft> batches;

  SplitResult({
    required List<StageDraft> stages,
    required List<BatchDraft> batches,
  })  : stages = List.unmodifiable(stages),
        batches = List.unmodifiable(batches);
}

const List<StageDraft> defaultStageDrafts = [
  StageDraft(name: '明确要求', pct: .10),
  StageDraft(name: '收集资料', pct: .25),
  StageDraft(name: '搭框架', pct: .15),
  StageDraft(name: '主体', pct: .35),
  StageDraft(name: '检查修改', pct: .15),
];

List<StageDraft> normalizeStages(List<StageDraft> drafts) {
  if (drafts.isEmpty) {
    return <StageDraft>[];
  }
  var total = 0.0;
  for (final draft in drafts) {
    if (!draft.pct.isFinite || draft.pct < 0) {
      throw ArgumentError.value(
        draft.pct,
        'drafts.pct',
        'Must be finite and not negative.',
      );
    }
    total += draft.pct;
  }
  if (total <= 0) {
    throw ArgumentError.value(
        drafts, 'drafts', 'Percent sum must be positive.');
  }
  return List<StageDraft>.unmodifiable([
    for (var index = 0; index < drafts.length; index++)
      drafts[index].copyWith(
        seq: index + 1,
        pct: drafts[index].pct / total,
        estMin: 0,
        batches: const [],
      ),
  ]);
}

/// Builds near-even integer batches. Rounding is corrected when it would
/// overflow the target cap; consequently 50/45 becomes two 25-minute batches.
List<BatchDraft> buildBatches(
  int estMin,
  int capMin, {
  int startSeq = 1,
  int stageSeq = 0,
  String name = '执行',
  String? plannedDate,
  int? originalBatchMin,
  int taskBatchCapMin = 90,
  bool allowIncrease = true,
}) {
  if (estMin < 0) {
    throw ArgumentError.value(estMin, 'estMin', 'Must not be negative.');
  }
  if (estMin == 0) {
    return <BatchDraft>[];
  }
  if (capMin <= 0 || taskBatchCapMin <= 0) {
    throw ArgumentError('Batch caps must be positive.');
  }
  if (startSeq < 0) {
    throw ArgumentError.value(startSeq, 'startSeq', 'Must not be negative.');
  }

  final original = originalBatchMin == null || originalBatchMin <= 0
      ? capMin
      : originalBatchMin;
  final growthCap = original * 1.5 > 10 ? original * 1.5 : 10.0;
  var maxAllowed =
      growthCap < taskBatchCapMin ? growthCap : taskBatchCapMin.toDouble();
  if (!allowIncrease) {
    maxAllowed = maxAllowed < original ? maxAllowed : original.toDouble();
  }
  if (maxAllowed <= 0) {
    throw ArgumentError('The batch guard does not allow a positive batch.');
  }

  var count = (estMin / capMin).round();
  if (count < 1) {
    count = 1;
  }
  final targetCap = originalBatchMin == null
      ? (capMin < taskBatchCapMin ? capMin : taskBatchCapMin)
      : maxAllowed;
  final capRequiredCount = (estMin / targetCap).ceil();
  if (count < capRequiredCount) {
    count = capRequiredCount;
  }

  // Choosing a feasible count is equivalent to merging a tiny remainder into
  // a neighbour, while avoiding a second non-conserving rounding pass.
  final minimumCount = (estMin / maxAllowed).ceil();
  final maximumCountWithoutTiny = estMin < 10 ? 1 : estMin ~/ 10;
  if (minimumCount > maximumCountWithoutTiny) {
    if (estMin < 10 && estMin <= maxAllowed) {
      count = 1;
    } else {
      throw ArgumentError(
        'No integer split can satisfy both the 10-minute merge rule and cap.',
      );
    }
  } else {
    if (count < minimumCount) {
      count = minimumCount;
    }
    if (count > maximumCountWithoutTiny) {
      count = maximumCountWithoutTiny;
    }
  }

  final values = _evenMinutes(estMin, count);
  return List<BatchDraft>.unmodifiable([
    for (var index = 0; index < values.length; index++)
      BatchDraft(
        seq: startSeq + index,
        stageSeq: stageSeq,
        name: values.length == 1 ? name : '$name ${index + 1}',
        minutes: values[index],
        plannedDate: plannedDate,
      ),
  ]);
}

SplitResult splitTask({
  required int estMin,
  int capMin = 90,
  List<StageDraft>? stageDrafts,
  int taskBatchCapMin = 90,
}) {
  if (estMin < 0) {
    throw ArgumentError.value(estMin, 'estMin', 'Must not be negative.');
  }
  if (capMin <= 0) {
    throw ArgumentError.value(capMin, 'capMin', 'Must be positive.');
  }
  if (estMin == 0) {
    return SplitResult(stages: const [], batches: const []);
  }
  if (estMin < 2 * capMin) {
    final batches = buildBatches(
      estMin,
      capMin,
      taskBatchCapMin: taskBatchCapMin,
    );
    return SplitResult(stages: const [], batches: batches);
  }

  final requestedStages = stageDrafts == null || stageDrafts.isEmpty
      ? defaultStageDrafts
      : stageDrafts;
  final stages = normalizeStages(requestedStages);
  final stageMinutes = _allocateStageMinutes(estMin, stages);
  final outputStages = <StageDraft>[];
  final allBatches = <BatchDraft>[];
  var nextSeq = 1;
  for (var index = 0; index < stages.length; index++) {
    final batches = buildBatches(
      stageMinutes[index],
      capMin,
      startSeq: nextSeq,
      stageSeq: stages[index].seq,
      name: stages[index].name,
      taskBatchCapMin: taskBatchCapMin,
    );
    nextSeq += batches.length;
    outputStages.add(stages[index].copyWith(
      estMin: stageMinutes[index],
      batches: batches,
    ));
    allBatches.addAll(batches);
  }
  return SplitResult(stages: outputStages, batches: allBatches);
}

/// Completed batches retain both their identity and date. Pending batches keep
/// their count and sequence, and only receive newly distributed date keys.
List<BatchDraft> replanDates({
  required List<BatchDraft> batches,
  required String startDate,
  required String dueDate,
}) {
  final dates = _dateKeysBetween(startDate, dueDate);
  final pending = batches.where((batch) => !batch.isCompleted).toList()
    ..sort((a, b) => a.seq.compareTo(b.seq));
  final assignedDates = <int, String>{};
  for (var index = 0; index < pending.length; index++) {
    final dateIndex =
        dates.length == 1 ? 0 : index * dates.length ~/ pending.length;
    final safeIndex = dateIndex < dates.length ? dateIndex : dates.length - 1;
    assignedDates[pending[index].seq] = dates[safeIndex];
  }
  return List<BatchDraft>.unmodifiable([
    for (final batch in batches)
      batch.isCompleted
          ? batch
          : batch.copyWith(plannedDate: assignedDates[batch.seq]),
  ]);
}

/// Preserves completed batch objects, discards obsolete pending batches, and
/// builds only max(0, newEst-done) remaining minutes.
List<BatchDraft> rebuildRemaining({
  required List<BatchDraft> batches,
  required int newEstMin,
  int capMin = 90,
  int taskBatchCapMin = 90,
  int? originalBatchMin,
  bool bufferUnused = false,
  int carry = 0,
  String? startDate,
  String? dueDate,
}) {
  if (newEstMin < 0) {
    throw ArgumentError.value(newEstMin, 'newEstMin', 'Must not be negative.');
  }
  final completed = batches.where((batch) => batch.isCompleted).toList();
  final done = completed.fold<int>(
    0,
    (sum, batch) => sum + batch.effectiveDoneMin,
  );
  final remaining = newEstMin - done > 0 ? newEstMin - done : 0;
  final nextSeq = batches.fold<int>(
        0,
        (maxSeq, batch) => batch.seq > maxSeq ? batch.seq : maxSeq,
      ) +
      1;
  final inferredOriginal = originalBatchMin ??
      (batches.isEmpty
          ? capMin
          : (batches.fold<int>(0, (sum, batch) => sum + batch.minutes) /
                  batches.length)
              .round());
  final rebuilt = buildBatches(
    remaining,
    capMin,
    startSeq: nextSeq,
    name: '剩余执行',
    originalBatchMin: inferredOriginal,
    taskBatchCapMin: taskBatchCapMin,
    allowIncrease: !bufferUnused && carry < 2,
  );
  final result = <BatchDraft>[...completed, ...rebuilt]
    ..sort((a, b) => a.seq.compareTo(b.seq));
  if (startDate != null && dueDate != null && result.isNotEmpty) {
    return replanDates(
      batches: result,
      startDate: startDate,
      dueDate: dueDate,
    );
  }
  return List<BatchDraft>.unmodifiable(result);
}

List<int> _evenMinutes(int total, int count) {
  final base = total ~/ count;
  final extra = total % count;
  return List<int>.generate(
    count,
    (index) => base + (index < extra ? 1 : 0),
  );
}

List<int> _allocateStageMinutes(int estMin, List<StageDraft> stages) {
  final values = <int>[];
  final fractions = <double>[];
  var allocated = 0;
  for (final stage in stages) {
    final exact = estMin * stage.pct;
    final minutes = exact.floor();
    values.add(minutes);
    fractions.add(exact - minutes);
    allocated += minutes;
  }
  final order = List<int>.generate(stages.length, (index) => index)
    ..sort((a, b) {
      final byFraction = fractions[b].compareTo(fractions[a]);
      return byFraction != 0 ? byFraction : a.compareTo(b);
    });
  var remainder = estMin - allocated;
  for (var index = 0; remainder > 0; index++, remainder--) {
    values[order[index % order.length]]++;
  }
  return values;
}

List<String> _dateKeysBetween(String startDate, String dueDate) {
  final start = _parseDateKey(startDate);
  var end = _parseDateKey(dueDate);
  if (end.isBefore(start)) {
    end = start;
  }
  final result = <String>[];
  for (var cursor = start;
      !cursor.isAfter(end);
      cursor = cursor.add(const Duration(days: 1))) {
    result.add(_formatDateKey(cursor));
  }
  return result;
}

DateTime _parseDateKey(String value) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (match == null) {
    throw ArgumentError.value(value, 'value', 'Expected YYYY-MM-DD.');
  }
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final result = DateTime.utc(year, month, day);
  if (result.year != year || result.month != month || result.day != day) {
    throw ArgumentError.value(value, 'value', 'Invalid calendar date.');
  }
  return result;
}

String _formatDateKey(DateTime value) {
  final year = value.year.toString().padLeft(4, '0');
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

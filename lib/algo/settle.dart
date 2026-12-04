import 'calibration.dart';
import 'learning.dart';

enum SettleBatchStatus { pending, today, deferred, done, skipped, frozen }

class SettleBatch {
  final String id;
  final String taskId;
  final SettleBatchStatus status;
  final int estMin;
  final int? doneMin;
  final int carry;
  final String? plannedDate;

  const SettleBatch({
    required this.id,
    required this.taskId,
    required this.status,
    required this.estMin,
    required this.plannedDate,
    this.doneMin,
    this.carry = 0,
  });

  bool get isDone => status == SettleBatchStatus.done;

  int get effectiveDoneMin {
    final value = doneMin ?? (isDone ? estMin : 0);
    if (value <= 0) {
      return 0;
    }
    return value > estMin ? estMin : value;
  }

  SettleBatch copyWith({
    SettleBatchStatus? status,
    int? estMin,
    int? doneMin,
    int? carry,
    String? plannedDate,
  }) {
    return SettleBatch(
      id: id,
      taskId: taskId,
      status: status ?? this.status,
      estMin: estMin ?? this.estMin,
      doneMin: doneMin ?? this.doneMin,
      carry: carry ?? this.carry,
      plannedDate: plannedDate ?? this.plannedDate,
    );
  }
}

class SettlementResult {
  final bool settled;
  final String today;
  final String lastSettled;
  final List<SettleBatch> batches;
  final Map<String, int> taskCarry;
  final bool needsNegotiation;
  final double calibration;
  final int stallDays;
  final bool stallNegotiation;
  final double? actualRatio;
  final List<String> missedBatchIds;
  final List<String> frozenBatchIds;

  const SettlementResult({
    required this.settled,
    required this.today,
    required this.lastSettled,
    required this.batches,
    required this.taskCarry,
    required this.needsNegotiation,
    required this.calibration,
    required this.stallDays,
    required this.stallNegotiation,
    required this.actualRatio,
    required this.missedBatchIds,
    required this.frozenBatchIds,
  });
}

/// Returns the local business-date key for a 04:00 day boundary.
/// [offset] is applied to the supplied clock before the boundary is evaluated.
String dateKeyAt04(
  DateTime now, {
  Duration offset = Duration.zero,
}) {
  final shifted = now.add(offset).subtract(const Duration(hours: 4));
  final year = shifted.year.toString().padLeft(4, '0');
  final month = shifted.month.toString().padLeft(2, '0');
  final day = shifted.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

String nextSchedulableDate(
  String today, {
  Set<String> unavailableDates = const {},
}) {
  var candidate = _addDaysToKey(today, 1);
  var guard = 0;
  while (unavailableDates.contains(candidate) && guard < 3660) {
    candidate = _addDaysToKey(candidate, 1);
    guard++;
  }
  if (unavailableDates.contains(candidate)) {
    throw ArgumentError('No schedulable date found within ten years.');
  }
  return candidate;
}

SettlementResult settleDay({
  required DateTime now,
  required List<SettleBatch> batches,
  String? lastSettled,
  Map<String, int> taskCarry = const {},
  double oldCalibration = 1,
  int stallDays = 0,
  bool isProbe = false,
  Duration offset = Duration.zero,
  Set<String> unavailableDates = const {},
}) {
  final today = dateKeyAt04(now, offset: offset);
  if (lastSettled == today) {
    return SettlementResult(
      settled: false,
      today: today,
      lastSettled: today,
      batches: List.unmodifiable(batches),
      taskCarry: Map.unmodifiable(taskCarry),
      needsNegotiation: _hasNegotiation(taskCarry, batches),
      calibration: oldCalibration,
      stallDays: stallDays,
      stallNegotiation: false,
      actualRatio: null,
      missedBatchIds: const [],
      frozenBatchIds: const [],
    );
  }

  final nextDate = nextSchedulableDate(
    today,
    unavailableDates: unavailableDates,
  );
  final missedIds = <String>[];
  final afterMiss = <SettleBatch>[];
  for (final batch in batches) {
    if (batch.status == SettleBatchStatus.today && !batch.isDone) {
      missedIds.add(batch.id);
      afterMiss.add(batch.copyWith(
        status: SettleBatchStatus.deferred,
        carry: batch.carry + 1,
        plannedDate: nextDate,
      ));
    } else {
      afterMiss.add(batch);
    }
  }

  final carries = <String, int>{...taskCarry};
  for (final batch in afterMiss) {
    final previous = carries[batch.taskId] ?? 0;
    if (batch.carry > previous) {
      carries[batch.taskId] = batch.carry;
    }
  }

  final frozenIds = <String>[];
  final settledBatches = <SettleBatch>[];
  for (final batch in afterMiss) {
    final shouldFreeze = (carries[batch.taskId] ?? 0) >= 2 &&
        (batch.status == SettleBatchStatus.pending ||
            batch.status == SettleBatchStatus.today ||
            batch.status == SettleBatchStatus.deferred);
    if (shouldFreeze) {
      frozenIds.add(batch.id);
      settledBatches.add(batch.copyWith(status: SettleBatchStatus.frozen));
    } else {
      settledBatches.add(batch);
    }
  }

  var denominator = 0;
  var numerator = 0;
  for (final batch in batches) {
    final inScope = batch.estMin > 0 &&
        ((batch.plannedDate != null &&
                batch.plannedDate!.compareTo(today) <= 0) ||
            batch.status == SettleBatchStatus.today);
    if (inScope) {
      denominator += batch.estMin;
      numerator += batch.effectiveDoneMin;
    }
  }
  final ratio = denominator > 0 ? numerator / denominator : null;
  final outcome = applyDayOutcome(
    oldCalibration: oldCalibration,
    quotaMin: denominator,
    doneMin: numerator,
    stallDays: stallDays,
    isProbe: isProbe,
  );
  final calibration = outcome.calibration;
  final needsNegotiation = carries.values.any((carry) => carry >= 2);

  return SettlementResult(
    settled: true,
    today: today,
    lastSettled: today,
    batches: List.unmodifiable(settledBatches),
    taskCarry: Map.unmodifiable(carries),
    needsNegotiation: needsNegotiation || outcome.shouldNegotiate,
    calibration: calibration,
    stallDays: outcome.stallDays,
    stallNegotiation: outcome.shouldNegotiate,
    actualRatio: ratio,
    missedBatchIds: List.unmodifiable(missedIds),
    frozenBatchIds: List.unmodifiable(frozenIds),
  );
}

bool _hasNegotiation(Map<String, int> carries, List<SettleBatch> batches) {
  if (carries.values.any((carry) => carry >= 2)) {
    return true;
  }
  return batches.any((batch) => batch.carry >= 2);
}

String _addDaysToKey(String value, int days) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (match == null) {
    throw ArgumentError.value(value, 'value', 'Expected YYYY-MM-DD.');
  }
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final date = DateTime.utc(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    throw ArgumentError.value(value, 'value', 'Invalid calendar date.');
  }
  final shifted = date.add(Duration(days: days));
  final resultYear = shifted.year.toString().padLeft(4, '0');
  final resultMonth = shifted.month.toString().padLeft(2, '0');
  final resultDay = shifted.day.toString().padLeft(2, '0');
  return '$resultYear-$resultMonth-$resultDay';
}

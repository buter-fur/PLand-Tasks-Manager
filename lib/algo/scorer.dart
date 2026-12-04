class ScoreWeights {
  final double wT;
  final double wI;
  final double wC;

  const ScoreWeights({
    required this.wT,
    required this.wI,
    required this.wC,
  });

  static const ddl = ScoreWeights(wT: .55, wI: .30, wC: .15);
  static const balanced = ScoreWeights(wT: .35, wI: .40, wC: .25);
  static const sprint = ScoreWeights(wT: .40, wI: .35, wC: .25);
  static const fragment = ScoreWeights(wT: .40, wI: .35, wC: .25);
  static const frontload = ScoreWeights(wT: .45, wI: .35, wC: .20);
}

/// A completed batch whose checked items are converted to equivalent minutes.
class DoneBatch {
  final int estMin;
  final double checkedRatio;

  const DoneBatch({
    required this.estMin,
    this.checkedRatio = 1,
  });

  double get effectiveDoneMin {
    final ratio = checkedRatio.isNaN
        ? 0.0
        : checkedRatio < 0
            ? 0.0
            : checkedRatio > 1
                ? 1.0
                : checkedRatio;
    return estMin * ratio;
  }
}

/// Ratios are summed first and rounded once, avoiding accumulated rounding loss.
int sumDoneMin(Iterable<DoneBatch> batches) {
  var total = 0.0;
  for (final batch in batches) {
    total += batch.effectiveDoneMin;
  }
  return total.round();
}

class ScoreResult {
  final double R;
  final int days;
  final int buf;
  final int D;
  final double pEff;
  final double T;
  final double Tprime;
  final double score;
  final double progress;
  final double overloadPressure;
  final double overloadMinutes;
  final int estMin;
  final int doneMin;
  final bool progressBonus;

  const ScoreResult({
    required this.R,
    required this.days,
    required this.buf,
    required this.D,
    required this.pEff,
    required this.T,
    required this.Tprime,
    required this.score,
    required this.progress,
    required this.overloadPressure,
    required this.overloadMinutes,
    required this.estMin,
    required this.doneMin,
    required this.progressBonus,
  });

  double get remainingMin => R;
  int get daysLeft => days;
  int get bufferDays => buf;
  int get effectiveDays => D;
  double get effectiveCapacityMin => pEff;
  double get requiredDailyMin => T * pEff;
  String get scoreText => format1(score);
  String get tPrimeText => format1(Tprime);
}

String format1(num value) => value.toStringAsFixed(1);

ScoreResult scoreTask({
  required int estMin,
  required int doneMin,
  required int dueAt,
  required int now,
  required int importance,
  required int complexity,
  int capacityMin = 180,
  double calibration = 1,
  double bufferRatio = .25,
  ScoreWeights weights = ScoreWeights.ddl,
}) {
  if (estMin < 0) {
    throw ArgumentError.value(estMin, 'estMin', 'Must not be negative.');
  }
  if (capacityMin <= 0) {
    throw ArgumentError.value(capacityMin, 'capacityMin', 'Must be positive.');
  }
  if (!calibration.isFinite || calibration <= 0) {
    throw ArgumentError.value(
      calibration,
      'calibration',
      'Must be finite and positive.',
    );
  }
  if (!bufferRatio.isFinite || bufferRatio < 0) {
    throw ArgumentError.value(
      bufferRatio,
      'bufferRatio',
      'Must be finite and not negative.',
    );
  }

  final safeDone = doneMin < 0 ? 0 : doneMin;
  final remaining = (estMin - safeDone) < 0 ? 0 : estMin - safeDone;
  final rawDays = ((dueAt - now) / 86400000).ceil();
  final daysLeft = rawDays < 1 ? 1 : rawDays;
  final bufferDays = (daysLeft * bufferRatio).round();
  final effectiveDaysValue = daysLeft - bufferDays;
  final effectiveDays = effectiveDaysValue < 1 ? 1 : effectiveDaysValue;
  final effectiveCapacity = capacityMin * calibration;
  final requiredCapacityRatio = remaining / (effectiveDays * effectiveCapacity);
  final compressedTime = requiredCapacityRatio / (1 + requiredCapacityRatio);
  final progress = estMin == 0
      ? 0.0
      : (safeDone / estMin) < 0
          ? 0.0
          : (safeDone / estMin) > 1
              ? 1.0
              : safeDone / estMin;
  final hasProgressBonus = progress > .8;
  final rawScore = 100 *
      (weights.wT * compressedTime +
          weights.wI * importance / 5 +
          weights.wC * complexity / 5);
  final score = rawScore + (hasProgressBonus ? 5 : 0);
  final overloadMinutes = remaining - effectiveDays * effectiveCapacity;

  return ScoreResult(
    R: remaining.toDouble(),
    days: daysLeft,
    buf: bufferDays,
    D: effectiveDays,
    pEff: effectiveCapacity,
    T: requiredCapacityRatio,
    Tprime: compressedTime,
    score: score,
    progress: progress,
    overloadPressure: requiredCapacityRatio > 1 ? requiredCapacityRatio - 1 : 0,
    overloadMinutes: overloadMinutes > 0 ? overloadMinutes : 0,
    estMin: estMin,
    doneMin: safeDone,
    progressBonus: hasProgressBonus,
  );
}

import 'calibration.dart';

class CalibrationOutcome {
  const CalibrationOutcome({
    required this.calibration,
    required this.stallDays,
    required this.shouldNegotiate,
    required this.probed,
    required this.promoted,
  });

  final double calibration;
  final int stallDays;
  final bool shouldNegotiate;
  final bool probed;
  final bool promoted;
}

CalibrationOutcome applyDayOutcome({
  required double oldCalibration,
  required int quotaMin,
  required int doneMin,
  int stallDays = 0,
  bool isProbe = false,
}) {
  if (quotaMin <= 0) {
    return CalibrationOutcome(
      calibration: oldCalibration,
      stallDays: stallDays,
      shouldNegotiate: false,
      probed: false,
      promoted: false,
    );
  }
  final double ratio = (doneMin / quotaMin).clamp(0.0, 1.0);

  if (doneMin <= 0 || ratio <= 0.02) {
    final int nextStall = stallDays + 1;
    return CalibrationOutcome(
      calibration: oldCalibration,
      stallDays: nextStall,
      shouldNegotiate: nextStall == 3,
      probed: isProbe,
      promoted: false,
    );
  }

  // 完成得几乎满分：说明目标定低了，缓慢上探（探针日步子更大）。
  if (ratio >= 0.95) {
    final double step = isProbe ? 0.08 : 0.03;
    final double next = clampCalibration(oldCalibration + step);
    return CalibrationOutcome(
      calibration: next,
      stallDays: 0,
      shouldNegotiate: false,
      probed: isProbe,
      promoted: next > oldCalibration,
    );
  }

  return CalibrationOutcome(
    calibration: clampCalibration(0.7 * oldCalibration + 0.3 * ratio),
    stallDays: 0,
    shouldNegotiate: false,
    probed: isProbe,
    promoted: false,
  );
}

class WeightSample {
  const WeightSample({
    required this.urgency,
    required this.importance,
    required this.complexity,
  });

  final double urgency;
  final double importance;
  final double complexity;
}

Map<String, double> learnWeights(
  Map<String, double> current,
  List<WeightSample> samples, {
  double eta = 0.12,
}) {
  if (samples.isEmpty) return Map<String, double>.from(current);

  var wT = current['t'] ?? 0.35;
  var wI = current['i'] ?? 0.4;
  var wC = current['c'] ?? 0.25;

  for (final s in samples) {
    final total = s.urgency + s.importance + s.complexity;
    if (total <= 0) continue;
    final targetT = s.urgency / total;
    final targetI = s.importance / total;
    final targetC = s.complexity / total;
    wT += eta * (targetT - wT);
    wI += eta * (targetI - wI);
    wC += eta * (targetC - wC);
    final sum = wT + wI + wC;
    if (sum > 0) {
      wT /= sum;
      wI /= sum;
      wC /= sum;
    }
  }

  wT = wT.clamp(0.1, 0.6).toDouble();
  wI = wI.clamp(0.1, 0.6).toDouble();
  wC = wC.clamp(0.1, 0.6).toDouble();
  final sum = wT + wI + wC;
  return <String, double>{
    't': double.parse((wT / sum).toStringAsFixed(3)),
    'i': double.parse((wI / sum).toStringAsFixed(3)),
    'c': double.parse((wC / sum).toStringAsFixed(3)),
  };
}

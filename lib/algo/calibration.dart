double clampCalibration(double value) {
  if (value.isNaN || value <= .7) {
    return .7;
  }
  if (value >= 1.3) {
    return 1.3;
  }
  return value;
}

double updateCalibration(double oldValue, double? actualRatio) {
  if (actualRatio == null || !actualRatio.isFinite) {
    return oldValue;
  }
  final safeRatio = actualRatio < 0
      ? 0.0
      : actualRatio > 1
          ? 1.0
          : actualRatio;
  return clampCalibration(.7 * oldValue + .3 * safeRatio);
}

/// Without a baseline, the latest three samples must be strictly decreasing.
/// With a baseline, each of the latest three days must be below that capacity.
bool shouldPromptCapacityDecline(
  List<double> dailyCapacity, {
  double? expectedCapacity,
}) {
  if (dailyCapacity.length < 3) {
    return false;
  }
  final latest = dailyCapacity.sublist(dailyCapacity.length - 3);
  if (latest.any((value) => !value.isFinite)) {
    return false;
  }
  final expected = expectedCapacity;
  if (expected != null) {
    return expected.isFinite && latest.every((value) => value < expected);
  }
  return latest[0] > latest[1] && latest[1] > latest[2];
}

String? capacityDeclinePrompt(
  List<double> dailyCapacity, {
  double? expectedCapacity,
}) {
  if (!shouldPromptCapacityDecline(
    dailyCapacity,
    expectedCapacity: expectedCapacity,
  )) {
    return null;
  }
  return '产能已连续 3 天下降，建议减少今日安排或重新协商计划。';
}

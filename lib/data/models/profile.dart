import 'dart:convert';

const Object _unset = Object();

class Profile {
  final int dailyCapacityMin;
  final Map<String, int> weekdayCapacity;
  final String mode;
  final Map<String, double> weights;
  final double bufferRatio;
  final int maxBatchMin;
  final double calibration;
  final bool onboardingDone;
  final bool modelConsent;
  final String? apiBase;
  final String? apiModel;
  final String? lastSettledDate;
  final String themeMode;
  final int stallDays;

  const Profile({
    this.dailyCapacityMin = 180,
    this.weekdayCapacity = const {},
    this.mode = 'balanced',
    this.weights = const {'t': .35, 'i': .4, 'c': .25},
    this.bufferRatio = .25,
    this.maxBatchMin = 45,
    this.calibration = 1,
    this.onboardingDone = false,
    this.modelConsent = false,
    this.apiBase,
    this.apiModel,
    this.lastSettledDate,
    this.themeMode = 'system',
    this.stallDays = 0,
  });

  factory Profile.fromMap(Map<String, Object?> map) => Profile(
        dailyCapacityMin: map['daily_capacity_min']! as int,
        weekdayCapacity: _decodeIntMap(map['weekday_json'] as String?),
        mode: map['mode']! as String,
        weights: _decodeDoubleMap(map['weights_json'] as String?),
        bufferRatio: (map['buffer_ratio']! as num).toDouble(),
        maxBatchMin: map['max_batch_min']! as int,
        calibration: (map['calibration']! as num).toDouble(),
        onboardingDone: map['onboarding_done'] == 1,
        modelConsent: map['model_consent'] == 1,
        apiBase: map['api_base'] as String?,
        apiModel: map['api_model'] as String?,
        lastSettledDate: map['last_settled_date'] as String?,
        themeMode: (map['theme_mode'] as String?) ?? 'system',
        stallDays: (map['stall_days'] as int?) ?? 0,
      );

  int capacityForWeekday(int weekday) =>
      weekdayCapacity['$weekday'] ?? dailyCapacityMin;

  Map<String, Object?> toMap() => {
        'id': 1,
        'daily_capacity_min': dailyCapacityMin,
        'weekday_json': jsonEncode(weekdayCapacity),
        'mode': mode,
        'weights_json': jsonEncode(weights),
        'buffer_ratio': bufferRatio,
        'max_batch_min': maxBatchMin,
        'calibration': calibration,
        'onboarding_done': onboardingDone ? 1 : 0,
        'model_consent': modelConsent ? 1 : 0,
        'api_base': apiBase,
        'api_model': apiModel,
        'last_settled_date': lastSettledDate,
        'theme_mode': themeMode,
        'stall_days': stallDays,
      };

  Profile copyWith({
    int? dailyCapacityMin,
    Map<String, int>? weekdayCapacity,
    String? mode,
    Map<String, double>? weights,
    double? bufferRatio,
    int? maxBatchMin,
    double? calibration,
    bool? onboardingDone,
    bool? modelConsent,
    Object? apiBase = _unset,
    Object? apiModel = _unset,
    Object? lastSettledDate = _unset,
    String? themeMode,
    int? stallDays,
  }) =>
      Profile(
        dailyCapacityMin: dailyCapacityMin ?? this.dailyCapacityMin,
        weekdayCapacity: weekdayCapacity ?? this.weekdayCapacity,
        mode: mode ?? this.mode,
        weights: weights ?? this.weights,
        bufferRatio: bufferRatio ?? this.bufferRatio,
        maxBatchMin: maxBatchMin ?? this.maxBatchMin,
        calibration: calibration ?? this.calibration,
        onboardingDone: onboardingDone ?? this.onboardingDone,
        modelConsent: modelConsent ?? this.modelConsent,
        apiBase: identical(apiBase, _unset) ? this.apiBase : apiBase as String?,
        apiModel:
            identical(apiModel, _unset) ? this.apiModel : apiModel as String?,
        lastSettledDate: identical(lastSettledDate, _unset)
            ? this.lastSettledDate
            : lastSettledDate as String?,
        themeMode: themeMode ?? this.themeMode,
        stallDays: stallDays ?? this.stallDays,
      );
}

Map<String, int> _decodeIntMap(String? value) {
  if (value == null || value.isEmpty) return {};
  final decoded = jsonDecode(value);
  if (decoded is! Map) return {};
  return decoded.map((key, value) => MapEntry('$key', (value as num).toInt()));
}

Map<String, double> _decodeDoubleMap(String? value) {
  if (value == null || value.isEmpty)
    return const {'t': .35, 'i': .4, 'c': .25};
  final decoded = jsonDecode(value);
  if (decoded is! Map) return const {'t': .35, 'i': .4, 'c': .25};
  return decoded
      .map((key, value) => MapEntry('$key', (value as num).toDouble()));
}

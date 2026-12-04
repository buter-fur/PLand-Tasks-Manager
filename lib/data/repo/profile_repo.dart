import 'dart:convert';

import '../db.dart';
import '../models/profile.dart';

class ProfileRepo {
  final AppDatabase database;

  const ProfileRepo(this.database);

  Profile get() {
    final rows = database.db.select('SELECT * FROM profile WHERE id=1');
    if (rows.isEmpty) {
      database.db.execute('INSERT INTO profile(id) VALUES(1)');
      return const Profile();
    }
    return Profile.fromMap(Map<String, Object?>.from(rows.first));
  }

  void save(Profile profile) => database.db.execute(
        '''UPDATE profile SET daily_capacity_min=?,weekday_json=?,mode=?,weights_json=?,
          buffer_ratio=?,max_batch_min=?,calibration=?,onboarding_done=?,model_consent=?,
          api_base=?,api_model=?,last_settled_date=?,theme_mode=?,stall_days=? WHERE id=1''',
        [
          profile.dailyCapacityMin,
          _json(profile.weekdayCapacity),
          profile.mode,
          _json(profile.weights),
          profile.bufferRatio,
          profile.maxBatchMin,
          profile.calibration,
          profile.onboardingDone ? 1 : 0,
          profile.modelConsent ? 1 : 0,
          profile.apiBase,
          profile.apiModel,
          profile.lastSettledDate,
          profile.themeMode,
          profile.stallDays,
        ],
      );

  String _json(Object value) {
    const encoder = JsonEncoder();
    return encoder.convert(value);
  }
}

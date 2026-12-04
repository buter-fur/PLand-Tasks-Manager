String dateKey(DateTime value) {
  final year = value.year.toString().padLeft(4, '0');
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// PLand 的业务日从本地 04:00 开始。
DateTime businessDay(DateTime now) => now.subtract(const Duration(hours: 4));

String todayKey(DateTime now) => dateKey(businessDay(now));

/// A deadline in the current pre-04:00 business day is not overdue yet.
bool isOverdueAt04(int dueAt, DateTime now) {
  if (dueAt >= now.millisecondsSinceEpoch) return false;
  final due = DateTime.fromMillisecondsSinceEpoch(dueAt);
  if (now.hour < 4 && todayKey(due) == todayKey(now)) return false;
  return true;
}

DateTime dateFromKey(String key, {int hour = 12}) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
  if (match == null) throw FormatException('日期格式应为 yyyy-MM-dd：$key');
  final value = DateTime(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
    hour,
  );
  if (dateKey(value) != key) throw FormatException('无效日期：$key');
  return value;
}

String addDaysToKey(String key, int days) =>
    dateKey(dateFromKey(key).add(Duration(days: days)));

String nextDateKey(String key) => addDaysToKey(key, 1);

String formatMinute(int minutes) {
  if (minutes < 60) return '$minutes 分钟';
  final hours = minutes / 60;
  return '${hours.toStringAsFixed(hours.truncateToDouble() == hours ? 0 : 1)} 小时';
}

String formatDue(DateTime value) =>
    '${value.month} 月 ${value.day} 日 ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

DateTime endOfDay(DateTime value) =>
    DateTime(value.year, value.month, value.day, 23, 59);

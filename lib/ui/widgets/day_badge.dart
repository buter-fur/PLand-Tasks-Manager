import 'package:flutter/material.dart';

import '../theme.dart';

import '../../core/clock.dart';

class DayBadge extends StatelessWidget {
  final int dueAt;
  final DateTime now;
  final bool overdue;

  DayBadge({
    super.key,
    required this.dueAt,
    required this.now,
    this.overdue = false,
  });

  @override
  Widget build(BuildContext context) {
    final due = DateTime.fromMillisecondsSinceEpoch(dueAt);
    final dueDayKey = todayKey(due);
    final nowDayKey = todayKey(now);
    final rawDays = ((dueAt - now.millisecondsSinceEpoch) / 86400000).ceil();
    final days = rawDays < 1 ? 1 : rawDays;
    final isOverdue = overdue || dueAt < now.millisecondsSinceEpoch;

    final String label;
    final Color background;
    final Color foreground;
    if (isOverdue) {
      label = '已逾期';
      background = Pc.danger;
      foreground = Colors.white;
    } else if (dueDayKey == nowDayKey) {
      label = '今天到期';
      background = Pc.dangerSoft;
      foreground = Pc.danger;
    } else if (days <= 2) {
      label = '剩 $days 天';
      background = Pc.dangerSoft;
      foreground = Pc.danger;
    } else if (days <= 7) {
      label = '剩 $days 天';
      background = Pc.amberSoft;
      foreground = Pc.amber;
    } else {
      label = '剩 $days 天';
      background = Pc.soft;
      foreground = Pc.muted;
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          color: foreground,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
    );
  }
}

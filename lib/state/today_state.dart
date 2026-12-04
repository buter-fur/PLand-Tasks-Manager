import 'package:flutter/foundation.dart';

import '../algo/planner.dart';
import '../core/clock.dart';
import '../data/models/batch.dart';
import 'app_state.dart';

class TodayState extends ChangeNotifier {
  final AppState app;
  PlanResult plan = PlanResult(
    cards: const [],
    scoredTasks: const [],
    overload: false,
    overloadMinutes: 0,
    capacityMinutes: 180,
    totalMinutes: 0,
    explanations: const [],
    hasMultipleDueToday: false,
  );

  TodayState(this.app) {
    app.addListener(_sync);
    _sync(notify: false);
  }

  void _sync({bool notify = true}) {
    plan = app.computePlan();
    if (notify) notifyListeners();
  }

  List<Batch> batchesForCard(String taskId) {
    final key = todayKey(app.clock());
    final list = app.batches
        .where((batch) =>
            batch.taskId == taskId &&
            ((batch.status == BatchStatus.today ||
                    batch.status == BatchStatus.done) &&
                (batch.status == BatchStatus.today ||
                    batch.plannedDate == key) ||
                ((batch.status == BatchStatus.pending ||
                        batch.status == BatchStatus.deferred) &&
                    batch.plannedDate == key)))
        .toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    return list;
  }

  int get doneTodayMin {
    final key = todayKey(app.clock());
    var total = 0;
    for (final batch in app.batches) {
      if (batch.status != BatchStatus.done || batch.doneAt == null) continue;
      final doneDate =
          todayKey(DateTime.fromMillisecondsSinceEpoch(batch.doneAt!));
      if (doneDate != key) continue;
      final items = app.checks[batch.id] ?? const [];
      final ratio = items.isEmpty
          ? 1.0
          : items.where((item) => item.checked).length / items.length;
      total += (batch.estMin * ratio).round();
    }
    return total;
  }

  List<ScoredTask> get moreCapacity {
    final included = plan.cards.map((card) => card.taskId).toSet();
    return plan.scoredTasks
        .where((item) => item.schedulable && !included.contains(item.task.id))
        .take(3)
        .toList(growable: false);
  }

  @override
  void dispose() {
    app.removeListener(_sync);
    super.dispose();
  }
}

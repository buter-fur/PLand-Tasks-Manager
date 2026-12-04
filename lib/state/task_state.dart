import 'package:flutter/foundation.dart';

import '../data/models/task.dart';
import 'app_state.dart';

class TaskGroup {
  final String label;
  final List<Task> tasks;

  const TaskGroup(this.label, this.tasks);
}

class TaskState extends ChangeNotifier {
  final AppState app;

  TaskState(this.app) {
    app.addListener(notifyListeners);
  }

  List<TaskGroup> get groups {
    final scores = {
      for (final item in app.computePlan().scoredTasks)
        item.task.id: item.score.score,
    };
    List<Task> sorted(Iterable<Task> source) {
      final list = source.toList();
      list.sort((a, b) {
        final byScore = (scores[b.id] ?? -1).compareTo(scores[a.id] ?? -1);
        if (byScore != 0) return byScore;
        final byDue = a.dueAt.compareTo(b.dueAt);
        return byDue != 0 ? byDue : a.id.compareTo(b.id);
      });
      return list;
    }

    return [
      TaskGroup(
          '进行中',
          sorted(tasks.where((task) =>
              task.status == TaskStatus.active ||
              task.status == TaskStatus.degraded))),
      TaskGroup('逾期',
          sorted(tasks.where((task) => task.status == TaskStatus.overdue))),
      TaskGroup(
          '待排',
          sorted(tasks.where((task) =>
              task.status == TaskStatus.unscheduled ||
              task.status == TaskStatus.draft))),
      TaskGroup(
          '已完成',
          sorted(tasks.where((task) =>
              task.status == TaskStatus.done ||
              task.status == TaskStatus.abandoned))),
    ];
  }

  List<Task> get tasks => app.tasks;

  @override
  void dispose() {
    app.removeListener(notifyListeners);
    super.dispose();
  }
}

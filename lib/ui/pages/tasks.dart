import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme.dart';

import '../../core/clock.dart';
import '../../data/models/task.dart';
import '../../state/app_state.dart';
import '../../state/task_state.dart';
import '../widgets/day_badge.dart';
import '../widgets/empty_state.dart';
import 'task_detail.dart';

class TasksPage extends StatelessWidget {
  final VoidCallback? onCreateTask;

  TasksPage({super.key, this.onCreateTask});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final state = context.watch<TaskState>();
    final groups = state.groups
        .where((group) => group.tasks.isNotEmpty)
        .toList(growable: false);
    final total = state.tasks.length;

    return Scaffold(
      backgroundColor: Pc.bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 720;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                wide ? 32 : 18,
                wide ? 34 : 24,
                wide ? 32 : 18,
                96,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 860),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Text(
                              '任务',
                              style: TextStyle(
                                color: Pc.ink,
                                fontSize: wide ? 32 : 26,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                                letterSpacing: -.5,
                              ),
                            ),
                          ),
                          Text(
                            '共 $total 项',
                            style: TextStyle(
                              color: Pc.muted,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 24),
                      if (total == 0)
                        Padding(
                          padding: EdgeInsets.only(top: 36),
                          child: EmptyState(
                            icon: Icons.checklist_rounded,
                            title: '还没有任务',
                            message: '点击右下角“新建任务”，先写下一件明确的小事。',
                          ),
                        )
                      else
                        ...groups.map(
                          (group) => Padding(
                            padding: EdgeInsets.only(bottom: 24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: EdgeInsets.only(
                                      left: 2, bottom: 10),
                                  child: Text(
                                    '${group.label} · ${group.tasks.length}',
                                    style: TextStyle(
                                      color: Pc.muted,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: .3,
                                    ),
                                  ),
                                ),
                                ...group.tasks.map(
                                  (task) => Padding(
                                    padding: EdgeInsets.only(bottom: 10),
                                    child: _taskCard(context, app, task),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _taskCard(BuildContext context, AppState app, Task task) {
    final progress = app.progressOf(task);
    final percent = (progress.value * 100).round();
    final now = app.clock();
    final isOverdue = task.status == TaskStatus.overdue;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Pc.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Pc.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openTask(context, task.id),
        child: Padding(
          padding: EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Pc.ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  DayBadge(
                    dueAt: task.dueAt,
                    now: now,
                    overdue: isOverdue,
                  ),
                ],
              ),
              SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progress.value,
                        minHeight: 7,
                        backgroundColor: Pc.soft,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Pc.brand,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  SizedBox(
                    width: 42,
                    child: Text(
                      '$percent%',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: Pc.brand,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 11),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _dueText(task),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isOverdue
                            ? Pc.danger
                            : Pc.muted,
                        fontSize: 12,
                        height: 1.45,
                        fontWeight:
                            isOverdue ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (task.taskCarry >= 2) ...[
                    SizedBox(width: 8),
                    Container(
                      padding: EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: Pc.soft,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Pc.sage),
                      ),
                      child: Text(
                        '需要协商',
                        style: TextStyle(
                          color: Pc.brand,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _dueText(Task task) {
    final due = formatDue(DateTime.fromMillisecondsSinceEpoch(task.dueAt));
    switch (task.status) {
      case TaskStatus.draft:
        return '草稿 · 截止 $due';
      case TaskStatus.unscheduled:
        return '待排 · 截止 $due';
      case TaskStatus.overdue:
        return '已逾期 · 截止 $due';
      case TaskStatus.degraded:
        return '已掉队 · 截止 $due';
      case TaskStatus.done:
        return '已完成 · 截止 $due';
      case TaskStatus.abandoned:
        return '已放弃 · 原截止 $due';
      default:
        return '截止 $due';
    }
  }

  void _openTask(BuildContext context, String taskId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TaskDetailPage(taskId: taskId),
      ),
    );
  }
}

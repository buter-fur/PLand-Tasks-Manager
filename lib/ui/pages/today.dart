import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme.dart';

import '../../algo/planner.dart';
import '../../core/clock.dart';
import '../../data/models/batch.dart';
import '../../data/models/task.dart';
import '../../state/app_state.dart';
import '../../state/today_state.dart';
import '../widgets/empty_state.dart';
import '../widgets/task_card.dart';
import 'task_detail.dart';

class TodayPage extends StatefulWidget {
  TodayPage({super.key});

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final today = context.watch<TodayState>();
    final plan = today.plan;
    final notice = app.notice;
    final moreCapacity = today.moreCapacity;
    Task? degradedTask;
    if (notice != null && notice.isNotEmpty) {
      for (final task in app.tasks) {
        if (task.status == TaskStatus.degraded) {
          degradedTask = task;
          break;
        }
      }
    }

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
                28,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 860),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _header(app, plan, today.doneTodayMin, wide),
                      if (notice != null && notice.isNotEmpty) ...[
                        SizedBox(height: 18),
                        _MessageBanner(
                          icon: Icons.speaker_notes_outlined,
                          message: notice,
                          backgroundColor: Pc.soft,
                          foregroundColor: Pc.ink,
                          actionLabel:
                              degradedTask == null ? null : '去协商',
                          onAction: degradedTask == null
                              ? null
                              : () => _openTask(degradedTask!.id),
                          onClose: app.clearNotice,
                        ),
                      ],
                      if (plan.overload) ...[
                        SizedBox(height: 14),
                        _MessageBanner(
                          icon: Icons.balance_rounded,
                          message:
                              '这周整体超载约 ${_hours(plan.overloadMinutes)} 小时，建议砍一个。',
                          backgroundColor: Pc.soft,
                          foregroundColor: Pc.brand,
                        ),
                      ],
                      if (plan.hasMultipleDueToday) ...[
                        SizedBox(height: 14),
                        _MessageBanner(
                          icon: Icons.priority_high_rounded,
                          message: '今天有多个任务同时到期，先完成这一批，不必一次全做完。',
                          backgroundColor: Pc.dangerSoft,
                          foregroundColor: Pc.danger,
                        ),
                      ],
                      SizedBox(height: 22),
                      if (plan.cards.isEmpty)
                        EmptyState(
                          icon: Icons.done_all_rounded,
                          title: '今天没有必须做的事。',
                          message: '把今天留一点空白，或去任务页看看下一步。',
                        )
                      else
                        ...plan.cards.map(
                          (card) => Padding(
                            padding: EdgeInsets.only(bottom: 14),
                            child: _planCard(app, today, card),
                          ),
                        ),
                      SizedBox(height: 6),
                      Card(
                        margin: EdgeInsets.zero,
                        elevation: 0,
                        color: Pc.surface,
                        surfaceTintColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: BorderSide(color: Pc.line),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ExpansionTile(
                          title: Text(
                            '还有余力',
                            style: TextStyle(
                              color: Pc.ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            moreCapacity.isEmpty
                                ? '当前没有额外可排任务'
                                : '${moreCapacity.length} 项仅计分，未占用今日配额',
                            style: TextStyle(
                              color: Pc.muted,
                              fontSize: 12,
                            ),
                          ),
                          iconColor: Pc.brand,
                          collapsedIconColor: Pc.brand,
                          children: [
                            if (moreCapacity.isEmpty)
                              Padding(
                                padding: EdgeInsets.fromLTRB(16, 0, 16, 18),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '完成今天的批次后，可以安心停下。',
                                    style: TextStyle(
                                      color: Pc.muted,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              )
                            else
                              ...moreCapacity.map(
                                (item) => ListTile(
                                  title: Text(
                                    item.task.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Pc.ink,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '剩余 ${item.score.R.round()} 分钟 · 评分 ${item.score.score.toStringAsFixed(1)}',
                                    style: TextStyle(
                                      color: Pc.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                  trailing: Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 18,
                                    color: Pc.brand,
                                  ),
                                  onTap: () => _openTask(item.task.id),
                                ),
                              ),
                          ],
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

  Widget _header(AppState app, PlanResult plan, int doneMin, bool wide) {
    final now = app.clock();
    final capacity = plan.capacityMinutes.round();
    final ratio = plan.capacityMinutes <= 0
        ? 0.0
        : (plan.totalMinutes / plan.capacityMinutes).clamp(0.0, 1.0).toDouble();
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${now.month} 月 ${now.day} 日 · 星期${weekdays[now.weekday - 1]}',
          style: TextStyle(
            color: Pc.muted,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: .4,
          ),
        ),
        SizedBox(height: 8),
        Text(
          '今天做这些就够了',
          style: TextStyle(
            color: Pc.ink,
            fontSize: wide ? 36 : 26,
            fontWeight: FontWeight.w800,
            height: 1.2,
            letterSpacing: -.8,
          ),
        ),
        SizedBox(height: 10),
        Text(
          '已完成 $doneMin 分钟',
          style: TextStyle(
            color: Pc.brand,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );

    final capacityCard = Container(
      padding: EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Pc.soft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Pc.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '今日可投入 $capacity 分钟',
            style: TextStyle(
              color: Pc.ink,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: 13),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: Pc.sage,
              valueColor:
                  AlwaysStoppedAnimation<Color>(Pc.brand),
            ),
          ),
          SizedBox(height: 8),
          Text(
            '已安排 ${plan.totalMinutes} 分钟',
            style: TextStyle(
              color: Pc.ink,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: title),
          SizedBox(width: 28),
          SizedBox(width: 270, child: capacityCard),
        ],
      );
    }
    final compact = Container(
      padding: EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Pc.soft,
        borderRadius: BorderRadius.circular(PcRadius.tile),
        border: Border.all(color: Pc.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.timelapse_rounded, size: 17, color: Pc.brand),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '今天可投入 ' + capacity.toString() + ' 分钟',
                  style: TextStyle(
                    color: Pc.ink,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '已排 ' + plan.totalMinutes.toString(),
                style: TextStyle(
                  color: Pc.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              backgroundColor: Pc.sage,
              valueColor: AlwaysStoppedAnimation<Color>(Pc.brand),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        SizedBox(height: 16),
        compact,
      ],
    );
  }

  Widget _planCard(AppState app, TodayState today, PlanCard card) {
    final task = app.taskById(card.taskId);
    if (task == null) return SizedBox.shrink();
    final stageNames = <String, String>{
      for (final stage in app.taskRepo.stages(task.id)) stage.id: stage.name,
    };
    return TaskCard(
      card: card,
      task: task,
      batches: _batchesForCard(app, today, task.id),
      stageNames: stageNames,
      clock: app.clock,
      onOpen: () => _openTask(task.id),
      onToggleBatch: (batch) => app.completeBatch(
        batch.id,
        done: batch.status != BatchStatus.done,
      ),
    );
  }

  List<Batch> _batchesForCard(AppState app, TodayState today, String taskId) {
    final batches = today.batchesForCard(taskId).toList();
    final included = batches.map((batch) => batch.id).toSet();
    final key = todayKey(app.clock());
    for (final batch in app.batches) {
      if (batch.taskId != taskId ||
          batch.status != BatchStatus.done ||
          included.contains(batch.id)) {
        continue;
      }
      final completedToday = batch.doneAt != null &&
          todayKey(DateTime.fromMillisecondsSinceEpoch(batch.doneAt!)) == key;
      if (batch.plannedDate == key || completedToday) batches.add(batch);
    }
    batches.sort((a, b) => a.seq.compareTo(b.seq));
    return batches;
  }

  void _openTask(String taskId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TaskDetailPage(taskId: taskId),
      ),
    );
  }

  String _hours(double minutes) {
    final hours = minutes / 60;
    final whole = hours.roundToDouble();
    return hours == whole ? hours.toStringAsFixed(0) : hours.toStringAsFixed(1);
  }
}

class _MessageBanner extends StatelessWidget {
  final IconData icon;
  final String message;
  final Color backgroundColor;
  final Color foregroundColor;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onClose;

  _MessageBanner({
    required this.icon,
    required this.message,
    required this.backgroundColor,
    required this.foregroundColor,
    this.actionLabel,
    this.onAction,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(icon, size: 20, color: foregroundColor),
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: foregroundColor,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.5,
              ),
            ),
          ),
          if (onAction != null && actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(foregroundColor: foregroundColor),
              child: Text(actionLabel!),
            ),
          if (onClose != null)
            IconButton(
              onPressed: onClose,
              tooltip: '关闭提示',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close_rounded, size: 19, color: foregroundColor),
            ),
        ],
      ),
    );
  }
}

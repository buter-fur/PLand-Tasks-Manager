import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../algo/planner.dart';
import '../../core/clock.dart';
import '../../data/models/batch.dart';
import '../../data/models/stage.dart';
import '../../data/models/task.dart';
import '../../state/app_state.dart';
import '../widgets/negotiate_sheet.dart';
import 'task_edit.dart';

class TaskDetailPage extends StatefulWidget {
  const TaskDetailPage({super.key, required this.taskId});

  final String taskId;

  @override
  State<TaskDetailPage> createState() => _TaskDetailPageState();
}

class _TaskDetailPageState extends State<TaskDetailPage> {
  String _statusLabel(String status) {
    switch (status) {
      case TaskStatus.draft:
        return '草稿';
      case TaskStatus.unscheduled:
        return '待排';
      case TaskStatus.active:
        return '进行中';
      case TaskStatus.overdue:
        return '已逾期';
      case TaskStatus.degraded:
        return '需协商';
      case TaskStatus.done:
        return '已完成';
      case TaskStatus.abandoned:
        return '已放弃';
      default:
        return status;
    }
  }

  String _planExplanation(Task task, PlanResult plan) {
    PlanCard? card;
    ScoredTask? scored;
    for (final item in plan.cards) {
      if (item.taskId == task.id) {
        card = item;
        break;
      }
    }
    if (card != null) {
      final int days =
          ((card.dueAt - DateTime.now().millisecondsSinceEpoch) / 86400000)
              .ceil();
      final String hours = (task.estMin / 60) % 1 == 0
          ? (task.estMin ~/ 60).toString()
          : (task.estMin / 60).toStringAsFixed(1);
      final String when = card.dueToday
          ? '今天到期'
          : (days <= 0 ? '已经到期' : '还剩 ' + days.toString() + ' 天');
      return when +
          '，总共要做 ' +
          hours +
          ' 小时，重要度 ' +
          task.importance.toString() +
          '、复杂度 ' +
          task.complexity.toString() +
          '，今天先排 ' +
          card.minutes.toString() +
          ' 分钟。';
    }
    for (final item in plan.scoredTasks) {
      if (item.task.id == task.id) {
        scored = item;
        break;
      }
    }
    if (scored?.holdReason != null) {
      return '未进今日：${scored!.holdReason}';
    }
    final prefix = '${task.title}：';
    for (final explanation in plan.explanations) {
      if (explanation.startsWith(prefix)) return explanation;
    }
    if (scored != null) {
      return '未进今日：今日批次上限、任务名额或产能限制，暂不新增批次。';
    }
    switch (task.status) {
      case TaskStatus.done:
        return '未进今日：任务已完成。';
      case TaskStatus.abandoned:
        return '未进今日：任务已放弃。';
      case TaskStatus.overdue:
        return '未进今日：任务已逾期，可在协商处理或编辑中调整截止时间。';
      case TaskStatus.degraded:
        return '未进今日：任务需要协商处理后再安排。';
      case TaskStatus.draft:
      case TaskStatus.unscheduled:
        return '未进今日：任务尚未进入活动状态。';
      default:
        return '未进今日：当前状态不参与今日计划。';
    }
  }

  Future<void> _addCheck(AppState app, Batch batch) async {
    final controller = TextEditingController();
    final label = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('批次 ${batch.seq} · 添加检查项'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(
            labelText: '检查项内容',
            hintText: '例如：核对数据来源',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              controller.text.trim(),
            ),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (label == null || label.isEmpty || !mounted) return;
    app.addCheck(batch.id, label);
  }

  void _openNegotiation(Task task) {
    final app = context.read<AppState>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => Provider.value(
        value: app,
        child: NegotiateSheet(taskId: task.id),
      ),
    );
  }

  List<Widget> _batchSections(
    AppState app,
    Task task,
    List<Stage> stages,
    List<Batch> batches,
  ) {
    Widget batchCard(Batch batch) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _BatchCard(
            app: app,
            batch: batch,
            checks: app.checks[batch.id] ?? const <BatchCheck>[],
            onAddCheck: () => _addCheck(app, batch),
          ),
        );

    if (stages.isEmpty) {
      return [
        Text('批次列表', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (batches.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('暂无批次'),
            ),
          )
        else
          ...batches.map(batchCard),
      ];
    }

    final result = <Widget>[
      Text('阶段时间线', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
    ];
    final assignedBatchIds = <String>{};
    for (final stage in stages) {
      final stageBatches = batches
          .where((batch) => batch.stageId == stage.id)
          .toList(growable: false);
      assignedBatchIds.addAll(stageBatches.map((batch) => batch.id));
      result.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              initiallyExpanded: true,
              leading: CircleAvatar(child: Text('${stage.seq}')),
              title: Text(stage.name),
              subtitle: Text(
                '${formatMinute(stage.estMin)} · ${stageBatches.length} 批'
                '${stage.dueAt == null ? '' : ' · ${_formatStageDue(stage.dueAt!)}'}',
              ),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              children: [
                if (stageBatches.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('本阶段暂无批次'),
                  )
                else
                  ...stageBatches.map(batchCard),
              ],
            ),
          ),
        ),
      );
    }
    final ungrouped = batches
        .where((batch) => !assignedBatchIds.contains(batch.id))
        .toList(growable: false);
    if (ungrouped.isNotEmpty) {
      result.addAll([
        Text('未分阶段批次', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        ...ungrouped.map(batchCard),
      ]);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final task = app.taskById(widget.taskId);
    if (task == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('任务详情')),
        body: const Center(child: Text('任务不存在或已删除')),
      );
    }

    final progress = app.progressOf(task);
    final plan = app.computePlan();
    final stages = app.taskRepo.stages(task.id);
    final batches = app.batches
        .where((batch) => batch.taskId == task.id)
        .toList(growable: false)
      ..sort((a, b) => a.seq.compareTo(b.seq));
    final needsNegotiation =
        task.taskCarry >= 2 || task.status == TaskStatus.degraded;

    return Scaffold(
      appBar: AppBar(
        title: const Text('任务详情'),
        actions: [
          IconButton(
            tooltip: '编辑',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (routeContext) => TaskEditPage(task: task),
                ),
              );
            },
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          task.title,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Chip(label: Text(_statusLabel(task.status))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '截止：${formatDue(DateTime.fromMillisecondsSinceEpoch(task.dueAt))}',
                  ),
                  const SizedBox(height: 4),
                  Text('预估总时长：${formatMinute(task.estMin)}（${task.estMin} 分钟）'),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(value: progress.value, minHeight: 8),
                  const SizedBox(height: 8),
                  Text(
                    '进度 ${(progress.value * 100).round()}% · '
                    '${progress.doneMin}/${progress.estMin} 分钟',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (needsNegotiation)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '做不完了。砍掉一部分，还是往后挪？',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onErrorContainer,
                          ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: () => _openNegotiation(task),
                      child: const Text('协商处理'),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 14),
          if (task.detail?.trim().isNotEmpty ?? false)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('任务内容', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 8),
                    Text(task.detail!.trim()),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('安排解释', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Text(_planExplanation(task, plan)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ..._batchSections(app, task, stages, batches),
          const SizedBox(height: 14),
          if (task.note?.trim().isNotEmpty ?? false)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('备注', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 8),
                    Text(task.note!.trim()),
                  ],
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _bottomAction(app, batches),
    );
  }

  Widget _bottomAction(AppState app, List<Batch> batches) {
    Batch? next;
    for (final Batch batch in batches) {
      if (batch.status == BatchStatus.frozen) continue;
      if (batch.status == BatchStatus.done) continue;
      next = batch;
      break;
    }
    final bool enabled = next != null;
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: SizedBox(
        height: 50,
        child: FilledButton.icon(
          onPressed:
              enabled ? () => app.completeBatch(next!.id, done: true) : null,
          icon: Icon(
            enabled ? Icons.check_circle_outline : Icons.done_all_rounded,
            size: 19,
          ),
          label: Text(
            enabled
                ? '完成这一批 · ' + next!.estMin.toString() + ' 分钟'
                : '这个任务没有待做的批次了',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

/// 阶段里程碑：文档写了「第 5 周交初稿」这类时间时显示在这里。
String _formatStageDue(int epochMs) {
  final local = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return '${local.month} 月 ${local.day} 日前';
}

class _BatchCard extends StatelessWidget {
  const _BatchCard({
    required this.app,
    required this.batch,
    required this.checks,
    required this.onAddCheck,
  });

  final AppState app;
  final Batch batch;
  final List<BatchCheck> checks;
  final VoidCallback onAddCheck;

  String _statusLabel(String status) {
    switch (status) {
      case BatchStatus.pending:
        return '待安排';
      case BatchStatus.today:
        return '今日';
      case BatchStatus.done:
        return '已完成';
      case BatchStatus.deferred:
        return '已顺延';
      case BatchStatus.skipped:
        return '已跳过';
      case BatchStatus.frozen:
        return '已冻结';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDone = batch.status == BatchStatus.done;
    final task = app.taskById(batch.taskId);
    final disabled = batch.status == BatchStatus.frozen ||
        task?.status == TaskStatus.degraded ||
        task?.status == TaskStatus.abandoned ||
        (task?.status == TaskStatus.done && !isDone);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '批次 ${batch.seq} · ${formatMinute(batch.estMin)}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Text(_statusLabel(batch.status)),
              ],
            ),
            if (checks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('暂无检查项'),
              )
            else
              ...checks.map(
                (check) => CheckboxListTile(
                  value: check.checked,
                  onChanged: disabled
                      ? null
                      : (checked) {
                          if (checked != null) app.toggleCheck(check, checked);
                        },
                  title: Text(check.label),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                Tooltip(
                  message: isDone ? '撤销完成并清空本批勾选' : '全勾并完成这一批',
                  child: OutlinedButton(
                    onPressed: disabled
                        ? null
                        : () => app.completeBatch(
                              batch.id,
                              done: !isDone,
                            ),
                    child: Text(
                      isDone
                          ? '撤销完成'
                          : checks.isEmpty
                              ? '完成'
                              : '全勾并完成',
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: disabled || isDone ? null : onAddCheck,
                  icon: const Icon(Icons.add),
                  label: const Text('添加检查项'),
                ),
              ],
            ),
            Row(
              children: [
                const Expanded(child: Text('手动锁定')),
                Switch(
                  value: batch.locked,
                  onChanged: (locked) => app.setBatchLocked(batch.id, locked),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

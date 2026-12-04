import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/clock.dart';
import '../../data/models/task.dart';
import '../../state/app_state.dart';

class NegotiateSheet extends StatefulWidget {
  const NegotiateSheet({super.key, required this.taskId});

  final String taskId;

  @override
  State<NegotiateSheet> createState() => _NegotiateSheetState();
}

enum _NegotiateAction { cutScope, lowerStandard, postpone, abandon }

class _NegotiateSheetState extends State<NegotiateSheet> {
  _NegotiateAction _action = _NegotiateAction.cutScope;
  double _scopeFactor = 0.7;
  DateTime? _newDue;

  String _formatDateTime(DateTime value) {
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '${value.year}-$month-$day $hour:$minute';
  }

  DateTime _defaultNewDue(Task task, DateTime now) {
    final oldDue = DateTime.fromMillisecondsSinceEpoch(task.dueAt);
    final base = oldDue.isAfter(now)
        ? oldDue.add(const Duration(days: 1))
        : now.add(const Duration(days: 1));
    return endOfDay(base);
  }

  int _newEst(Task task, int doneMin) {
    final lowerBound = doneMin.clamp(0, task.estMin).toInt();
    return (task.estMin * _scopeFactor)
        .round()
        .clamp(lowerBound, task.estMin)
        .toInt();
  }

  int _newCap(int oldCap) {
    final reduced = (oldCap * 0.7).round();
    if (reduced < 10) return 10;
    if (reduced > oldCap) return oldCap;
    return reduced;
  }

  Future<void> _pickNewDue(AppState app, Task task) async {
    final now = app.clock();
    final current = _newDue ?? _defaultNewDue(task, now);
    final firstDate = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: firstDate,
      lastDate: current.add(const Duration(days: 3650)),
      helpText: '选择新截止日期',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _newDue = DateTime(picked.year, picked.month, picked.day, 23, 59);
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _execute(AppState app, Task task) async {
    switch (_action) {
      case _NegotiateAction.cutScope:
        app.negotiateCutScope(widget.taskId, _scopeFactor);
      case _NegotiateAction.lowerStandard:
        app.negotiateLowerStandard(widget.taskId);
      case _NegotiateAction.postpone:
        final oldDue = DateTime.fromMillisecondsSinceEpoch(task.dueAt);
        final newDue = _newDue ?? _defaultNewDue(task, app.clock());
        if (!newDue.isAfter(oldDue)) {
          _showError('新截止日期需晚于原截止日期');
          return;
        }
        if (!newDue.isAfter(app.clock())) {
          _showError('新截止日期需晚于当前时间');
          return;
        }
        app.negotiatePostpone(widget.taskId, newDue);
      case _NegotiateAction.abandon:
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('确认放弃任务？'),
            content: Text('“${task.title}”将标记为已放弃，已有批次和记录保留。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onError,
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('确认放弃'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
        app.abandonTask(widget.taskId);
    }
    if (mounted) Navigator.of(context).pop();
  }

  Widget _buildPreview(
    AppState app,
    Task task,
    int newEst,
    int oldCap,
    int newCap,
    DateTime newDue,
  ) {
    switch (_action) {
      case _NegotiateAction.cutScope:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('总时长 ${task.estMin} 分钟 → $newEst 分钟'),
            const SizedBox(height: 4),
            Text('保留 ${(_scopeFactor * 100).round()}%，已完成部分不会删除。'),
            Slider(
              value: _scopeFactor,
              min: 0.3,
              max: 0.9,
              divisions: 6,
              label: '保留 ${(_scopeFactor * 100).round()}%',
              onChanged: (value) => setState(() => _scopeFactor = value),
            ),
          ],
        );
      case _NegotiateAction.lowerStandard:
        return Text(
          '总时长保持 ${task.estMin} 分钟；单批上限 $oldCap 分钟 → $newCap 分钟。',
        );
      case _NegotiateAction.postpone:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '截止 ${_formatDateTime(DateTime.fromMillisecondsSinceEpoch(task.dueAt))}\n'
              '→ ${_formatDateTime(newDue)}',
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _pickNewDue(app, task),
              icon: const Icon(Icons.event_outlined),
              label: const Text('选择新日期'),
            ),
          ],
        );
      case _NegotiateAction.abandon:
        return Text('状态改为已放弃；总时长 ${task.estMin} 分钟不变，记录保留。');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final task = app.taskById(widget.taskId);
    if (task == null) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('任务不存在或已删除'),
        ),
      );
    }

    final doneMin = app.progressOf(task).doneMin;
    final newEst = _newEst(task, doneMin);
    final oldCap = app.batchCapFor(task);
    final newCap = _newCap(oldCap);
    final newDue = _newDue ?? _defaultNewDue(task, app.clock());
    final actionLabel = switch (_action) {
      _NegotiateAction.cutScope => '确认砍范围',
      _NegotiateAction.lowerStandard => '确认降标准',
      _NegotiateAction.postpone => '确认延后',
      _NegotiateAction.abandon => '放弃任务',
    };

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('协商处理', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(task.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            RadioListTile<_NegotiateAction>(
              value: _NegotiateAction.cutScope,
              groupValue: _action,
              onChanged: (value) => setState(() => _action = value!),
              title: const Text('砍范围'),
              subtitle: const Text('保留原任务的 30%–90%'),
              contentPadding: EdgeInsets.zero,
              dense: true,
            ),
            RadioListTile<_NegotiateAction>(
              value: _NegotiateAction.lowerStandard,
              groupValue: _action,
              onChanged: (value) => setState(() => _action = value!),
              title: const Text('降标准'),
              subtitle: const Text('总时长不变，缩短单批上限'),
              contentPadding: EdgeInsets.zero,
              dense: true,
            ),
            RadioListTile<_NegotiateAction>(
              value: _NegotiateAction.postpone,
              groupValue: _action,
              onChanged: (value) => setState(() => _action = value!),
              title: const Text('延后截止'),
              subtitle: const Text('选择新的截止日期'),
              contentPadding: EdgeInsets.zero,
              dense: true,
            ),
            RadioListTile<_NegotiateAction>(
              value: _NegotiateAction.abandon,
              groupValue: _action,
              onChanged: (value) => setState(() => _action = value!),
              title: const Text('放弃'),
              subtitle: const Text('停止安排，保留已有记录'),
              contentPadding: EdgeInsets.zero,
              dense: true,
            ),
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('影响预览', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 8),
                    _buildPreview(
                      app,
                      task,
                      newEst,
                      oldCap,
                      newCap,
                      newDue,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: _action == _NegotiateAction.abandon
                    ? FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                        foregroundColor: Theme.of(context).colorScheme.onError,
                      )
                    : null,
                onPressed: () => _execute(app, task),
                child: Text(actionLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

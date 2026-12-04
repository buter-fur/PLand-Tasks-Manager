import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/clock.dart';
import '../../data/db.dart';
import '../../data/models/task.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/pc_slider.dart';
import '../widgets/soft_slider.dart';

class TaskEditPage extends StatefulWidget {
  const TaskEditPage({super.key, this.task});

  final Task? task;

  @override
  State<TaskEditPage> createState() => _TaskEditPageState();
}

class _TaskEditPageState extends State<TaskEditPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _estController;
  late final TextEditingController _detailController;
  late final TextEditingController _noteController;
  late final TextEditingController _batchCapController;
  late DateTime _dueAt;
  late int _importance;
  late int _complexity;
  DateTime? _earliestStartAt;
  String? _modeOverride;
  double? _bufferOverride;
  late bool _aiAssist;
  late bool _isCollab;
  bool _usedAppClock = false;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _titleController = TextEditingController(text: task?.title ?? '');
    _estController = TextEditingController(
      text: task == null ? '' : '${task.estMin}',
    );
    _detailController = TextEditingController(text: task?.detail ?? '');
    _noteController = TextEditingController(text: task?.note ?? '');
    _batchCapController = TextEditingController(
      text: task?.batchCapOverride?.toString() ?? '',
    );
    _dueAt = task == null
        ? endOfDay(DateTime.now().add(const Duration(days: 3)))
        : DateTime.fromMillisecondsSinceEpoch(task.dueAt);
    _importance = task?.importance ?? 3;
    _complexity = task?.complexity ?? 3;
    _earliestStartAt = task?.earliestStartAt == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(task!.earliestStartAt!);
    _modeOverride = task?.modeOverride;
    _bufferOverride = task?.bufferOverride;
    _aiAssist = task?.aiAssist ?? false;
    _isCollab = task?.isCollab ?? false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_usedAppClock) return;
    _usedAppClock = true;
    if (widget.task == null) {
      _dueAt = endOfDay(
        context.read<AppState>().clock().add(const Duration(days: 3)),
      );
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _estController.dispose();
    _detailController.dispose();
    _noteController.dispose();
    _batchCapController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime value) {
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '${value.year}-$month-$day';
  }

  String _formatTime(DateTime value) {
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  DateTime _lastPickerDate(DateTime value) {
    final usualLastDate = DateTime.now().add(const Duration(days: 3650));
    return value.isAfter(usualLastDate)
        ? value.add(const Duration(days: 3650))
        : usualLastDate;
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueAt,
      firstDate: DateTime(1900),
      lastDate: _lastPickerDate(_dueAt),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dueAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _dueAt.hour,
        _dueAt.minute,
      );
    });
  }

  Future<void> _pickDueTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dueAt),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dueAt = DateTime(
        _dueAt.year,
        _dueAt.month,
        _dueAt.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _pickEarliestDate() async {
    final current = _earliestStartAt ?? context.read<AppState>().clock();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1900),
      lastDate: _lastPickerDate(current),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _earliestStartAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _earliestStartAt?.hour ?? 9,
        _earliestStartAt?.minute ?? 0,
      );
    });
  }

  Future<void> _pickEarliestTime() async {
    final current = _earliestStartAt ?? context.read<AppState>().clock();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _earliestStartAt = DateTime(
        current.year,
        current.month,
        current.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  String? _validateTitle(String? value) {
    final title = value?.trim() ?? '';
    if (title.isEmpty) return '请输入任务名称';
    if (title.length > 40) return '任务名称不能超过 40 字';
    return null;
  }

  String? _validateEst(String? value) {
    final minutes = int.tryParse(value?.trim() ?? '');
    if (minutes == null || minutes <= 0) return '请输入大于 0 的整数分钟';
    return null;
  }

  String? _validateBatchCap(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final minutes = int.tryParse(text);
    if (minutes == null || minutes < 10 || minutes > 120) {
      return '留空，或输入 10–120 的整数分钟';
    }
    return null;
  }

  String? _nullableText(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final app = context.read<AppState>();
    final now = app.clock().millisecondsSinceEpoch;
    final title = _titleController.text.trim();
    final estMin = int.parse(_estController.text.trim());
    final detail = _nullableText(_detailController);
    final note = _nullableText(_noteController);
    final capText = _batchCapController.text.trim();
    final batchCap = capText.isEmpty ? null : int.parse(capText);
    final earliestStartAt = _earliestStartAt?.millisecondsSinceEpoch;
    final existing = widget.task;

    final value = existing == null
        ? Task(
            id: newId('task'),
            title: title,
            detail: detail,
            note: note,
            dueAt: _dueAt.millisecondsSinceEpoch,
            importance: _importance,
            complexity: _complexity,
            estMin: estMin,
            aiAssist: _aiAssist,
            earliestStartAt: earliestStartAt,
            isCollab: _isCollab,
            modeOverride: _modeOverride,
            bufferOverride: _bufferOverride,
            batchCapOverride: batchCap,
            createdAt: now,
            updatedAt: now,
          )
        : existing.copyWith(
            title: title,
            detail: detail,
            note: note,
            dueAt: _dueAt.millisecondsSinceEpoch,
            importance: _importance,
            complexity: _complexity,
            estMin: estMin,
            aiAssist: _aiAssist,
            earliestStartAt: earliestStartAt,
            isCollab: _isCollab,
            modeOverride: _modeOverride,
            bufferOverride: _bufferOverride,
            batchCapOverride: batchCap,
            updatedAt: now,
          );

    try {
      app.saveTask(value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('任务保存失败，请检查输入后重试。')),
        );
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _confirmDelete() async {
    final task = widget.task;
    if (task == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除任务？'),
        content: Text('将删除“${task.title}”及其阶段、批次和检查项，且无法撤销。'),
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
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    context.read<AppState>().deleteTask(task.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final profileBuffer = app.profile.bufferRatio.clamp(0.0, 0.8).toDouble();
    final buffer =
        (_bufferOverride ?? profileBuffer).clamp(0.0, 0.8).toDouble();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.task == null ? '新建任务' : '编辑任务'),
        actions: [
          if (widget.task != null)
            IconButton(
              tooltip: '删除任务',
              onPressed: _confirmDelete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextFormField(
              controller: _titleController,
              maxLength: 40,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: '任务名称',
                hintText: '最多 40 字',
                border: OutlineInputBorder(),
              ),
              validator: _validateTitle,
            ),
            const SizedBox(height: 12),
            Text('截止时间', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _pickDueDate,
                  icon: const Icon(Icons.event_outlined),
                  label: Text(_formatDate(_dueAt)),
                ),
                OutlinedButton.icon(
                  onPressed: _pickDueTime,
                  icon: const Icon(Icons.schedule_outlined),
                  label: Text(_formatTime(_dueAt)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _estController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '预估总时长',
                suffixText: '分钟',
                border: OutlineInputBorder(),
              ),
              validator: _validateEst,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final minutes in const [30, 60, 120, 240, 480])
                  ActionChip(
                    label: Text(minutes == 30 ? '0.5h' : '${minutes ~/ 60}h'),
                    onPressed: () {
                      _estController.text = '$minutes';
                      _formKey.currentState?.validate();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SoftSlider(
              label: '重要度',
              value: _importance,
              labels: const {
                1: '可缓缓',
                2: '不太急',
                3: '正常',
                4: '比较重要',
                5: '必须做好',
              },
              onChanged: (value) => setState(() => _importance = value),
            ),
            SoftSlider(
              label: '复杂度',
              value: _complexity,
              labels: const {
                1: '顺手',
                2: '稍费脑',
                3: '要查资料',
                4: '要动手做',
                5: '从零开始',
              },
              onChanged: (value) => setState(() => _complexity = value),
            ),
            TextFormField(
              controller: _detailController,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: '任务内容',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 16),
              title: const Text('高级设置'),
              subtitle: const Text('7 项可选设置'),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '最早开始时间',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    TextButton(
                      onPressed: _earliestStartAt == null
                          ? null
                          : () => setState(() => _earliestStartAt = null),
                      child: const Text('清除'),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _pickEarliestDate,
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text(
                        _earliestStartAt == null
                            ? '设置开始日期'
                            : _formatDate(_earliestStartAt!),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _pickEarliestTime,
                      icon: const Icon(Icons.schedule_outlined),
                      label: Text(
                        _earliestStartAt == null
                            ? '设置开始时间'
                            : _formatTime(_earliestStartAt!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _batchCapController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: '单批上限覆盖',
                    hintText: '留空则跟随设置',
                    suffixText: '分钟',
                    border: const OutlineInputBorder(),
                    suffixIcon: _batchCapController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '清除单批上限覆盖',
                            onPressed: () => setState(
                              () => _batchCapController.clear(),
                            ),
                            icon: const Icon(Icons.clear),
                          ),
                  ),
                  validator: _validateBatchCap,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '缓冲覆盖',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Text(
                      (buffer * 100).round().toString() + '%',
                      style: TextStyle(
                        color: Pc.brand,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      onPressed: _bufferOverride == null
                          ? null
                          : () => setState(() => _bufferOverride = null),
                      child: const Text('清除'),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                PcSlider(
                  value: buffer,
                  min: 0,
                  max: 0.8,
                  divisions: 16,
                  semanticLabel: (buffer * 100).round().toString() + '%',
                  onChanged: (value) => setState(() => _bufferOverride = value),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _bufferOverride == null
                        ? '现在跟随全局设置，拖一下就只对这个任务生效。'
                        : '范围 0–80%，清除后回到全局设置。',
                    textAlign: TextAlign.left,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 18),
                Divider(height: 1, color: Pc.line),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: _modeOverride,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '模式覆盖',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text('跟随全局设置'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'ddl',
                      child: Text('DDL（截止优先）'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'balanced',
                      child: Text('均匀'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'sprint',
                      child: Text('一鼓作气'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'fragment',
                      child: Text('零敲碎打'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'frontload',
                      child: Text('先冲后拖'),
                    ),
                  ],
                  onChanged: (value) => setState(() => _modeOverride = value),
                ),
                const SizedBox(height: 12),
                Divider(height: 1, color: Pc.line),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('使用 AI 工具'),
                  subtitle: const Text('执行此任务时使用 AI 工具辅助'),
                  value: _aiAssist,
                  onChanged: (value) => setState(() => _aiAssist = value),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _noteController,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: '备注',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Divider(height: 1, color: Pc.line),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('协作任务'),
                  subtitle: const Text('允许在协作快照中包含此任务'),
                  value: _isCollab,
                  onChanged: (value) => setState(() => _isCollab = value),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(widget.task == null ? '创建任务' : '保存修改'),
            ),
          ],
        ),
      ),
    );
  }
}

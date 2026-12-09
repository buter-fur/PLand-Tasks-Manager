import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ai/availability.dart';
import '../../ai/client.dart';
import '../../ai/extractor.dart';
import '../../ai/parser.dart';
import '../../data/models/profile.dart';
import '../../state/app_state.dart';
import 'settings.dart';

class ImportPage extends StatefulWidget {
  const ImportPage({super.key, this.onOpenSettings, this.onImported});

  final VoidCallback? onOpenSettings;
  final VoidCallback? onImported;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  final TextEditingController _pasteController = TextEditingController();
  final AiInputExtractor _extractor = const AiInputExtractor();
  final AiClient _keyClient = AiClient();
  final AiClient _requestClient = AiClient();
  late final AiImportService _importService =
      AiImportService(client: _requestClient);

  ExtractedInput? _selectedInput;
  List<_DraftItem> _drafts = <_DraftItem>[];
  bool? _hasApiKey;
  bool? _online;
  bool _picking = false;
  bool _loading = false;
  bool _writing = false;
  String? _loadingNote;
  String? _errorText;
  String? _statusText;
  int _keyReadRevision = 0;
  String _lastPasteText = '';

  bool get _busy => _picking || _loading || _writing;
  int get _selectedCount => _drafts.where((item) => item.selected).length;
  int get _missingDueCount =>
      _drafts.where((item) => item.selected && item.dueAt == null).length;
  bool get _hasInput =>
      _pasteController.text.trim().isNotEmpty ||
      (_selectedInput?.text.trim().isNotEmpty ?? false) ||
      (_selectedInput?.imageBytes?.isNotEmpty ?? false);

  @override
  void initState() {
    super.initState();
    _pasteController.addListener(_onPasteChanged);
    _loadKeyPresence();
    _refreshNetworkStatus();
  }

  Future<void> _refreshNetworkStatus() async {
    final online = await hasNetworkConnection();
    if (!mounted) return;
    setState(() => _online = online);
  }

  @override
  void dispose() {
    _pasteController.removeListener(_onPasteChanged);
    _pasteController.dispose();
    _keyClient.close();
    _requestClient.close();
    super.dispose();
  }

  void _onPasteChanged() {
    if (!mounted) return;
    final text = _pasteController.text;
    if (text == _lastPasteText) return;
    _lastPasteText = text;
    setState(() {
      if (_drafts.isNotEmpty) _drafts = <_DraftItem>[];
      _statusText = null;
    });
  }

  Future<void> _loadKeyPresence() async {
    final revision = ++_keyReadRevision;
    try {
      final key = await _keyClient.readApiKey();
      if (!mounted || revision != _keyReadRevision) return;
      setState(() => _hasApiKey = key != null);
    } on AiClientException catch (error) {
      if (!mounted || revision != _keyReadRevision) return;
      setState(() {
        _hasApiKey = false;
        _errorText = error.message;
      });
    } catch (_) {
      if (!mounted || revision != _keyReadRevision) return;
      setState(() {
        _hasApiKey = false;
        _errorText = '无法读取 API Key 的安全存储状态，请到设置中检查。';
      });
    }
  }

  String? _configurationIssue(Profile profile) {
    if (_online == false) {
      return '当前处于离线状态，AI 导入不可用。手动新建等离线功能不受影响。';
    }
    if (!profile.modelConsent) {
      return '尚未授权发送作业文本。请到「设置 → 模型配置」明确勾选授权。';
    }
    if ((profile.apiBase?.trim().isEmpty ?? true) ||
        (profile.apiModel?.trim().isEmpty ?? true)) {
      return 'API Base 或模型名称未填写，请先到设置中补全。';
    }
    if (_hasApiKey == null) return '正在检查 API Key 配置…';
    if (_hasApiKey == false) return 'API Key 未配置，请先到设置中安全保存。';
    return null;
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _errorText = message;
      _statusText = null;
    });
  }

  Future<void> _openSettings() async {
    if (widget.onOpenSettings != null) {
      widget.onOpenSettings!();
    } else {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
      );
    }
    if (mounted) await _loadKeyPresence();
  }

  Future<void> _pickFile() async {
    if (_busy) return;
    setState(() {
      _picking = true;
      _errorText = null;
      _statusText = null;
    });
    try {
      final input = await _extractor.pickAndExtract();
      if (input == null || !mounted) return;
      setState(() {
        _selectedInput = input;
        _drafts = <_DraftItem>[];
        _statusText = '文件已在本地读取，请确认内容后生成草稿。';
      });
    } on AiExtractionException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('文件读取失败，请重新选择文本、图片、PDF 或 DOCX 文件。');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _clearSelectedFile() {
    if (_busy) return;
    setState(() {
      _selectedInput = null;
      _drafts = <_DraftItem>[];
      _statusText = null;
      _errorText = null;
    });
  }

  String _combinedText() {
    final pasted = _extractor.fromPaste(_pasteController.text).text.trim();
    final extracted = _selectedInput?.text.trim() ?? '';
    final combined = <String>[
      if (pasted.isNotEmpty) pasted,
      if (extracted.isNotEmpty) '以下来自所选文件：\n$extracted',
    ].join('\n\n');
    if (combined.isEmpty && (_selectedInput?.imageBytes?.isNotEmpty ?? false)) {
      return '请从所选图片中提取明确要求的任务，不要猜测缺失的截止日期。';
    }
    return _extractor.fromPaste(combined).text;
  }

  Future<void> _generateDrafts(Profile profile) async {
    if (_busy || !_hasInput || _configurationIssue(profile) != null) return;
    final online = await hasNetworkConnection(apiBase: profile.apiBase);
    if (!mounted) return;
    if (!online) {
      setState(() => _online = false);
      _showError('当前处于离线状态，AI 导入不可用。手动新建和今日计划仍可离线使用。');
      return;
    }
    setState(() => _online = true);
    final input = _selectedInput;
    setState(() {
      _loading = true;
      _loadingNote = '正在识别';
      _errorText = null;
      _statusText = null;
      _drafts = <_DraftItem>[];
    });
    try {
      final result = await _importService.importDrafts(
        apiBase: profile.apiBase!,
        model: profile.apiModel!,
        text: _combinedText(),
        imageBytes: input?.imageBytes,
        imageMimeType: input?.mimeType,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() => _loadingNote = progress.label);
        },
      );
      if (!mounted) return;
      setState(() {
        _drafts = result.drafts
            .map((draft) => _DraftItem(draft: draft, dueAt: draft.dueAt))
            .toList(growable: false);
        _statusText = _statusFor(result);
      });
    } on AiClientException catch (error) {
      _showError('${error.message} 尚未写入任何任务。');
    } on AiImportException catch (error) {
      _showError('${error.message}。尚未写入任何任务。');
    } catch (_) {
      _showError('生成失败，请检查网络、接口配置或输入内容后重试。尚未写入任何任务。');
    } finally {
      if (mounted) setState(() {
        _loading = false;
        _loadingNote = null;
      });
    }
  }

  String _statusFor(AiImportResult result) {
    if (result.drafts.isEmpty) {
      return '没有识别到明确任务，请补充作业要求后重试，或改用手动新建。';
    }
    final parts = <String>[];
    if (result.segments > 1) {
      parts.add('已逐段识别 ${result.segments} 段');
    }
    parts.add('生成 ${result.drafts.length} 条草稿');
    final buffer = StringBuffer('${parts.join('，')}。请逐项核对；此时尚未写入任务。');
    final missing = result.drafts.where((draft) => draft.dueAt == null).length;
    if (missing > 0) {
      buffer.write('还有 $missing 条没在文档里找到截止时间，可统一设置或逐条选择。');
    } else {
      final due = result.drafts.first.dueAt!;
      final shared = result.drafts.every((draft) => draft.dueAt == due);
      if (shared) {
        buffer.write('整份文档的截止时间是 ${_formatMonthDay(due)}，全部按这个时间填好。');
      }
    }
    if (result.partial) {
      buffer.write('有 ${result.failedSegments} 段没能识别，可再试一次或手动补充。');
    }
    return buffer.toString();
  }

  Future<void> _pickDueAt(_DraftItem item) async {
    if (_busy || !item.selected) return;
    final picked = await _pickDateTime(existing: item.dueAt);
    if (picked == null || !mounted) return;
    setState(() {
      item.dueAt = picked;
      _errorText = null;
    });
  }

  /// 文档里只写了一个截止日期时，一键套用到所有还没有时间的草稿。
  Future<void> _pickUnifiedDue() async {
    if (_busy) return;
    final targets = _drafts
        .where((item) => item.selected && item.dueAt == null)
        .toList(growable: false);
    if (targets.isEmpty) return;
    final picked = await _pickDateTime(existing: null);
    if (picked == null || !mounted) return;
    setState(() {
      for (final item in targets) {
        item.dueAt = picked;
      }
      _errorText = null;
    });
  }

  Future<DateTime?> _pickDateTime({required DateTime? existing}) async {
    final now = DateTime.now();
    final local = existing?.toLocal();
    final firstDate = DateTime(2000);
    final lastDate = DateTime(2100, 12, 31);
    final proposedDate = local ?? now.add(const Duration(days: 1));
    final initialDate =
        proposedDate.isBefore(firstDate) || proposedDate.isAfter(lastDate)
            ? now
            : proposedDate;
    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: '选择截止日期',
      confirmText: '下一步',
      cancelText: '取消',
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: local == null
          ? const TimeOfDay(hour: 23, minute: 59)
          : TimeOfDay.fromDateTime(local),
      helpText: '选择截止时间',
      confirmText: '确定',
      cancelText: '取消',
    );
    if (time == null || !mounted) return null;
    return DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
  }

  Future<void> _writeSelected() async {
    if (_writing || _loading || _selectedCount == 0 || _missingDueCount > 0)
      return;
    final app = context.read<AppState>();
    final selected =
        _drafts.where((item) => item.selected).toList(growable: false);
    setState(() {
      _writing = true;
      _errorText = null;
      _statusText = null;
    });
    var imported = 0;
    try {
      for (final item in selected) {
        app.importAiDraft(item.draft, dueAt: item.dueAt!);
        item.selected = false;
        imported++;
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorText = imported == 0
              ? '任务写入失败，请重试。'
              : '已写入 $imported 条，其余条目尚未写入。已保留未写入的勾选项，请检查后重试。';
        });
      }
      return;
    } finally {
      if (mounted) setState(() => _writing = false);
    }

    if (!mounted) return;
    if (widget.onImported != null) {
      widget.onImported!();
    } else {
      Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
    }
  }

  String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI 导入作业')),
      body: Consumer<AppState>(
        builder: (context, app, _) {
          final profile = app.profile;
          final configurationIssue = _configurationIssue(profile);
          final canGenerate = !_busy && _hasInput && configurationIssue == null;
          return SafeArea(
            top: false,
            child: Column(
              children: <Widget>[
                if (_loading) const LinearProgressIndicator(minHeight: 3),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: <Widget>[
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Text(
                                '粘贴文本，或选择 TXT、MD、PDF、DOCX、PNG、JPG 文件。PDF/DOCX 仅在本地抽取文本。',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _pasteController,
                                enabled: !_busy,
                                minLines: 4,
                                maxLines: 7,
                                maxLength: AiInputExtractor.maxTextLength,
                                decoration: const InputDecoration(
                                  labelText: '粘贴作业说明',
                                  hintText: '可粘贴课程通知、作业要求或截止说明',
                                  alignLabelWithHint: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 14),
                              OutlinedButton.icon(
                                onPressed: _busy ? null : _pickFile,
                                icon: const Icon(Icons.attach_file),
                                label:
                                    Text(_picking ? '正在读取文件…' : '选择文件并在本地提取'),
                              ),
                              if (_selectedInput != null) ...<Widget>[
                                const SizedBox(height: 12),
                                _FilePreview(
                                  input: _selectedInput!,
                                  onRemove: _busy ? null : _clearSelectedFile,
                                ),
                              ],
                              const SizedBox(height: 18),
                              if (configurationIssue != null) ...<Widget>[
                                Card(
                                  elevation: 0,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        14, 14, 14, 6),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: <Widget>[
                                        Text(configurationIssue),
                                        const SizedBox(height: 2),
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: TextButton.icon(
                                            onPressed:
                                                _busy ? null : _openSettings,
                                            icon: const Icon(
                                                Icons.settings_outlined),
                                            label: const Text('去设置'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                              if (_errorText != null) ...<Widget>[
                                _InlineMessage(
                                    message: _errorText!, isError: true),
                                const SizedBox(height: 14),
                              ],
                              if (_statusText != null) ...<Widget>[
                                _InlineMessage(
                                    message: _statusText!, isError: false),
                                const SizedBox(height: 14),
                              ],
                              FilledButton.icon(
                                onPressed: canGenerate
                                    ? () => _generateDrafts(profile)
                                    : null,
                                icon: _loading
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(Icons.auto_awesome_outlined),
                                label: Text(
                                  _loading
                                      ? '${_loadingNote ?? '正在识别'}…'
                                      : '生成草稿预览',
                                ),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(50),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _loading
                                    ? '长文档会一段一段连续识别，别关页面。'
                                    : '生成只产生预览，不会自动入库。截止时间按原文填，没写就留空。',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              if (_drafts.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 24),
                                Text(
                                  '草稿预览（${_drafts.length} 条）',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 4),
                                const Text('每条默认选中，可排除不需要的条目。请核对所有模型生成内容。'),
                                const SizedBox(height: 12),
                                for (var index = 0;
                                    index < _drafts.length;
                                    index++)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: _DraftCard(
                                      item: _drafts[index],
                                      index: index,
                                      enabled: !_busy,
                                      onSelectedChanged: (value) =>
                                          setState(() {
                                        _drafts[index].selected =
                                            value ?? false;
                                        _errorText = null;
                                      }),
                                      onPickDue: () =>
                                          _pickDueAt(_drafts[index]),
                                      formatDateTime: _formatDateTime,
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_drafts.isNotEmpty)
                  Material(
                    elevation: 8,
                    color: Theme.of(context).colorScheme.surface,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              if (_missingDueCount > 0)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: <Widget>[
                                      Expanded(
                                        child: Text(
                                          '还有 $_missingDueCount 条没填截止时间，填完才能写入。',
                                          style: TextStyle(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .error),
                                        ),
                                      ),
                                      if (_missingDueCount > 1)
                                        TextButton(
                                          onPressed:
                                              _busy ? null : _pickUnifiedDue,
                                          child: Text(
                                              '统一设置（$_missingDueCount 条）'),
                                        ),
                                    ],
                                  ),
                                ),
                              FilledButton.icon(
                                onPressed: !_busy &&
                                        _selectedCount > 0 &&
                                        _missingDueCount == 0
                                    ? _writeSelected
                                    : null,
                                icon: _writing
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(
                                        Icons.playlist_add_check_outlined),
                                label: Text(
                                  _writing
                                      ? '正在逐条写入…'
                                      : '写入选中的 $_selectedCount 条',
                                ),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(50),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FilePreview extends StatelessWidget {
  final ExtractedInput input;
  final VoidCallback? onRemove;

  const _FilePreview({required this.input, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final isImage = input.imageBytes != null;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(isImage
                    ? Icons.image_outlined
                    : Icons.description_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    input.fileName ?? '已选文件',
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  onPressed: onRemove,
                  icon: const Icon(Icons.close),
                  tooltip: '移除文件',
                ),
              ],
            ),
            const Divider(),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: SingleChildScrollView(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    isImage
                        ? '图片已读取。主动生成时，图片会发送到你配置的接口。'
                        : input.text.isEmpty
                            ? '文件中没有可预览的文本。'
                            : input.text,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatMonthDay(DateTime value) {
  final local = value.toLocal();
  return '${local.month} 月 ${local.day} 日';
}

class _DraftItem {
  final AiTaskDraft draft;
  bool selected;
  DateTime? dueAt;

  _DraftItem({required this.draft, required this.dueAt}) : selected = true;
}

class _DraftCard extends StatelessWidget {
  final _DraftItem item;
  final int index;
  final bool enabled;
  final ValueChanged<bool?> onSelectedChanged;
  final VoidCallback onPickDue;
  final String Function(DateTime) formatDateTime;

  const _DraftCard({
    required this.item,
    required this.index,
    required this.enabled,
    required this.onSelectedChanged,
    required this.onPickDue,
    required this.formatDateTime,
  });

  @override
  Widget build(BuildContext context) {
    final draft = item.draft;
    final colors = Theme.of(context).colorScheme;
    final stageText = draft.stages.isEmpty
        ? '无阶段拆分'
        : draft.stages
            .map((stage) =>
                '${stage.name} ${(stage.pct * 100).round()}%'
                '${stage.dueAt == null ? '' : '（${_formatMonthDay(stage.dueAt!)}前）'}')
            .join(' → ');
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: item.selected ? colors.primary : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          CheckboxListTile(
            value: item.selected,
            onChanged: enabled ? onSelectedChanged : null,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text('${index + 1}. ${draft.title}'),
            subtitle: Text(item.selected ? '将写入此条' : '已排除此条'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _DraftField(
                    label: '任务说明',
                    value: draft.detail.isEmpty ? '无补充说明' : draft.detail),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        item.dueAt == null
                            ? '截止时间：未识别，必须手动选择'
                            : '截止时间：${formatDateTime(item.dueAt!)}',
                        style: TextStyle(
                          color: item.dueAt == null && item.selected
                              ? colors.error
                              : null,
                          fontWeight: item.dueAt == null && item.selected
                              ? FontWeight.w600
                              : null,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: enabled && item.selected ? onPickDue : null,
                      child: Text(item.dueAt == null ? '选择截止时间' : '修改'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('重要度：${draft.importance}/5　复杂度：${draft.complexity}/5'),
                const SizedBox(height: 6),
                Text('估时区间：${draft.estMinHours}–${draft.estMaxHours} 小时'),
                const SizedBox(height: 6),
                _DraftField(label: '估时依据', value: draft.estBasis),
                const SizedBox(height: 6),
                _DraftField(label: '阶段', value: stageText),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DraftField extends StatelessWidget {
  final String label;
  final String value;

  const _DraftField({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: DefaultTextStyle.of(context).style,
        children: <InlineSpan>[
          TextSpan(
              text: '$label：',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          TextSpan(text: value),
        ],
      ),
    );
  }
}

class _InlineMessage extends StatelessWidget {
  final String message;
  final bool isError;

  const _InlineMessage({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: isError ? colors.errorContainer : colors.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(message),
      ),
    );
  }
}

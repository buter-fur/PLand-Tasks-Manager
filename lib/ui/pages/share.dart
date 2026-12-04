import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/file_io.dart';

import '../../data/models/share.dart';
import '../../data/models/task.dart';
import '../../state/app_state.dart';

class SharePage extends StatefulWidget {
  const SharePage({super.key});

  @override
  State<SharePage> createState() => _SharePageState();
}

class _SharePageState extends State<SharePage> {
  final TextEditingController _groupController = TextEditingController();
  bool _exporting = false;
  bool _importing = false;
  String? _errorText;
  String? _statusText;

  bool get _busy => _exporting || _importing;

  @override
  void dispose() {
    _groupController.dispose();
    super.dispose();
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _errorText = message;
      _statusText = null;
    });
  }

  void _showStatus(String message) {
    if (!mounted) return;
    setState(() {
      _statusText = message;
      _errorText = null;
    });
  }

  String _fileName(String groupName) {
    final sanitized = groupName
        .trim()
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ');
    final shortened =
        sanitized.length > 60 ? sanitized.substring(0, 60).trim() : sanitized;
    return '${shortened.isEmpty ? '小组快照' : shortened}.pland';
  }

  Future<void> _exportShare() async {
    if (_busy) return;
    final app = context.read<AppState>();
    setState(() {
      _exporting = true;
      _errorText = null;
      _statusText = null;
    });
    try {
      final source = app.exportShare(_groupController.text);
      final share = app.lastShare!;
      final bytes = Uint8List.fromList(utf8.encode(source));
      final savedPath = await savePickedFileBytes(
        dialogTitle: '保存 PLand 小组快照',
        fileName: _fileName(share.groupName),
        extension: 'pland',
        bytes: bytes,
      );
      if (savedPath == null) return;
      _showStatus('已保存 ${share.tasks.length} 项协作任务：$savedPath');
    } catch (_) {
      _showError('快照导出失败，请检查存储权限、文件名和可用空间后重试。');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _importShare() async {
    if (_busy) return;
    final app = context.read<AppState>();
    setState(() {
      _importing = true;
      _errorText = null;
      _statusText = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        dialogTitle: '读取 .pland 小组快照',
        type: FileType.custom,
        allowedExtensions: const <String>['pland'],
        allowMultiple: false,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes = await readPickedFileBytes(file);
      final source = utf8.decode(bytes);
      app.importShare(source);
      final share = app.lastShare!;
      _showStatus(
          '已读取「${share.groupName}」：${share.tasks.length} 项协作任务，${share.members.length} 条成员进度。');
    } on FormatException catch (error) {
      _showError(error.message.isEmpty ? '快照格式无效。' : error.message);
    } catch (_) {
      _showError('快照读取失败，请选择完整且受支持的 .pland 文件。');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('小组快照分享')),
      body: Consumer<AppState>(
        builder: (context, app, _) {
          final collaborativeTasks =
              app.tasks.where((task) => task.isCollab).toList(growable: false);
          final share = app.lastShare;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: <Widget>[
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        '把当前协作任务与进度保存为 .pland 文件。文件由你自行传递，不上传，也不进行实时协作同步。',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      if (_errorText != null)
                        _ShareMessage(message: _errorText!, isError: true),
                      if (_statusText != null)
                        _ShareMessage(message: _statusText!, isError: false),
                      Card(
                        elevation: 0,
                        shape: _cardShape(context),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Text('导出快照',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _groupController,
                                enabled: !_busy,
                                maxLength: 60,
                                decoration: const InputDecoration(
                                  labelText: '组名',
                                  hintText: '例如：课程项目小组',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text('当前协作任务数：${collaborativeTasks.length} 项'),
                              if (collaborativeTasks.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.only(top: 8),
                                  child: Text('当前没有协作任务，仍可导出空快照。'),
                                )
                              else ...<Widget>[
                                const SizedBox(height: 12),
                                for (final task in collaborativeTasks)
                                  _TaskProgressRow(task: task, app: app),
                              ],
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: _busy ? null : _exportShare,
                                icon: const Icon(Icons.save_alt_outlined),
                                label:
                                    Text(_exporting ? '正在保存…' : '生成并保存 .pland'),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Card(
                        elevation: 0,
                        shape: _cardShape(context),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Text('导入快照',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 6),
                              const Text(
                                  '只读取并展示文件中的组名、导出时间、协作任务数与成员进度，不覆盖本地任务。'),
                              const SizedBox(height: 16),
                              OutlinedButton.icon(
                                onPressed: _busy ? null : _importShare,
                                icon: const Icon(Icons.file_open_outlined),
                                label:
                                    Text(_importing ? '正在读取…' : '选择并读取 .pland'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (share != null) ...<Widget>[
                        const SizedBox(height: 16),
                        _ShareSnapshot(share: share),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  ShapeBorder _cardShape(BuildContext context) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    );
  }
}

class _TaskProgressRow extends StatelessWidget {
  final Task task;
  final AppState app;

  const _TaskProgressRow({required this.task, required this.app});

  @override
  Widget build(BuildContext context) {
    final progress = app.progressOf(task);
    final value = progress.value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _ProgressRow(
        name: task.title,
        progress: value,
        detail: '${progress.doneMin}/${progress.estMin} 分钟',
      ),
    );
  }
}

class _ShareSnapshot extends StatelessWidget {
  final PlandShare share;

  const _ShareSnapshot({required this.share});

  String _formatExportedAt(int milliseconds) {
    if (milliseconds <= 0) return '未知';
    try {
      final value = DateTime.fromMillisecondsSinceEpoch(milliseconds).toLocal();
      return '${value.year.toString().padLeft(4, '0')}-'
          '${value.month.toString().padLeft(2, '0')}-'
          '${value.day.toString().padLeft(2, '0')} '
          '${value.hour.toString().padLeft(2, '0')}:'
          '${value.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return '无效时间';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('当前快照', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            SelectableText('组名：${share.groupName}'),
            const SizedBox(height: 6),
            Text('导出时间：${_formatExportedAt(share.exportedAt)}'),
            const SizedBox(height: 6),
            Text('协作任务：${share.tasks.length} 项　成员进度：${share.members.length} 条'),
            const SizedBox(height: 16),
            if (share.members.isEmpty)
              const Text('快照中没有成员进度。')
            else
              for (final member in share.members)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ProgressRow(
                    name: member.name,
                    progress: member.progress,
                    detail: '${member.doneMin}/${member.estMin} 分钟',
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _ProgressRow extends StatelessWidget {
  final String name;
  final double progress;
  final String detail;

  const _ProgressRow({
    required this.name,
    required this.progress,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 12),
            Text('${(progress * 100).round()}% · $detail'),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: progress, minHeight: 6),
      ],
    );
  }
}

class _ShareMessage extends StatelessWidget {
  final String message;
  final bool isError;

  const _ShareMessage({required this.message, required this.isError});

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

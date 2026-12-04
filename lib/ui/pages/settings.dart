import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ai/client.dart';
import '../../ai/personalize.dart';
import '../../core/file_io.dart';
import '../../data/models/question.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/hover_lift.dart';
import 'onboarding.dart';
import 'settings_detail.dart';
import 'share.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final AiClient _aiClient = AiClient();
  bool _backupBusy = false;
  bool _recalibrating = false;
  String? _notice;

  @override
  void dispose() {
    _aiClient.close();
    super.dispose();
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openShare() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => SharePage()),
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => SettingsDetailPage()),
    );
  }

  Future<void> _exportBackup() async {
    if (_backupBusy) return;
    final AppState app = context.read<AppState>();
    setState(() => _backupBusy = true);
    try {
      final String source = app.exportBackup();
      final DateTime now = app.clock();
      final String date = now.year.toString().padLeft(4, '0') +
          '-' +
          now.month.toString().padLeft(2, '0') +
          '-' +
          now.day.toString().padLeft(2, '0');
      final String? path = await savePickedFileBytes(
        dialogTitle: '保存 PLand 备份',
        fileName: 'pland-backup-' + date + '.json',
        extension: 'json',
        bytes: Uint8List.fromList(utf8.encode(source)),
      );
      if (path == null) return;
      _say('备份已保存到你选择的位置。');
    } catch (_) {
      _say('备份没存下来，换一个位置再试一次。');
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _importBackup() async {
    if (_backupBusy) return;
    final AppState app = context.read<AppState>();
    setState(() => _backupBusy = true);
    try {
      final FilePickerResult? result = await FilePicker.platform.pickFiles(
        dialogTitle: '选择 PLand 备份',
        type: FileType.custom,
        allowedExtensions: <String>['json'],
        allowMultiple: false,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final Uint8List? bytes = await readPickedFileBytes(result.files.single);
      if (bytes == null) return;
      if (!mounted) return;
      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: Text('用这份备份替换现在的数据？'),
          content: Text(
            '现在的任务、批次和设置都会被备份里的内容替换，替换后不能撤回。如果还不确定，先导出一份当前的备份。',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text('再想想'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text('确认替换'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      app.importBackup(utf8.decode(bytes));
      _say('数据已恢复。');
    } on FormatException {
      _say('这个文件不是 PLand 的备份。');
    } catch (_) {
      _say('读取失败，确认文件完整后再试。');
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _recalibrate() async {
    if (_recalibrating) return;
    final AppState app = context.read<AppState>();
    final bool ready = PcQuestionPersonalizer(_aiClient).ready(app.profile);

    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text('重新校准一次'),
        content: Text(
          ready
              ? '会重新问 7 道节奏题。题目会按你已有的任务重新生成，答完只更新计划参数，不生成人格标签。'
              : '会重新问 7 道节奏题，答完只更新计划参数。想按你现在的任务重新出题，可以先去「设置」里填好模型接口。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('开始'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;

    setState(() => _recalibrating = true);
    List<PcQuestion>? custom;
    if (ready) {
      try {
        custom = await PcQuestionPersonalizer(_aiClient).generate(
          profile: app.profile,
          tasks: app.tasks,
        );
      } catch (_) {
        custom = null;
      }
    }
    if (!mounted) return;
    setState(() => _recalibrating = false);
    if (ready && custom == null) {
      _say('这次没能按你的任务出题，先用标准题目。');
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => OnboardingPage(
          questions: custom,
          onCompleted: () => Navigator.of(routeContext).pop(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('我的')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  StaggerIn(index: 0, child: _ShareCard(onTap: _openShare)),
                  SizedBox(height: 12),
                  StaggerIn(
                    index: 1,
                    child: _BackupCard(
                      busy: _backupBusy,
                      onExport: _exportBackup,
                      onImport: _importBackup,
                    ),
                  ),
                  SizedBox(height: 12),
                  StaggerIn(
                    index: 2,
                    child: _RecalibrateCard(
                      busy: _recalibrating,
                      onTap: _recalibrate,
                    ),
                  ),
                  SizedBox(height: 12),
                  StaggerIn(
                    index: 3,
                    child: _SettingsEntryCard(onTap: _openSettings),
                  ),
                  if (_notice != null) ...<Widget>[
                    SizedBox(height: 12),
                    Text(
                      _notice!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  _SectionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.tooltip,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final String tooltip;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget body = Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 14, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Pc.soft,
              borderRadius: BorderRadius.circular(PcRadius.tile),
            ),
            child: Icon(icon, size: 20, color: Pc.brand),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                SizedBox(height: 4),
                Text(description, style: Theme.of(context).textTheme.bodySmall),
                if (trailing != null) ...<Widget>[
                  SizedBox(height: 12),
                  trailing!,
                ],
              ],
            ),
          ),
          if (onTap != null)
            Padding(
              padding: EdgeInsets.only(left: 6, top: 2),
              child: Icon(Icons.chevron_right_rounded,
                  size: 20, color: Pc.muted),
            ),
        ],
      ),
    );

    final Widget card = Card(
      child: onTap == null
          ? body
          : InkWell(
              borderRadius: BorderRadius.circular(PcRadius.card),
              onTap: onTap,
              child: body,
            ),
    );

    return Tooltip(
      message: tooltip,
      child: HoverLift(enabled: onTap != null, child: card),
    );
  }
}

class _ShareCard extends StatelessWidget {
  _ShareCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Icons.groups_2_outlined,
      title: '小组协作',
      description: '把任务拆给同学，导出一个文件发过去；他们各自推进，再把进度导回来。不做实时同步。',
      tooltip: '适合小组作业：你分好工，导出一个 .pland 文件发到群里，同学各自完成后导回来汇总。',
      onTap: onTap,
    );
  }
}

class _BackupCard extends StatelessWidget {
  _BackupCard({
    required this.busy,
    required this.onExport,
    required this.onImport,
  });

  final bool busy;
  final VoidCallback onExport;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Icons.inventory_2_outlined,
      title: '备份与恢复',
      description: '整套数据导出一个文件；换设备、重装前先导出，需要时再导回来。不包含 API Key。',
      tooltip: '备份是一个 JSON 文件，包含全部任务与设置。导入会用文件内容替换当前数据，替换后无法撤回。',
      trailing: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: <Widget>[
          Tooltip(
            message: '把全部任务与设置导出成一个 JSON 文件',
            child: OutlinedButton.icon(
              onPressed: busy ? null : onExport,
              icon: Icon(Icons.arrow_downward_rounded, size: 17),
              label: Text('导出'),
            ),
          ),
          Tooltip(
            message: '从备份文件恢复；会替换当前全部数据',
            child: OutlinedButton.icon(
              onPressed: busy ? null : onImport,
              icon: Icon(Icons.arrow_upward_rounded, size: 17),
              label: Text('导入'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecalibrateCard extends StatelessWidget {
  _RecalibrateCard({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Icons.tune_rounded,
      title: '重新校准',
      description: '节奏变了就重做一遍。有历史任务时，题目会按你手头的任务重新生成，不再是通用 7 题。',
      tooltip: '重新校准只更新计划参数（提前量、单批时长、缓冲、权重），不会改动已有任务。',
      trailing: Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: busy ? null : onTap,
          icon: busy
              ? SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Icon(Icons.refresh_rounded, size: 18),
          label: Text(busy ? '正在出题…' : '开始重新校准'),
        ),
      ),
    );
  }
}

class _SettingsEntryCard extends StatelessWidget {
  _SettingsEntryCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Icons.settings_outlined,
      title: '设置',
      description: '每日产能、单批上限、缓冲、默认模式、模型接口、版本信息。',
      tooltip: '计划节奏、模型接口、隐私说明和版本号都在这里。',
      onTap: onTap,
    );
  }
}

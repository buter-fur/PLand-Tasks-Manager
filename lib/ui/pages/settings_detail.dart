import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ai/client.dart';
import '../../data/models/profile.dart';
import '../../state/app_state.dart';
import '../theme.dart';

class SettingsDetailPage extends StatefulWidget {
  SettingsDetailPage({super.key});

  @override
  State<SettingsDetailPage> createState() => _SettingsDetailPageState();
}

class _SettingsDetailPageState extends State<SettingsDetailPage> {
  static List<int> _capacityChoices = <int>[
    30, 60, 90, 120, 180, 240, 300, 360, 420, 480, 600,
  ];
  static List<int> _capChoices = <int>[15, 20, 25, 30, 45, 60, 90, 120];
  static List<int> _bufferChoices = <int>[0, 10, 15, 20, 25, 30, 35, 40, 50];
  static Map<String, String> _modeLabels = <String, String>{
    'ddl': '临近截止，集中推进',
    'balanced': '在可用时间里，均匀推进',
    'sprint': '用较长的一整段时间做完',
    'fragment': '拆成很多短时段，穿插做完',
    'frontload': '先把前段进度做出来',
  };

  final TextEditingController _apiBase = TextEditingController();
  final TextEditingController _apiModel = TextEditingController();
  final TextEditingController _apiKey = TextEditingController();
  final AiClient _aiClient = AiClient();

  bool _ready = false;
  bool? _hasKey;
  bool _keyBusy = false;
  int _versionTaps = 0;
  bool _devMode = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    final Profile profile = context.read<AppState>().profile;
    _apiBase.text = profile.apiBase ?? '';
    _apiModel.text = profile.apiModel ?? '';
    _ready = true;
    _loadKey();
  }

  @override
  void dispose() {
    _apiBase.dispose();
    _apiModel.dispose();
    _apiKey.dispose();
    _aiClient.close();
    super.dispose();
  }

  Future<void> _loadKey() async {
    try {
      final String? key = await _aiClient.readApiKey();
      if (!mounted) return;
      setState(() => _hasKey = key != null);
    } catch (_) {
      if (!mounted) return;
      setState(() => _hasKey = false);
    }
  }

  void _save(Profile profile) {
    try {
      context.read<AppState>().saveProfile(profile);
    } catch (_) {
      _toast('设置没保存下来，再试一次。');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveKey() async {
    final String value = _apiKey.text.trim();
    if (value.isEmpty || _keyBusy) return;
    setState(() => _keyBusy = true);
    try {
      await _aiClient.saveApiKey(value);
      if (!mounted) return;
      _apiKey.clear();
      setState(() => _hasKey = true);
      _toast('API Key 已存到系统安全存储。');
    } catch (_) {
      _toast('Key 没存进去，检查一下系统的安全存储。');
    } finally {
      if (mounted) setState(() => _keyBusy = false);
    }
  }

  Future<void> _clearKey() async {
    if (_keyBusy) return;
    setState(() => _keyBusy = true);
    try {
      await _aiClient.clearApiKey();
      if (!mounted) return;
      setState(() => _hasKey = false);
      _toast('已清除本机保存的 Key。');
    } catch (_) {
      _toast('清除失败，再试一次。');
    } finally {
      if (mounted) setState(() => _keyBusy = false);
    }
  }

  void _tapVersion() {
    _versionTaps++;
    if (_versionTaps >= 10 && !_devMode) {
      setState(() => _devMode = true);
      _toast('开发者选项已打开。');
      return;
    }
    final int left = 10 - _versionTaps;
    if (left > 0 && left <= 3) {
      _toast('再点 ' + left.toString() + ' 次打开开发者选项。');
    }
  }

  Future<void> _loadDemo(int day) async {
    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text('加载第 ' + day.toString() + ' 天演示数据？'),
        content: Text('会用演示数据替换当前全部任务，方便演示掉队和协商。建议先导出一份备份。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('替换'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    try {
      context.read<AppState>().loadDemoData(day);
      _toast('已加载第 ' + day.toString() + ' 天演示数据，回「今日」查看。');
    } catch (_) {
      _toast('演示数据没加载成功。');
    }
  }

  List<int> _withCurrent(int current, List<int> choices) {
    final List<int> values = <int>{...choices, current}.toList()..sort();
    return values;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('设置')),
      body: Consumer<AppState>(
        builder: (BuildContext context, AppState app, Widget? _) {
          final Profile profile = app.profile;
          final int bufferPercent = (profile.bufferRatio * 100).round();
          return ListView(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 40),
            children: <Widget>[
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _SettingsCard(
                        title: '计划节奏',
                        subtitle: '改完立即生效。校准倍率会按你实际完成情况自己调整，不能手改。',
                        children: <Widget>[
                          DropdownButtonFormField<int>(
                            value: profile.dailyCapacityMin,
                            decoration: InputDecoration(labelText: '每天能投入多少'),
                            items: _withCurrent(profile.dailyCapacityMin, _capacityChoices)
                                .map((int value) => DropdownMenuItem<int>(
                                      value: value,
                                      child: Text(value.toString() +
                                          ' 分钟（约 ' +
                                          (value / 60).toStringAsFixed(1) +
                                          ' 小时）'),
                                    ))
                                .toList(growable: false),
                            onChanged: (int? value) {
                              if (value != null) {
                                _save(profile.copyWith(dailyCapacityMin: value));
                              }
                            },
                          ),
                          SizedBox(height: 14),
                          DropdownButtonFormField<String>(
                            value: _modeLabels.containsKey(profile.mode) ? profile.mode : 'balanced',
                            decoration: InputDecoration(labelText: '默认节奏'),
                            isExpanded: true,
                            items: _modeLabels.entries
                                .map((MapEntry<String, String> entry) => DropdownMenuItem<String>(
                                      value: entry.key,
                                      child: Text(entry.value),
                                    ))
                                .toList(growable: false),
                            onChanged: (String? value) {
                              if (value != null) {
                                _save(profile.copyWith(mode: value));
                              }
                            },
                          ),
                          SizedBox(height: 14),
                          DropdownButtonFormField<int>(
                            value: profile.maxBatchMin,
                            decoration: InputDecoration(labelText: '一次最多做多久'),
                            items: _withCurrent(profile.maxBatchMin, _capChoices)
                                .map((int value) => DropdownMenuItem<int>(
                                      value: value,
                                      child: Text(value.toString() + ' 分钟'),
                                    ))
                                .toList(growable: false),
                            onChanged: (int? value) {
                              if (value != null) {
                                _save(profile.copyWith(maxBatchMin: value));
                              }
                            },
                          ),
                          SizedBox(height: 14),
                          DropdownButtonFormField<int>(
                            value: bufferPercent,
                            decoration: InputDecoration(labelText: '截止前留出的余量'),
                            items: _withCurrent(bufferPercent, _bufferChoices)
                                .map((int value) => DropdownMenuItem<int>(
                                      value: value,
                                      child: Text(value.toString() + '%'),
                                    ))
                                .toList(growable: false),
                            onChanged: (int? value) {
                              if (value != null) {
                                _save(profile.copyWith(bufferRatio: value / 100));
                              }
                            },
                          ),
                          SizedBox(height: 14),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  '现在每天实际按 ' +
                                      (profile.dailyCapacityMin * profile.calibration)
                                          .round()
                                          .toString() +
                                      ' 分钟安排（校准 × ' +
                                      profile.calibration.toStringAsFixed(2) +
                                      '）。',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      SizedBox(height: 14),
                      _ModelCard(
                        profile: profile,
                        hasKey: _hasKey,
                        keyBusy: _keyBusy,
                        baseController: _apiBase,
                        modelController: _apiModel,
                        keyController: _apiKey,
                        onSave: (Profile next) => _save(next),
                        onSaveKey: _saveKey,
                        onClearKey: _clearKey,
                        onKeyTyped: () => setState(() {}),
                      ),
                      SizedBox(height: 14),
                      _SettingsCard(
                        title: '数据留在哪',
                        children: <Widget>[
                          Text(
                            '任务、批次和设置都只在这台电脑的本地数据库里。PDF 和 Word 只在本机读文本，不会上传原文件。',
                          ),
                          SizedBox(height: 8),
                          Text(
                            '只有你勾选模型授权、并且主动使用 AI 导入或重新校准出题时，才会把相应的文字发给你自己填的接口。Key 存在系统安全存储，不进备份。',
                          ),
                        ],
                      ),
                      SizedBox(height: 14),
                      _SettingsCard(
                        title: '外观',
                        subtitle: '默认跟着系统走，白天浅色、晚上深色。',
                        children: <Widget>[
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: <Widget>[
                              for (final List<String> item in <List<String>>[
                                <String>['system', '跟随系统'],
                                <String>['light', '浅色'],
                                <String>['dark', '深色'],
                              ])
                                ChoiceChip(
                                  label: Text(item[1]),
                                  selected: profile.themeMode == item[0],
                                  onSelected: (_) =>
                                      _save(profile.copyWith(themeMode: item[0])),
                                ),
                            ],
                          ),
                        ],
                      ),
                      SizedBox(height: 14),
                      _SettingsCard(
                        title: '关于',
                        children: <Widget>[
                          InkWell(
                            borderRadius: BorderRadius.circular(PcRadius.tile),
                            onTap: _tapVersion,
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: <Widget>[
                                  Icon(Icons.info_outline_rounded,
                                      size: 18, color: Pc.muted),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '版本 ' + kPcVersion,
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ),

                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_devMode) ...<Widget>[
                        SizedBox(height: 14),
                        _DevCard(onLoadDemo: _loadDemo),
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
}

class _SettingsCard extends StatelessWidget {
  _SettingsCard({
    required this.title,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (subtitle != null) ...<Widget>[
              SizedBox(height: 4),
              Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
            ],
            SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _ModelCard extends StatelessWidget {
  _ModelCard({
    required this.profile,
    required this.hasKey,
    required this.keyBusy,
    required this.baseController,
    required this.modelController,
    required this.keyController,
    required this.onSave,
    required this.onSaveKey,
    required this.onClearKey,
    required this.onKeyTyped,
  });

  final Profile profile;
  final bool? hasKey;
  final bool keyBusy;
  final TextEditingController baseController;
  final TextEditingController modelController;
  final TextEditingController keyController;
  final void Function(Profile) onSave;
  final VoidCallback onSaveKey;
  final VoidCallback onClearKey;
  final VoidCallback onKeyTyped;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: profile.modelConsent,
          tilePadding: EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          childrenPadding: EdgeInsets.fromLTRB(18, 0, 18, 18),
          title: Text('AI 接口'),
          subtitle: Text('填了接口，AI 导入和按任务重新出题才能用；不填也能正常用其他功能。'),
          children: <Widget>[
            CheckboxListTile(
              value: profile.modelConsent,
              onChanged: (bool? value) =>
                  onSave(profile.copyWith(modelConsent: value ?? false)),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text('允许把要分析的内容发给我填的接口'),
              subtitle: Text('只有你主动点导入或重新出题时才会发送。'),
            ),
            SizedBox(height: 8),
            TextField(
              controller: baseController,
              enabled: !keyBusy,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: '接口地址',
                hintText: 'example.com',
                helperText: '填到域名或 /v1 就行，例：https://api.deepseek.com；不用写 /chat/completions',
              ),
              onChanged: (String value) => onSave(profile.copyWith(
                apiBase: value.trim().isEmpty ? null : value.trim(),
              )),
            ),
            SizedBox(height: 12),
            TextField(
              controller: modelController,
              enabled: !keyBusy,
              autocorrect: false,
              decoration: InputDecoration(labelText: '模型名称'),
              onChanged: (String value) => onSave(profile.copyWith(
                apiModel: value.trim().isEmpty ? null : value.trim(),
              )),
            ),
            SizedBox(height: 12),
            TextField(
              controller: keyController,
              enabled: !keyBusy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'API Key',
                hintText: hasKey == true ? '已保存，填新的可以替换' : '粘贴你的 Key',
                helperText: '存在系统安全存储，不进备份，也不会显示完整内容。',
              ),
              onChanged: (_) => onKeyTyped(),
            ),
            SizedBox(height: 10),
            Row(
              children: <Widget>[
                Icon(
                  hasKey == true ? Icons.verified_user_outlined : Icons.key_off_outlined,
                  size: 17,
                  color: Pc.muted,
                ),
                SizedBox(width: 8),
                Text(
                  hasKey == null
                      ? '正在检查…'
                      : hasKey!
                          ? '已经存了 Key'
                          : '还没有存 Key',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                FilledButton(
                  onPressed: keyController.text.trim().isNotEmpty && !keyBusy
                      ? onSaveKey
                      : null,
                  child: Text(keyBusy ? '处理中…' : '保存 Key'),
                ),
                OutlinedButton(
                  onPressed: hasKey == true && !keyBusy ? onClearKey : null,
                  child: Text('清除已存的 Key'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DevCard extends StatelessWidget {
  _DevCard({required this.onLoadDemo});

  final void Function(int) onLoadDemo;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Pc.amberSoft,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PcRadius.card),
        side: BorderSide(color: Color(0xFFEAD9BC)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.build_circle_outlined,
                    size: 18, color: Pc.amber),
                SizedBox(width: 8),
                Text('开发者选项', style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            SizedBox(height: 6),
            Text(
              '演示数据只在这里出现。会替换当前全部任务，建议先导出一份备份。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                for (final int day in <int>[1, 3, 5])
                  Tooltip(
                    message: '换成第 ' + day.toString() + ' 天的演示场景',
                    child: OutlinedButton(
                      onPressed: () => onLoadDemo(day),
                      child: Text('第 ' + day.toString() + ' 天'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/profile.dart';
import '../../data/models/question.dart';
import '../../state/app_state.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, this.onCompleted, this.questions});

  final VoidCallback? onCompleted;

  /// 由模型按用户过往任务重新生成的题目；为空或数量不对时用标准 7 题。
  final List<PcQuestion>? questions;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  static const String _calibrationNotice = '先按默认节奏，几天后按你实际情况校准';
  static const Map<String, double> _defaultWeights = <String, double>{
    't': .35,
    'i': .4,
    'c': .25,
  };

  final PageController _pageController = PageController();
  late final List<PcQuestion> _qs;
  late final List<int?> _answers;
  int _page = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final List<PcQuestion>? custom = widget.questions;
    _qs = (custom != null && custom.length == kPcSlotOptionCounts.length)
        ? custom
        : defaultQuestions;
    _answers = List<int?>.filled(_qs.length, null);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  bool get _hasContradiction {
    final first = _answers[0];
    final verification = _answers[3];
    return (first == 0 && verification == 2) ||
        (first == 2 && verification == 0);
  }

  Profile _defaultProfile(Profile current, {required bool done}) {
    return current.copyWith(
      dailyCapacityMin: 180,
      weekdayCapacity: const <String, int>{},
      mode: 'balanced',
      weights: _defaultWeights,
      bufferRatio: .25,
      maxBatchMin: 45,
      onboardingDone: done,
    );
  }

  Profile _profileFromAnswers(Profile current) {
    final capacity = const <int>[60, 120, 180, 240, 360][_answers[4]!];
    var cap = const <int>[120, 60, 30, 20][_answers[1]!];
    if (_answers[2] == 2 && cap > 25) cap = 25;

    final interventionBuffer = const <double>[.15, .25, .35][_answers[6]!];
    final missedAdjustment = const <double>[.05, 0, .05, -.05][_answers[2]!];
    final buffer =
        (((interventionBuffer + missedAdjustment) * 100).round() / 100)
            .clamp(.10, .40)
            .toDouble();

    return current.copyWith(
      dailyCapacityMin: capacity,
      weekdayCapacity: const <String, int>{},
      mode: _chooseMode(),
      weights: _chooseWeights(),
      bufferRatio: buffer,
      maxBatchMin: cap,
      onboardingDone: true,
    );
  }

  String _chooseMode() {
    final scores = <String, int>{
      'balanced': 0,
      'frontload': 0,
      'ddl': 0,
      'sprint': 0,
      'fragment': 0,
    };
    void add(String mode, int value) => scores[mode] = scores[mode]! + value;

    switch (_answers[0]) {
      case 0:
        add('frontload', 4);
        add('balanced', 1);
      case 1:
        add('balanced', 4);
      case 2:
        add('ddl', 4);
        add('sprint', 1);
    }
    switch (_answers[3]) {
      case 0:
        add('frontload', 3);
        add('balanced', 1);
      case 1:
        add('balanced', 3);
      case 2:
        add('ddl', 3);
        add('sprint', 1);
    }
    switch (_answers[1]) {
      case 0:
        add('sprint', 3);
      case 1:
        add('balanced', 1);
        add('frontload', 1);
      case 2:
        add('fragment', 3);
      case 3:
        add('fragment', 4);
    }
    switch (_answers[2]) {
      case 0:
        add('balanced', 2);
        add('fragment', 1);
      case 1:
        add('balanced', 1);
        add('ddl', 1);
      case 2:
        add('fragment', 3);
      case 3:
        add('sprint', 3);
        add('ddl', 1);
    }
    switch (_answers[6]) {
      case 0:
        add('ddl', 1);
      case 1:
        add('balanced', 1);
      case 2:
        add('frontload', 1);
        add('fragment', 1);
    }

    var selected = 'balanced';
    for (final entry in scores.entries) {
      if (entry.value > scores[selected]!) selected = entry.key;
    }
    return selected;
  }

  Map<String, double> _chooseWeights() {
    switch (_answers[5]) {
      case 0:
        return const <String, double>{'t': .25, 'i': .55, 'c': .20};
      case 1:
        return const <String, double>{'t': .55, 'i': .30, 'c': .15};
      default:
        return _defaultWeights;
    }
  }

  void _finish({bool useDefault = false}) {
    if (_saving) return;
    if (!useDefault && _answers.any((answer) => answer == null)) return;

    final app = context.read<AppState>();
    final contradictory = !useDefault && _hasContradiction;
    setState(() => _saving = true);
    try {
      final profile = useDefault || contradictory
          ? _defaultProfile(app.profile, done: true)
          : _profileFromAnswers(app.profile);
      app.saveProfile(profile);
      if (contradictory) {
        app.notice = _calibrationNotice;
      } else if (app.notice == _calibrationNotice) {
        app.notice = null;
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('设置保存失败，请重试。')),
        );
      }
      return;
    }

    if (!mounted) return;
    setState(() => _saving = false);
    if (widget.onCompleted != null) {
      widget.onCompleted!();
    } else {
      Navigator.of(context).pushReplacementNamed('/');
    }
  }

  void _next() {
    if (_answers[_page] == null || _saving) return;
    if (_page == _qs.length - 1) {
      _finish();
      return;
    }
    _pageController.nextPage(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _previous() {
    if (_page == 0 || _saving) return;
    _pageController.previousPage(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 64,
                    child: _page > 0
                        ? IconButton(
                            onPressed: _saving ? null : _previous,
                            icon: const Icon(Icons.arrow_back),
                            tooltip: '上一题',
                          )
                        : null,
                  ),
                  Expanded(
                    child: Text(
                      '第 ${_page + 1} / ${_qs.length} 题',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  SizedBox(
                    width: 72,
                    child: TextButton(
                      onPressed:
                          _saving ? null : () => _finish(useDefault: true),
                      child: const Text('跳过'),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: LinearProgressIndicator(
                value: (_page + 1) / _qs.length,
                minHeight: 6,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _qs.length,
                onPageChanged: (value) => setState(() => _page = value),
                itemBuilder: (context, index) {
                  final question = _qs[index];
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Text(
                                  question.title,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  question.subtitle,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                          color: colorScheme.onSurfaceVariant),
                                ),
                                const SizedBox(height: 24),
                                for (var optionIndex = 0;
                                    optionIndex < question.options.length;
                                    optionIndex++) ...<Widget>[
                                  Card(
                                    elevation: 0,
                                    margin: EdgeInsets.zero,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: BorderSide(
                                        color: _answers[index] == optionIndex
                                            ? colorScheme.primary
                                            : colorScheme.outlineVariant,
                                        width: _answers[index] == optionIndex
                                            ? 1.5
                                            : 1,
                                      ),
                                    ),
                                    child: RadioListTile<int>(
                                      value: optionIndex,
                                      groupValue: _answers[index],
                                      onChanged: _saving
                                          ? null
                                          : (value) => setState(
                                              () => _answers[index] = value),
                                      title: Text(
                                          question.options[optionIndex].title),
                                      subtitle: question.options[optionIndex]
                                                  .detail ==
                                              null
                                          ? null
                                          : Text(question
                                              .options[optionIndex].detail!),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                    ),
                                  ),
                                  if (optionIndex < question.options.length - 1)
                                    const SizedBox(height: 10),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed:
                              _answers[index] == null || _saving ? null : _next,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          child: _saving && index == _qs.length - 1
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(index == _qs.length - 1
                                  ? '完成并开始'
                                  : '下一题'),
                        ),
                        if (index == 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              '作答只用于设置计划参数，不生成人格标签。跳过后按默认节奏开始，可稍后在「我的」重答。',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                      color: colorScheme.onSurfaceVariant),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

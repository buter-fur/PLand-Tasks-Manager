import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'state/task_state.dart';
import 'state/today_state.dart';
import 'ui/pages/import.dart';
import 'ui/pages/onboarding.dart';
import 'ui/pages/settings.dart';
import 'ui/pages/task_edit.dart';
import 'ui/pages/tasks.dart';
import 'ui/pages/today.dart';
import 'ui/theme.dart';

class PLandRoot extends StatelessWidget {
  final AppState appState;

  PLandRoot({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: appState),
        ChangeNotifierProvider<TodayState>(create: (_) => TodayState(appState)),
        ChangeNotifierProvider<TaskState>(create: (_) => TaskState(appState)),
      ],
      child: PLandApp(),
    );
  }
}

class PLandApp extends StatefulWidget {
  const PLandApp({super.key});

  @override
  State<PLandApp> createState() => _PLandAppState();
}

class _PLandAppState extends State<PLandApp> with WidgetsBindingObserver {
  static ThemeMode _modeOf(String value) {
    switch (value) {
      case 'dark':
        return ThemeMode.dark;
      case 'light':
        return ThemeMode.light;
      default:
        return ThemeMode.system;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final String pref = context.select<AppState, String>(
      (AppState app) => app.profile.themeMode,
    );
    final ThemeMode mode = _modeOf(pref);
    final Brightness platform = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final Brightness effective = switch (mode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system => platform,
    };
    Pc.brightness = effective;

    return MaterialApp(
      title: 'PLand',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.light,
      theme: PcTheme.build(brightness: effective),
      initialRoute: '/',
      onGenerateRoute: (settings) {
        if (settings.name == '/') {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => Consumer<AppState>(
              builder: (context, app, _) => KeyedSubtree(
                key: ValueKey<String>(pref + effective.name),
                child: app.profile.onboardingDone
                    ? const MainShell()
                    : const OnboardingPage(),
              ),
            ),
          );
        }
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => Scaffold(body: Center(child: Text('页面不存在'))),
        );
      },
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int index = 0;
  Timer? _dayBoundaryTimer;

  static List<_ShellTab> _tabs = <_ShellTab>[
    _ShellTab('今日', Icons.wb_sunny_outlined, Icons.wb_sunny_rounded),
    _ShellTab('任务', Icons.layers_outlined, Icons.layers_rounded),
    _ShellTab('我的', Icons.spa_outlined, Icons.spa_rounded),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleDayBoundary());
  }

  @override
  void dispose() {
    _dayBoundaryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final app = context.read<AppState>();
    app.settle();
    app.generateToday();
    _scheduleDayBoundary();
  }

  void _scheduleDayBoundary() {
    _dayBoundaryTimer?.cancel();
    if (!mounted) return;
    final app = context.read<AppState>();
    final now = app.clock();
    var next = DateTime(now.year, now.month, now.day, 4);
    if (!next.isAfter(now)) next = next.add(Duration(days: 1));
    _dayBoundaryTimer = Timer(
      next.difference(now) + Duration(seconds: 1),
      () {
        if (!mounted) return;
        app.settle();
        app.generateToday();
        _scheduleDayBoundary();
      },
    );
  }

  void _newTask() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => TaskEditPage()),
    );
  }

  void _aiImport() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ImportPage(
          onOpenSettings: () {
            Navigator.of(context).pop();
            setState(() => index = 2);
          },
          onImported: () {
            Navigator.of(context).pop();
            setState(() => index = 0);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: index,
        children: <Widget>[TodayPage(), TasksPage(), SettingsPage()],
      ),
      floatingActionButton: index == 2
          ? null
          : Tooltip(
              message: '新建一件要做的事。长按这里，可以让模型读作业要求自动拆好。',
              child: GestureDetector(
                onLongPress: _aiImport,
                child: MediaQuery.sizeOf(context).width < 600
                    ? FloatingActionButton(
                        onPressed: _newTask,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(Icons.add_rounded, size: 26),
                      )
                    : FloatingActionButton.extended(
                        onPressed: _newTask,
                        icon: Icon(Icons.add_rounded, size: 20),
                        label: Text('新建'),
                      ),
              ),
            ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: Pc.surface,
          border: Border(top: BorderSide(color: Pc.line)),
        ),
        child: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (value) => setState(() => index = value),
            destinations: <Widget>[
              for (final _ShellTab tab in _tabs)
                NavigationDestination(
                  icon: Icon(tab.icon),
                  selectedIcon: Icon(tab.activeIcon),
                  label: tab.label,
                  tooltip: tab.tooltip,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShellTab {
  _ShellTab(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;

  String get tooltip {
    switch (label) {
      case '今日':
        return '今天该做多少，排在这里';
      case '任务':
        return '所有任务的清单，可以按状态筛';
      default:
        return '小组、备份、重新校准和设置';
    }
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pland/app.dart';
import 'package:pland/ui/pages/import.dart';
import 'package:pland/data/db.dart';
import 'package:pland/state/app_state.dart';
import 'package:pland/ui/pages/task_edit.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('首次打开显示七题引导', (tester) async {
    final state = AppState(AppDatabase.inMemory())..initialize();
    await tester.pumpWidget(PLandRoot(appState: state));
    await tester.pump();
    expect(find.text('第 1 / 7 题'), findsOneWidget);
    expect(find.text('一篇论文布置后，你通常什么时候开始？'), findsOneWidget);
    state.dispose();
  });

  testWidgets('AI 导入页在手机宽度下正常排版', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AppState(AppDatabase.inMemory())..initialize();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const MaterialApp(home: ImportPage()),
      ),
    );
    await tester.pump();
    // 等联网检测的定时器走完，避免测试结束时留下 pending timer
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('生成草稿预览'), findsOneWidget);
    expect(tester.takeException(), isNull);
    state.dispose();
  });

  testWidgets('非法单批上限显示校验错误且不写入任务', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime(2026, 12, 4, 10);
    final state = AppState(AppDatabase.inMemory(), clock: () => now)
      ..initialize();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const MaterialApp(home: TaskEditPage()),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(0), '测试任务');
    await tester.enterText(find.byType(TextFormField).at(1), '60');
    await tester.tap(find.text('高级设置'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(3), 'abc');

    final save = find.text('创建任务');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pump();

    expect(find.text('留空，或输入 10–120 的整数分钟'), findsOneWidget);
    expect(state.tasks, isEmpty);
    state.dispose();
  });
}

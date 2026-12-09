import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pland/ui/theme.dart';
import 'package:pland/ui/widgets/new_task_fab.dart';

void main() {
  Future<void> pumpFab(
    WidgetTester tester, {
    required void Function() onNew,
    required void Function() onAi,
    double logicalWidth = 1200,
  }) async {
    tester.view.physicalSize = Size(logicalWidth, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: PcTheme.build(brightness: Brightness.light),
        home: Scaffold(
          floatingActionButton: NewTaskFab(onNew: onNew, onAiImport: onAi),
        ),
      ),
    );
    await tester.pump();
  }

  Size fabSize(WidgetTester tester) =>
      tester.getSize(find.byType(AnimatedContainer).first);

  testWidgets('桌面：悬停向上展开，点上半段进 AI 读取', (tester) async {
    var newCount = 0;
    var aiCount = 0;
    await pumpFab(tester, onNew: () => newCount++, onAi: () => aiCount++);

    expect(fabSize(tester), const Size(132, 56));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey<String>('fab-new'))));
    await tester.pumpAndSettle();
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey<String>('fab-ai'))));
    await tester.pumpAndSettle();

    expect(fabSize(tester), const Size(132, 113));

    await tester.tap(find.byKey(const ValueKey<String>('fab-ai')));
    await tester.pumpAndSettle();
    expect(aiCount, 1);
    expect(newCount, 0);
    expect(fabSize(tester), const Size(132, 56));
  });

  testWidgets('桌面：直接点下半段是普通新建', (tester) async {
    var newCount = 0;
    var aiCount = 0;
    await pumpFab(tester, onNew: () => newCount++, onAi: () => aiCount++);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey<String>('fab-new'))));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('fab-new')));
    await tester.pumpAndSettle();
    expect(newCount, 1);
    expect(aiCount, 0);
  });

  testWidgets('手机：按下展开，往上滑松手进 AI 读取', (tester) async {
    var newCount = 0;
    var aiCount = 0;
    await pumpFab(tester, onNew: () => newCount++, onAi: () => aiCount++, logicalWidth: 400);

    expect(fabSize(tester), const Size(56, 56));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(NewTaskFab)),
    );
    await tester.pumpAndSettle();
    expect(fabSize(tester), const Size(132, 113));

    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(aiCount, 1);
    expect(newCount, 0);
    expect(fabSize(tester), const Size(56, 56));
  });

  testWidgets('手机：按一下抬手就是普通新建', (tester) async {
    var newCount = 0;
    var aiCount = 0;
    await pumpFab(tester, onNew: () => newCount++, onAi: () => aiCount++, logicalWidth: 400);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(NewTaskFab)),
    );
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(newCount, 1);
    expect(aiCount, 0);
  });
}
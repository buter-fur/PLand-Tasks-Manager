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
  }) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: PcTheme.build(brightness: Brightness.light),
        home: Scaffold(
          floatingActionButton:
              NewTaskFab(onNew: onNew, onAiImport: onAi),
        ),
      ),
    );
    await tester.pump();
  }

  double expandedWidth(WidgetTester tester) =>
      tester.getSize(find.byType(AnimatedContainer).first).width;

  testWidgets('鼠标移上来才展开，露出 AI 读取；直接点仍是新建', (tester) async {
    var newCount = 0;
    var aiCount = 0;
    await pumpFab(tester, onNew: () => newCount++, onAi: () => aiCount++);

    final collapsed = expandedWidth(tester);
    expect(collapsed, 132);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey<String>('fab-new'))));
    await tester.pumpAndSettle();

    expect(expandedWidth(tester), 265);

    // 指针停在右半边，点击等于普通新建
    await tester.tap(find.byKey(const ValueKey<String>('fab-new')));
    await tester.pumpAndSettle();
    expect(newCount, 1);
    expect(aiCount, 0);
    expect(expandedWidth(tester), 132);
  });

  testWidgets('滑到左边点下去进 AI 读取', (tester) async {
    var newCount = 0;
    var aiCount = 0;
    await pumpFab(tester, onNew: () => newCount++, onAi: () => aiCount++);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey<String>('fab-new'))));
    await tester.pumpAndSettle();
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey<String>('fab-ai'))));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('fab-ai')));
    await tester.pumpAndSettle();
    expect(aiCount, 1);
    expect(newCount, 0);
  });
}

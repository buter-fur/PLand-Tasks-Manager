import 'package:flutter_test/flutter_test.dart';
import 'package:pland/ai/parser.dart';
import 'package:pland/data/db.dart';
import 'package:pland/data/models/batch.dart';
import 'package:pland/data/models/profile.dart';
import 'package:pland/data/models/task.dart';
import 'package:pland/state/app_state.dart';

AppState makeState(DateTime Function() clock, {int cap = 45}) {
  final state = AppState(AppDatabase.inMemory(), clock: clock);
  state.profileRepo.save(Profile(
    onboardingDone: true,
    maxBatchMin: cap,
    lastSettledDate: '2026-12-04',
  ));
  state.initialize();
  return state;
}

Task makeTask(DateTime now, {int est = 50, int dueDay = 8}) => Task(
      id: newId('task'),
      title: '课程论文',
      dueAt: DateTime(2026, 12, dueDay, 23, 59).millisecondsSinceEpoch,
      importance: 4,
      complexity: 3,
      estMin: est,
      createdAt: now.millisecondsSinceEpoch,
      updatedAt: now.millisecondsSinceEpoch,
    );

void main() {
  test('SQLite CRUD、今日落批、勾选完成与进度派生', () {
    var now = DateTime(2026, 12, 4, 10);
    final state = makeState(() => now);
    final task = makeTask(now);
    state.saveTask(task);
    expect(
        state.taskRepo.batches(task.id).map((batch) => batch.estMin), [25, 25]);

    state.generateToday();
    final first = state.batchRepo.forToday(now).single;
    state.completeBatch(first.id, done: true);
    expect(state.progressOf(state.taskById(task.id)!).doneMin, 25);
    expect(state.taskById(task.id)!.status, TaskStatus.active);

    now = DateTime(2026, 12, 5, 10);
    state.settle();
    state.generateToday();
    final second = state.batchRepo.forToday(now).single;
    state.completeBatch(second.id, done: true);
    expect(state.progressOf(state.taskById(task.id)!).doneMin, 50);
    expect(state.taskById(task.id)!.status, TaskStatus.done);

    state.completeBatch(second.id, done: false);
    expect(state.taskById(task.id)!.status, TaskStatus.active);
    expect(state.progressOf(state.taskById(task.id)!).doneMin, 25);
    state.dispose();
  });

  test('今日配额按真实批次分钟物化，已完成批次计入今日上限', () {
    final now = DateTime(2026, 12, 4, 10);
    final state = makeState(() => now);
    final task = makeTask(now, est: 120);
    state.saveTask(task);

    final initialToday = state.batchRepo.forToday(now);
    final initialCard = state.computePlan().cards.single;
    expect(
      initialToday.fold<int>(0, (sum, batch) => sum + batch.estMin),
      initialCard.minutes,
    );
    expect(initialCard.newBatchMinutes, isEmpty);
    expect(initialCard.minutes, 42);
    expect(initialToday.every((batch) => batch.status == BatchStatus.today),
        isTrue);

    state.completeBatch(initialToday.first.id, done: true);
    final afterDoneCard = state.computePlan().cards.single;
    final afterDoneToday = state.batchRepo.forToday(now);
    expect(afterDoneCard.newMinutes, 0);
    expect(
      afterDoneToday.fold<int>(0, (sum, batch) => sum + batch.estMin),
      afterDoneCard.minutes,
    );
    expect(
      afterDoneToday.where((batch) => batch.status == BatchStatus.done),
      isNotEmpty,
    );
    state.dispose();
  });

  test('保存与 AI 确认后立即物化，重复生成不重复分配', () {
    final now = DateTime(2026, 12, 4, 10);
    final state = makeState(() => now);
    final task = makeTask(now);
    state.saveTask(task);

    final initial = state.batchRepo.forToday(now);
    expect(initial, isNotEmpty);
    expect(initial.every((batch) => batch.status == BatchStatus.today), isTrue);
    expect(state.computePlan().cards, isNotEmpty);
    final initialIds = initial.map((batch) => batch.id).toSet();

    state.generateToday();
    expect(
      state.batchRepo.forToday(now).map((batch) => batch.id).toSet(),
      initialIds,
    );
    expect(
      state.taskRepo
          .batches(task.id)
          .where((batch) => batch.status == BatchStatus.today),
      hasLength(initial.length),
    );

    final aiTask = state.importAiDraft(
      AiTaskDraft(
        title: 'AI 作业',
        detail: '按要求完成',
        dueAt: null,
        importance: 3,
        complexity: 3,
        estMinHours: 6,
        estMaxHours: 6,
        estBasis: '作业说明',
        stages: const [AiStageDraft(name: '自定义 AI 阶段', pct: 1)],
      ),
      dueAt: DateTime(2026, 12, 10, 23, 59),
    );
    expect(
      state.batchRepo.forToday(now).where((batch) => batch.taskId == aiTask.id),
      isNotEmpty,
    );
    state.negotiateLowerStandard(aiTask.id);
    expect(
      state.taskRepo.stages(aiTask.id).map((stage) => stage.name),
      contains('自定义 AI 阶段'),
    );
    state.dispose();
  });

  test('部分勾、全勾和撤销勾均按 checked 比例保留进度', () {
    final now = DateTime(2026, 12, 4, 10);
    final state = makeState(() => now);
    final task = makeTask(now);
    state.saveTask(task);
    final batch = state.batchRepo.forToday(now).single;
    state.addCheck(batch.id, '第二项');
    var items = state.checks[batch.id]!;
    expect(items, hasLength(2));

    state.toggleCheck(items[0], true);
    expect(state.progressOf(state.taskById(task.id)!).doneMin, 13);
    expect(state.batchRepo.byId(batch.id)!.status, BatchStatus.today);

    items = state.checks[batch.id]!;
    state.toggleCheck(items[1], true);
    expect(state.progressOf(state.taskById(task.id)!).doneMin, 25);
    expect(state.batchRepo.byId(batch.id)!.status, BatchStatus.done);
    expect(state.checks[batch.id]!.every((item) => item.checked), isTrue);

    items = state.checks[batch.id]!;
    state.toggleCheck(items[1], false);
    expect(state.progressOf(state.taskById(task.id)!).doneMin, 13);
    expect(state.batchRepo.byId(batch.id)!.status, BatchStatus.today);

    state.completeBatch(batch.id, done: true);
    expect(state.checks[batch.id]!.every((item) => item.checked), isTrue);
    expect(state.progressOf(state.taskById(task.id)!).doneMin, 25);
    state.completeBatch(batch.id, done: false);
    expect(state.checks[batch.id]!.every((item) => !item.checked), isTrue);
    expect(state.progressOf(state.taskById(task.id)!).doneMin, 0);
    state.dispose();
  });

  test('完成和放弃任务在日终结算后保持终态', () {
    var now = DateTime(2026, 12, 4, 10);
    final state = makeState(() => now);
    final doneTask = makeTask(now);
    final abandonedTask = makeTask(now, dueDay: 9);
    state.saveTask(doneTask);
    state.saveTask(abandonedTask);
    for (final batch in state.taskRepo.batches(doneTask.id)) {
      state.completeBatch(batch.id, done: true);
    }
    state.abandonTask(abandonedTask.id);
    expect(state.taskById(doneTask.id)!.status, TaskStatus.done);
    expect(state.taskById(abandonedTask.id)!.status, TaskStatus.abandoned);

    now = DateTime(2026, 12, 5, 10);
    state.settle();
    expect(state.taskById(doneTask.id)!.status, TaskStatus.done);
    expect(state.taskById(doneTask.id)!.taskCarry, 0);
    expect(state.taskById(abandonedTask.id)!.status, TaskStatus.abandoned);
    expect(state.taskById(abandonedTask.id)!.taskCarry, 0);
    state.dispose();
  });

  test('协商延后保留重排日期', () {
    final now = DateTime(2026, 12, 4, 10);
    final state = makeState(() => now);
    final task = makeTask(now, est: 100, dueDay: 10);
    state.saveTask(task);
    state.negotiatePostpone(task.id, DateTime(2026, 12, 14, 23, 59));
    final dates = state.taskRepo
        .batches(task.id)
        .where((batch) => batch.status != BatchStatus.done)
        .map((batch) => batch.plannedDate)
        .toList();
    expect(dates, isNotEmpty);
    expect(dates.every((date) => date != null), isTrue);
    expect(dates.toSet().length, greaterThan(1));
    state.dispose();
  });

  test('改截止只重排日期，高级空值可清除', () {
    final now = DateTime(2026, 12, 4, 10);
    final state = makeState(() => now);
    final task = makeTask(now);
    state.saveTask(task);
    final before = state.taskRepo.batches(task.id);
    final edited = task.copyWith(
      dueAt: DateTime(2026, 12, 10, 23, 59).millisecondsSinceEpoch,
      note: null,
      earliestStartAt: null,
      modeOverride: null,
      bufferOverride: null,
      batchCapOverride: null,
    );
    state.saveTask(edited);
    final after = state.taskRepo.batches(task.id);
    expect(after.length, before.length);
    expect(after.map((batch) => batch.estMin),
        before.map((batch) => batch.estMin));
    expect(after.every((batch) => batch.plannedDate != null), isTrue);
    expect(state.taskById(task.id)!.note, isNull);
    state.dispose();
  });

  test('缩短预估保留完成批，只重建剩余分钟', () {
    final now = DateTime(2026, 12, 4, 10);
    final state = makeState(() => now, cap: 90);
    final task = makeTask(now, est: 720);
    state.saveTask(task);
    final original = state.taskRepo.batches(task.id);
    state.completeBatch(original[0].id, done: true);
    state.completeBatch(original[1].id, done: true);
    final done = state.progressOf(state.taskById(task.id)!).doneMin;
    state.saveTask(task.copyWith(estMin: 600));
    final remaining = state.taskRepo
        .batches(task.id)
        .where((batch) => batch.status != BatchStatus.done);
    expect(
        state.taskRepo
            .batches(task.id)
            .where((batch) => batch.status == BatchStatus.done)
            .length,
        2);
    expect(
        remaining.fold<int>(0, (sum, batch) => sum + batch.estMin), 600 - done);
    expect(
        original.take(2).map((batch) => batch.id),
        state.taskRepo
            .batches(task.id)
            .where((batch) => batch.status == BatchStatus.done)
            .map((batch) => batch.id));
    state.dispose();
  });

  test('真实 SQLite 连续两次掉队后冻结，协商后恢复', () {
    var now = DateTime(2026, 12, 4, 10);
    final state = makeState(() => now);
    final task = makeTask(now, est: 100, dueDay: 10);
    state.saveTask(task);
    state.generateToday();

    now = DateTime(2026, 12, 5, 10);
    state.settle();
    expect(state.taskById(task.id)!.taskCarry, 1);
    expect(state.batches.where((batch) => batch.carryCount == 1), isNotEmpty);

    state.generateToday();
    now = DateTime(2026, 12, 6, 10);
    state.settle();
    expect(state.taskById(task.id)!.taskCarry, 2);
    expect(state.taskById(task.id)!.status, TaskStatus.degraded);
    expect(
      state.batches
          .where((batch) => batch.taskId == task.id)
          .every((batch) => batch.status == BatchStatus.frozen),
      isTrue,
    );

    final frozen = state.batches.firstWhere((batch) => batch.taskId == task.id);
    final frozenCheck = state.checks[frozen.id]!.single;
    state.toggleCheck(frozenCheck, true);
    state.completeBatch(frozen.id, done: true);
    expect(state.taskRepo.checks(frozen.id).single.checked, isFalse);
    expect(state.batchRepo.byId(frozen.id)!.status, BatchStatus.frozen);
    state.generateToday();
    expect(state.batchRepo.byId(frozen.id)!.status, BatchStatus.frozen);

    state.negotiateLowerStandard(task.id);
    expect(state.taskById(task.id)!.status, TaskStatus.active);
    expect(state.taskById(task.id)!.taskCarry, 0);
    expect(state.batches.where((batch) => batch.status == BatchStatus.frozen),
        isEmpty);
    state.dispose();
  });

  test('三套演示数据均可加载且卡片不超过五张', () {
    final now = DateTime(2026, 12, 4, 10);
    final state = makeState(() => now);
    for (final day in const [1, 3, 5]) {
      state.loadDemoData(day);
      expect(state.tasks, isNotEmpty);
      expect(state.computePlan().cards.length, lessThanOrEqualTo(5));
      expect(state.batchRepo.forToday(now), isNotEmpty);
    }
    expect(
      state.taskById(
        state.tasks.firstWhere((task) => task.title == '高数习题册').id,
      )!.status,
      TaskStatus.degraded,
    );
    expect(state.notice, contains('最后一天'));
    final mathTask =
        state.tasks.firstWhere((task) => task.title == '高数习题册');
    state.negotiateCutScope(mathTask.id, .7);
    expect(state.notice, isNull);
    expect(state.taskById(mathTask.id)!.status, TaskStatus.active);
    state.dispose();
  });

  test('冷启动时从降级任务恢复协商提示', () {
    final now = DateTime(2026, 12, 4, 10);
    final database = AppDatabase.inMemory();
    final state = AppState(database, clock: () => now);
    state.profileRepo.save(Profile(
      onboardingDone: true,
      maxBatchMin: 45,
      lastSettledDate: '2026-12-04',
    ));
    state.initialize();
    state.loadDemoData(3);
    final restarted = AppState(database, clock: () => now)..initialize();
    expect(restarted.notice, contains('做不完了'));
    expect(
      restarted.tasks.any((task) => task.status == TaskStatus.degraded),
      isTrue,
    );
    restarted.dispose();
  });

  test('全量备份恢复任务、批次、检查和设置', () {
    final now = DateTime(2026, 12, 4, 10);
    final source = makeState(() => now);
    final task = makeTask(now);
    source.saveTask(task);
    final backup = source.exportBackup();

    final restored = AppState(AppDatabase.inMemory(), clock: () => now)
      ..initialize();
    restored.importBackup(backup);
    expect(restored.tasks.map((item) => item.id), contains(task.id));
    expect(restored.batches.length, source.batches.length);
    expect(restored.checks.length, source.checks.length);
    expect(restored.profile.onboardingDone, isTrue);
    expect(restored.batchRepo.forToday(now), isNotEmpty);
    expect(restored.computePlan().cards, isNotEmpty);
    source.dispose();
    restored.dispose();
  });
}

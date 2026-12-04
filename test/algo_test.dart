import 'package:test/test.dart';

import 'package:pland/algo/calibration.dart';
import 'package:pland/algo/planner.dart';
import 'package:pland/algo/scorer.dart';
import 'package:pland/algo/settle.dart';
import 'package:pland/algo/splitter.dart';

final DateTime baseNow = DateTime(2026, 12, 4, 10);
final int baseNowMs = baseNow.millisecondsSinceEpoch;

ScoreResult baselineScore({
  required int est,
  int done = 0,
  required DateTime due,
  int importance = 5,
  int complexity = 5,
}) {
  return scoreTask(
    estMin: est,
    doneMin: done,
    dueAt: due.millisecondsSinceEpoch,
    now: baseNowMs,
    importance: importance,
    complexity: complexity,
  );
}

PlannerTask task(
  String id, {
  int? est = 120,
  int? done = 0,
  DateTime? due,
  DateTime? created,
  int? earliestStart,
  bool active = true,
  int importance = 3,
  int complexity = 3,
}) {
  return PlannerTask(
    id: id,
    title: id,
    estMin: est,
    doneMin: done,
    dueAt: (due ?? DateTime(2026, 12, 8, 23, 59)).millisecondsSinceEpoch,
    createdAt: (created ?? DateTime(2026, 11, 1)).millisecondsSinceEpoch,
    earliestStart: earliestStart,
    active: active,
    importance: importance,
    complexity: complexity,
  );
}

void main() {
  group('scorer T1-T3', () {
    test('T1: 基准 DDL 分数', () {
      final result = baselineScore(
        est: 720,
        due: DateTime(2026, 12, 8, 23, 59),
      );
      expect(result.R, 720);
      expect(result.days, 5);
      expect(result.buf, 1);
      expect(result.D, 4);
      expect(result.pEff, 180);
      expect(result.T, closeTo(1, 1e-12));
      expect(result.Tprime, closeTo(.5, 1e-12));
      expect(result.score, closeTo(72.5, 1e-12));
      expect(result.scoreText, '72.5');
      expect(result.progress, 0);
    });

    test('T2: 普通重要度与复杂度，显示一位小数', () {
      final result = baselineScore(
        est: 120,
        due: DateTime(2026, 12, 6, 23, 59),
        importance: 3,
        complexity: 2,
      );
      expect(result.days, 3);
      expect(result.buf, 1);
      expect(result.D, 2);
      expect(result.T, closeTo(1 / 3, 1e-12));
      expect(result.Tprime, closeTo(.25, 1e-12));
      expect(result.score, closeTo(37.75, 1e-12));
      expect(result.scoreText, '37.8');
    });

    test('T3: 完成批折算、进度奖励与剩余量', () {
      final result = baselineScore(
        est: 720,
        done: 600,
        due: DateTime(2026, 12, 8, 23, 59),
      );
      expect(result.R, 120);
      expect(result.T, closeTo(1 / 6, 1e-12));
      expect(result.Tprime, closeTo(1 / 7, 1e-12));
      expect(result.progress, greaterThan(.8));
      expect(result.progressBonus, isTrue);
      expect(result.score, closeTo(405 / 7, 1e-12));
      expect(result.scoreText, '57.9');
    });

    test('逾期安全 days=1，完成批比例先求和再取整', () {
      final overdue = baselineScore(
        est: 100,
        due: DateTime(2026, 12, 3),
      );
      expect(overdue.days, 1);
      expect(
          sumDoneMin(const [
            DoneBatch(estMin: 50, checkedRatio: .5),
            DoneBatch(estMin: 50, checkedRatio: 1),
          ]),
          75);
    });
  });

  group('planner', () {
    test('T4: 五任务总需求超过有效供给', () {
      final result = planTasks(
        now: baseNowMs,
        tasks: [
          for (var index = 0; index < 5; index++)
            task('t$index', est: 900, done: 0),
        ],
      );
      expect(result.overload, isTrue);
      expect(result.overloadMinutes, closeTo(900, 1e-9));
      expect(result.capacityMinutes, 180);
    });

    test('空任务、缺时长、最早开始、非活动和逾期均安全处理', () {
      final empty = planTasks(tasks: const [], now: baseNowMs);
      expect(empty.cards, isEmpty);
      expect(empty.scoredTasks, isEmpty);
      expect(empty.overload, isFalse);

      final result = planTasks(
        now: baseNowMs,
        policy: ModePolicy.balanced,
        tasks: [
          task('missing', est: null),
          task('early', earliestStart: baseNowMs + 1),
          task('inactive', active: false),
          task('overdue', due: DateTime(2026, 12, 4, 9, 59)),
        ],
      );
      expect(result.cards, isEmpty);
      expect(result.scoredTasks, isEmpty);
      expect(result.explanations.length, 4);
    });

    test('未进提前量窗口只计分，balanced 总是进入', () {
      final created = DateTime(2026, 12, 1);
      final due = DateTime(2026, 12, 11);
      final atFortyPercentRemaining = DateTime(2026, 12, 7);
      expect(
          ModePolicy.ddl.isInLeadWindow(
            createdAt: created.millisecondsSinceEpoch,
            dueAt: due.millisecondsSinceEpoch,
            now: atFortyPercentRemaining.millisecondsSinceEpoch,
          ),
          isFalse);
      expect(
          ModePolicy.sprint.isInLeadWindow(
            createdAt: created.millisecondsSinceEpoch,
            dueAt: due.millisecondsSinceEpoch,
            now: atFortyPercentRemaining.millisecondsSinceEpoch,
          ),
          isTrue);
      expect(
          ModePolicy.fragment.isInLeadWindow(
            createdAt: created.millisecondsSinceEpoch,
            dueAt: due.millisecondsSinceEpoch,
            now: atFortyPercentRemaining.millisecondsSinceEpoch,
          ),
          isTrue);
      expect(
          ModePolicy.frontload.isInLeadWindow(
            createdAt: created.millisecondsSinceEpoch,
            dueAt: due.millisecondsSinceEpoch,
            now: atFortyPercentRemaining.millisecondsSinceEpoch,
          ),
          isTrue);
      expect(
          ModePolicy.balanced.isInLeadWindow(
            createdAt: created.millisecondsSinceEpoch,
            dueAt: due.millisecondsSinceEpoch,
            now: atFortyPercentRemaining.millisecondsSinceEpoch,
          ),
          isTrue);

      final held = planTasks(
        now: baseNowMs,
        tasks: [task('held', created: baseNow)],
      );
      expect(held.scoredTasks.single.inLeadWindow, isFalse);
      expect(held.cards, isEmpty);
      expect(parseModePolicy('零敲碎打').mode, PlanMode.fragment);
    });

    test('同分依次按 dueAt、id 排序', () {
      final result = planTasks(
        now: baseNowMs,
        policy: ModePolicy.balanced,
        tasks: [
          task('b', due: DateTime(2026, 12, 6, 12)),
          task('a', due: DateTime(2026, 12, 6, 12)),
          task('z', due: DateTime(2026, 12, 6, 11)),
        ],
      );
      expect(
        result.scoredTasks.map((item) => item.task.id).toList(),
        ['z', 'a', 'b'],
      );
    });

    test('普通候选最多五张，至少一张，文案稳定', () {
      final many = planTasks(
        now: baseNowMs,
        policy: ModePolicy.balanced,
        tasks: [
          for (var index = 0; index < 7; index++)
            task('t$index', est: 60, due: DateTime(2026, 12, 8, 23, 59)),
        ],
      );
      expect(many.cards.length, 5);
      expect(many.totalMinutes, greaterThan(0));
      expect(many.cards.first.explanation, '还剩 5 天 · 需 1.0 小时 · 今日排 15 分钟');
      expect(many.cards.first.why, contains('重要度 3/5'));
      expect(many.cards.first.why, contains('复杂度 3/5'));
      expect(many.cards.first.why, contains('缓冲 1 天'));

      final one = planTasks(
        now: baseNowMs,
        policy: ModePolicy.balanced,
        tasks: [task('one', est: 30)],
      );
      expect(one.cards, hasLength(1));
    });

    test('已有批次占每日配额，同日多 DDL 与做不完标志完整', () {
      final existing = planTasks(
        now: baseNowMs,
        policy: ModePolicy.balanced,
        tasks: [task('existing', est: 180)],
        todayBatches: const [
          TodayBatch(taskId: 'existing', minutes: 45),
          TodayBatch(taskId: 'existing', minutes: 45),
          TodayBatch(taskId: 'existing', minutes: 45),
        ],
      );
      expect(existing.cards.single.newBatchMinutes, isEmpty);
      expect(existing.cards.single.batchCount, 3);
      expect(existing.cards.single.minutes, 135);

      final dueToday = DateTime(2026, 12, 4, 23, 59);
      final deadlines = planTasks(
        now: baseNowMs,
        policy: ModePolicy.balanced,
        tasks: [
          task('d1', est: 600, due: dueToday),
          task('d2', est: 300, due: dueToday),
        ],
      );
      expect(deadlines.hasMultipleDueToday, isTrue);
      expect(deadlines.cards, hasLength(2));
      for (final card in deadlines.cards) {
        expect(card.dueToday, isTrue);
        expect(card.multipleDueToday, isTrue);
        expect(card.hasSameDayDueCluster, isTrue);
        expect(card.forced, isTrue);
        expect(card.urgent, isTrue);
      }
    });

    test('六个强制或已有任务也严格最多五张并保持确定排序', () {
      final dueToday = DateTime(2026, 12, 4, 23, 59);
      final forced = planTasks(
        now: baseNowMs,
        policy: ModePolicy.balanced,
        tasks: [
          for (var index = 0; index < 6; index++)
            task('f$index', est: 900, due: dueToday),
        ],
      );
      expect(forced.cards, hasLength(5));
      expect(
        forced.cards.map((card) => card.taskId),
        ['f0', 'f1', 'f2', 'f3', 'f4'],
      );

      final existing = planTasks(
        now: baseNowMs,
        policy: ModePolicy.balanced,
        tasks: [
          for (var index = 0; index < 6; index++) task('e$index', est: 60),
        ],
        todayBatches: [
          for (var index = 0; index < 6; index++)
            TodayBatch(taskId: 'e$index', minutes: 10),
        ],
      );
      expect(existing.cards, hasLength(5));
      expect(
        existing.cards.map((card) => card.taskId),
        ['e0', 'e1', 'e2', 'e3', 'e4'],
      );
    });

    test('凌晨截止按同一 04:00 业务日保留在今日', () {
      final earlyMorning = DateTime(2026, 12, 5, 1, 30);
      final result = planTasks(
        now: earlyMorning.millisecondsSinceEpoch,
        policy: ModePolicy.balanced,
        tasks: [
          task('overnight', due: DateTime(2026, 12, 4, 23, 59)),
        ],
      );
      expect(result.cards.single.dueToday, isTrue);
      expect(result.cards.single.taskId, 'overnight');
    });
  });

  group('splitter', () {
    test('T6: est50 cap45 均摊为两批 25', () {
      final batches = buildBatches(50, 45);
      expect(batches.map((batch) => batch.minutes).toList(), [25, 25]);
      expect(batches.map((batch) => batch.seq).toList(), [1, 2]);
    });

    test('T9: 改 due 只重排日期，数量、序列和分钟不变', () {
      final original = splitTask(estMin: 100, capMin: 90).batches;
      final first = replanDates(
        batches: original,
        startDate: '2026-12-04',
        dueDate: '2026-12-06',
      );
      final changed = replanDates(
        batches: first,
        startDate: '2026-12-04',
        dueDate: '2026-12-08',
      );
      expect(changed.length, first.length);
      expect(
          changed.map((batch) => batch.seq), first.map((batch) => batch.seq));
      expect(changed.map((batch) => batch.minutes),
          first.map((batch) => batch.minutes));
      expect(changed.map((batch) => batch.plannedDate).toList(),
          isNot(first.map((batch) => batch.plannedDate).toList()));
    });

    test('T10: 720 改 600，保留两完成批并仅重建 400 剩余', () {
      final completed1 = const BatchDraft(
        seq: 1,
        minutes: 100,
        isCompleted: true,
        plannedDate: '2026-12-01',
      );
      final completed2 = const BatchDraft(
        seq: 2,
        minutes: 100,
        isCompleted: true,
        plannedDate: '2026-12-02',
      );
      final original = [
        completed1,
        completed2,
        const BatchDraft(seq: 3, minutes: 260),
        const BatchDraft(seq: 4, minutes: 260),
      ];
      final result = rebuildRemaining(
        batches: original,
        newEstMin: 600,
        capMin: 200,
        originalBatchMin: 200,
        taskBatchCapMin: 300,
      );
      expect(result.where((batch) => batch.isCompleted), hasLength(2));
      expect(identical(result[0], completed1), isTrue);
      expect(identical(result[1], completed2), isTrue);
      expect(
        result.where((batch) => !batch.isCompleted).fold<int>(
              0,
              (sum, batch) => sum + batch.minutes,
            ),
        400,
      );
      expect(result.fold<int>(0, (sum, batch) => sum + batch.minutes), 600);
    });

    test('阶段归一化、五段名称、seq 与整数分钟守恒', () {
      final normalized = normalizeStages(const [
        StageDraft(name: 'A', pct: 1),
        StageDraft(name: 'B', pct: 1),
        StageDraft(name: 'C', pct: 2),
      ]);
      expect(normalized.map((stage) => stage.pct), [.25, .25, .5]);
      expect(normalized.map((stage) => stage.seq), [1, 2, 3]);

      final split = splitTask(estMin: 721, capMin: 90);
      expect(split.stages.map((stage) => stage.name), [
        '明确要求',
        '收集资料',
        '搭框架',
        '主体',
        '检查修改',
      ]);
      expect(
          split.batches.fold<int>(0, (sum, batch) => sum + batch.minutes), 721);
      expect(
          split.stages.fold<int>(0, (sum, stage) => sum + stage.estMin), 721);
      expect(split.batches.map((batch) => batch.seq),
          List<int>.generate(split.batches.length, (index) => index + 1));
      expect(split.batches.every((batch) => batch.minutes <= 90), isTrue);
    });

    test('小余量合并、10 分钟批与均摊增长护栏', () {
      expect(buildBatches(15, 10).single.minutes, 15);
      expect(buildBatches(20, 10).map((batch) => batch.minutes), [10, 10]);

      final grown = rebuildRemaining(
        batches: const [BatchDraft(seq: 1, minutes: 40)],
        newEstMin: 120,
        capMin: 100,
        originalBatchMin: 40,
      );
      expect(grown.map((batch) => batch.minutes), [60, 60]);
      expect(grown.every((batch) => batch.minutes <= 60), isTrue);

      final frozenGrowth = rebuildRemaining(
        batches: const [BatchDraft(seq: 1, minutes: 40)],
        newEstMin: 120,
        capMin: 100,
        originalBatchMin: 40,
        carry: 2,
      );
      expect(frozenGrowth.map((batch) => batch.minutes), [40, 40, 40]);
    });
  });

  group('settle and calibration', () {
    test('T5: carry 0→1→2，第二次后所有剩余批冻结并协商', () {
      final first = settleDay(
        now: DateTime(2026, 12, 4, 4),
        lastSettled: '2026-12-03',
        batches: const [
          SettleBatch(
            id: 'b1',
            taskId: 't1',
            status: SettleBatchStatus.today,
            estMin: 60,
            plannedDate: '2026-12-03',
          ),
          SettleBatch(
            id: 'b2',
            taskId: 't1',
            status: SettleBatchStatus.pending,
            estMin: 60,
            plannedDate: '2026-12-05',
          ),
        ],
      );
      expect(first.batches[0].status, SettleBatchStatus.deferred);
      expect(first.batches[0].carry, 1);
      expect(first.batches[0].plannedDate, '2026-12-05');
      expect(first.taskCarry['t1'], 1);
      expect(first.needsNegotiation, isFalse);

      final second = settleDay(
        now: DateTime(2026, 12, 5, 4),
        lastSettled: first.lastSettled,
        taskCarry: first.taskCarry,
        batches: [
          first.batches[0].copyWith(
            status: SettleBatchStatus.today,
            plannedDate: '2026-12-04',
          ),
          first.batches[1],
        ],
      );
      expect(second.taskCarry['t1'], 2);
      expect(second.needsNegotiation, isTrue);
      expect(
          second.batches
              .every((batch) => batch.status == SettleBatchStatus.frozen),
          isTrue);
    });

    test('T7: 本地 01:30 归前一业务日期，04:00 归新日期', () {
      expect(dateKeyAt04(DateTime(2026, 12, 5, 1, 30)), '2026-12-04');
      expect(dateKeyAt04(DateTime(2026, 12, 5, 4)), '2026-12-05');
      final result = settleDay(
        now: DateTime(2026, 12, 5, 1, 30),
        lastSettled: '2026-12-03',
        batches: const [
          SettleBatch(
            id: 'done',
            taskId: 't',
            status: SettleBatchStatus.done,
            estMin: 30,
            plannedDate: '2026-12-03',
          ),
        ],
      );
      expect(result.lastSettled, '2026-12-04');
      expect(result.missedBatchIds, isEmpty);
    });

    test('T8: 三天未打开只结算一次，同日重复调用完全幂等', () {
      final batches = const [
        SettleBatch(
          id: 'b',
          taskId: 't',
          status: SettleBatchStatus.today,
          estMin: 60,
          plannedDate: '2026-12-04',
        ),
      ];
      final result = settleDay(
        now: DateTime(2026, 12, 7, 10),
        lastSettled: '2026-12-04',
        batches: batches,
      );
      expect(result.batches.single.carry, 1);
      expect(result.taskCarry['t'], 1);

      final repeated = settleDay(
        now: DateTime(2026, 12, 7, 18),
        lastSettled: result.lastSettled,
        taskCarry: result.taskCarry,
        batches: result.batches,
      );
      expect(repeated.settled, isFalse);
      expect(repeated.batches.single.carry, 1);
      expect(repeated.batches.single.status, SettleBatchStatus.deferred);
    });

    test('下一可排日跳过不可用日期，无分母保留 calibration', () {
      final result = settleDay(
        now: DateTime(2026, 12, 5, 10),
        oldCalibration: 1.1,
        unavailableDates: const {'2026-12-06'},
        batches: const [
          SettleBatch(
            id: 'b',
            taskId: 't',
            status: SettleBatchStatus.today,
            estMin: 0,
            plannedDate: '2026-12-04',
          ),
        ],
      );
      expect(result.batches.single.plannedDate, '2026-12-07');
      expect(result.actualRatio, isNull);
      expect(result.calibration, 1.1);
    });

    test('实际勾销比更新 calibration，clamp 与下降提示独立', () {
      final result = settleDay(
        now: DateTime(2026, 12, 5, 10),
        oldCalibration: 1,
        batches: const [
          SettleBatch(
            id: 'b',
            taskId: 't',
            status: SettleBatchStatus.done,
            estMin: 100,
            doneMin: 50,
            plannedDate: '2026-12-04',
          ),
        ],
      );
      expect(result.actualRatio, .5);
      expect(result.calibration, closeTo(.85, 1e-12));
      expect(clampCalibration(.2), .7);
      expect(clampCalibration(2), 1.3);
      expect(shouldPromptCapacityDecline(const [200, 180, 170]), isTrue);
      expect(shouldPromptCapacityDecline(const [200, 190, 195]), isFalse);
      expect(
        shouldPromptCapacityDecline(
          const [100, 90, 80],
          expectedCapacity: 180,
        ),
        isTrue,
      );
      expect(capacityDeclinePrompt(const [200, 180, 170]), isNotNull);
    });
  });
}

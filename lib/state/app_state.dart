import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../ai/parser.dart';
import '../algo/calibration.dart';
import '../algo/learning.dart';
import '../algo/planner.dart';
import '../algo/scorer.dart';
import '../algo/settle.dart';
import '../algo/splitter.dart';
import '../core/clock.dart';
import '../data/db.dart';
import '../data/models/batch.dart';
import '../data/models/profile.dart';
import '../data/models/share.dart';
import '../data/models/stage.dart';
import '../data/models/task.dart';
import '../data/repo/batch_repo.dart';
import '../data/repo/event_repo.dart';
import '../data/repo/profile_repo.dart';
import '../data/repo/task_repo.dart';

class AppState extends ChangeNotifier {
  final AppDatabase database;
  final DateTime Function() clock;
  late final TaskRepo taskRepo = TaskRepo(database);
  late final BatchRepo batchRepo = BatchRepo(database);
  late final ProfileRepo profileRepo = ProfileRepo(database);
  late final EventRepo eventRepo = EventRepo(database);

  Profile profile = const Profile();
  List<Task> tasks = const [];
  List<Batch> batches = const [];
  Map<String, List<BatchCheck>> checks = const {};
  PlandShare? lastShare;
  String? notice;
  bool initialized = false;

  AppState(this.database, {DateTime Function()? clock})
      : clock = clock ?? DateTime.now;

  void initialize() {
    profile = profileRepo.get();
    refresh(notify: false);
    settle();
    initialized = true;
    if (notice == null &&
        tasks.any((task) => task.status == TaskStatus.degraded)) {
      notice = '做不完了。砍掉一部分，还是往后挪？';
    }
    generateToday();
  }

  void refresh({bool notify = true}) {
    tasks = taskRepo.all();
    batches = batchRepo.all();
    final nextChecks = <String, List<BatchCheck>>{};
    for (final batch in batches) {
      nextChecks[batch.id] = taskRepo.checks(batch.id);
    }
    checks = nextChecks;
    profile = profileRepo.get();
    if (notify) notifyListeners();
  }

  Task? taskById(String id) {
    for (final task in tasks) {
      if (task.id == id) return task;
    }
    return taskRepo.byId(id);
  }

  TaskProgress progressOf(Task task) => taskRepo.progress(task);

  ModePolicy policyFor(Task task) {
    try {
      return parseModePolicy(task.modeOverride ?? profile.mode);
    } on ArgumentError {
      return ModePolicy.balanced;
    }
  }

  int batchCapFor(Task task) {
    if (task.batchCapOverride != null) return task.batchCapOverride!;
    if (task.modeOverride != null) return policyFor(task).batchCapMin;
    return profile.maxBatchMin;
  }

  ScoreWeights get profileWeights => ScoreWeights(
        wT: profile.weights['t'] ?? .35,
        wI: profile.weights['i'] ?? .4,
        wC: profile.weights['c'] ?? .25,
      );

  PlanResult computePlan() {
    final now = clock();
    final today = batchRepo.forToday(now);
    final todayIds = today.map((batch) => batch.id).toSet();
    final active = tasks.where((task) => task.status == TaskStatus.active);
    final plannerTasks = <PlannerTask>[];
    final policies = <String, ModePolicy>{};
    final buffers = <String, double>{};
    final caps = <String, int>{};
    for (final task in active) {
      final availableBatches = batches
          .where((batch) =>
              batch.taskId == task.id &&
              !todayIds.contains(batch.id) &&
              (batch.status == BatchStatus.pending ||
                  batch.status == BatchStatus.deferred) &&
              !batch.locked)
          .toList()
        ..sort((a, b) => a.seq.compareTo(b.seq));
      plannerTasks.add(PlannerTask(
        id: task.id,
        title: task.title,
        estMin: task.estMin > 0 ? task.estMin : null,
        doneMin: progressOf(task).doneMin,
        dueAt: task.dueAt,
        createdAt: task.createdAt,
        earliestStart: task.earliestStartAt,
        availableBatchCount: availableBatches.length,
        availableBatchMinutes:
            availableBatches.map((batch) => batch.estMin).toList(growable: false),
        importance: task.importance,
        complexity: task.complexity,
      ));
      policies[task.id] = policyFor(task);
      if (task.bufferOverride != null) buffers[task.id] = task.bufferOverride!;
      caps[task.id] = batchCapFor(task);
    }
    return planTasks(
      tasks: plannerTasks,
      now: now.millisecondsSinceEpoch,
      policy: policyForMode(profile.mode),
      taskPolicies: policies,
      bufferOverrides: buffers,
      batchCapOverrides: caps,
      weightsOverride: profileWeights,
      todayBatches: today
          .map((batch) =>
              TodayBatch(taskId: batch.taskId, minutes: batch.estMin))
          .toList(growable: false),
      capacityMin: probeAdjustedCapacity(businessDay(now).weekday),
      calibration: profile.calibration,
    );
  }

  /// 每周一作为探针日：多给 15% 空间，看用户能不能吃下，用于向上学习。
  int probeAdjustedCapacity(int weekday) {
    final int base = profile.capacityForWeekday(weekday);
    if (weekday != 1) return base;
    return (base * 1.15).round();
  }

  ModePolicy policyForMode(String mode) {
    try {
      return parseModePolicy(mode);
    } on ArgumentError {
      return ModePolicy.balanced;
    }
  }

  /// 将确定性配额落到已有批次，不创建时间块或日历程表。
  void generateToday() {
    refresh(notify: false);
    final key = todayKey(clock());
    final plan = computePlan();
    database.transaction(() {
      database.db.execute('''UPDATE batches SET status='today'
        WHERE planned_date=? AND status IN ('pending','deferred')
        AND task_id IN (SELECT id FROM tasks WHERE status='active')''', [key]);
      for (final card in plan.cards) {
        // 文档给了阶段时间时，先做时间更紧的阶段；没写时间的阶段保持原顺序。
        final stageDue = <String, int>{
          for (final stage in taskRepo.stages(card.taskId))
            if (stage.dueAt != null) stage.id: stage.dueAt!,
        };
        final candidates = taskRepo
            .batches(card.taskId)
            .where((batch) =>
                (batch.status == BatchStatus.pending ||
                    batch.status == BatchStatus.deferred) &&
                !batch.locked)
            .toList()
          ..sort((a, b) {
            final byStage = _stageDeadlineKey(a, stageDue)
                .compareTo(_stageDeadlineKey(b, stageDue));
            return byStage != 0 ? byStage : a.seq.compareTo(b.seq);
          });
        var index = 0;
        for (final _ in card.newBatchMinutes) {
          if (index >= candidates.length) break;
          final batch = candidates[index++];
          database.db.execute(
            "UPDATE batches SET status='today',planned_date=? WHERE id=?",
            [key, batch.id],
          );
        }
      }
    });
    refresh();
  }

  void saveTask(Task value, {List<StageDraft>? stageDrafts}) {
    final existing = taskRepo.byId(value.id);
    if (existing == null) {
      final split = splitTask(
        estMin: value.estMin,
        capMin: batchCapFor(value),
        taskBatchCapMin: batchCapFor(value),
        stageDrafts: stageDrafts,
      );
      final stageIds = <int, String>{};
      final stages = <Stage>[];
      for (final draft in split.stages) {
        final id = newId('stage');
        stageIds[draft.seq] = id;
        stages.add(Stage(
          id: id,
          taskId: value.id,
          seq: draft.seq,
          name: draft.name,
          estMin: draft.estMin,
          dueAt: draft.dueAt,
        ));
      }
      final newBatches = split.batches
          .map((draft) => Batch(
                id: newId('batch'),
                taskId: value.id,
                stageId: stageIds[draft.stageSeq],
                seq: draft.seq,
                estMin: draft.minutes,
              ))
          .toList(growable: false);
      taskRepo.saveNew(value, stages, newBatches);
      eventRepo.add('task_created', {'task_id': value.id});
    } else {
      _updateExistingTask(existing, value, stageDrafts: stageDrafts);
      eventRepo.add('task_updated', {'task_id': value.id});
    }
    refresh(notify: false);
    generateToday();
  }

  void _updateExistingTask(
    Task old,
    Task value, {
    List<StageDraft>? stageDrafts,
  }) {
    final oldCap = batchCapFor(old);
    final newCap = batchCapFor(value);
    final dueOnly = old.dueAt != value.dueAt &&
        old.estMin == value.estMin &&
        oldCap == newCap;
    database.transaction(() {
      taskRepo.update(value);
      final current = taskRepo.batches(value.id);
      if (dueOnly) {
        final drafts = current.map(_toBatchDraft).toList();
        final start = todayKey(clock());
        final due = todayKey(
          DateTime.fromMillisecondsSinceEpoch(value.dueAt),
        );
        final replanned = replanDates(
          batches: drafts,
          startDate: start,
          dueDate: due,
        );
        for (var index = 0; index < current.length; index++) {
          if (current[index].status == BatchStatus.done ||
              current[index].locked) {
            continue;
          }
          database.db.execute(
            'UPDATE batches SET planned_date=? WHERE id=?',
            [replanned[index].plannedDate, current[index].id],
          );
        }
        return;
      }
      if (old.estMin == value.estMin && oldCap == newCap) return;

      final retained = current
          .where((batch) => batch.status == BatchStatus.done || batch.locked)
          .toList();
      final lockedPending = retained
          .where((batch) => batch.status != BatchStatus.done)
          .fold<int>(0, (sum, batch) {
        final batchChecks = checks[batch.id] ?? taskRepo.checks(batch.id);
        final checked = batchChecks.where((item) => item.checked).length;
        final checkedMin = batchChecks.isEmpty
            ? 0
            : (batch.estMin * checked / batchChecks.length).round();
        final remaining = batch.estMin - checkedMin;
        return sum + (remaining > 0 ? remaining : 0);
      });
      final done = progressOf(old).doneMin;
      final remaining =
          (value.estMin - done - lockedPending).clamp(0, value.estMin).toInt();
      final maxSeq = current.fold<int>(
          0, (max, batch) => max > batch.seq ? max : batch.seq);
      final preservedStageDrafts = stageDrafts ??
          taskRepo
              .stages(value.id)
              .where((stage) => !stage.locked)
              .map((stage) => StageDraft(
                    name: stage.name,
                    pct: stage.estMin.toDouble(),
                    dueAt: stage.dueAt,
                  ))
              .toList(growable: false);
      final split = splitTask(
        estMin: remaining,
        capMin: newCap,
        taskBatchCapMin: newCap,
        stageDrafts: preservedStageDrafts,
      );
      taskRepo.deletePendingBatches(value.id);
      database.db.execute('''DELETE FROM stages WHERE task_id=? AND locked=0
        AND id NOT IN (SELECT stage_id FROM batches WHERE stage_id IS NOT NULL)''',
          [value.id]);
      final stageIds = <int, String>{};
      final oldStageSeq = taskRepo
          .stages(value.id)
          .fold<int>(0, (max, stage) => stage.seq > max ? stage.seq : max);
      for (final draft in split.stages) {
        final id = newId('stage');
        stageIds[draft.seq] = id;
        taskRepo.insertStage(Stage(
          id: id,
          taskId: value.id,
          seq: oldStageSeq + draft.seq,
          name: draft.name,
          estMin: draft.estMin,
          dueAt: draft.dueAt,
        ));
      }
      for (final draft in split.batches) {
        taskRepo.insertBatch(Batch(
          id: newId('batch'),
          taskId: value.id,
          stageId: stageIds[draft.stageSeq],
          seq: maxSeq + draft.seq,
          estMin: draft.minutes,
        ));
      }
    });
  }

  static const int _noStageDeadline = 1 << 62;

  int _stageDeadlineKey(Batch batch, Map<String, int> stageDue) {
    final stageId = batch.stageId;
    if (stageId == null) return _noStageDeadline;
    return stageDue[stageId] ?? _noStageDeadline;
  }

  BatchDraft _toBatchDraft(Batch batch) {
    final batchChecks = checks[batch.id] ?? taskRepo.checks(batch.id);
    final ratio = batchChecks.isEmpty
        ? 1.0
        : batchChecks.where((item) => item.checked).length / batchChecks.length;
    return BatchDraft(
      seq: batch.seq,
      stageSeq: 0,
      minutes: batch.estMin,
      plannedDate: batch.plannedDate,
      isCompleted: batch.status == BatchStatus.done,
      doneMin: batch.status == BatchStatus.done
          ? (batch.estMin * ratio).round()
          : null,
      carry: batch.carryCount,
    );
  }

  void deleteTask(String id) {
    taskRepo.delete(id);
    eventRepo.add('task_deleted', {'task_id': id});
    refresh(notify: false);
    generateToday();
  }

  void toggleCheck(BatchCheck check, bool checked) {
    final batch = batchRepo.byId(check.batchId);
    if (batch == null || _batchWriteBlocked(batch, completing: checked)) return;
    database.transaction(() {
      batchRepo.setCheck(check.id, checked);
      final updated = taskRepo.checks(batch.id);
      final allChecked =
          updated.isNotEmpty && updated.every((item) => item.checked);
      if (allChecked && batch.status != BatchStatus.done) {
        database.db.execute(
          "UPDATE batches SET status='done',done_at=? WHERE id=?",
          [clock().millisecondsSinceEpoch, batch.id],
        );
      } else if (!allChecked && batch.status == BatchStatus.done) {
        final status = batch.plannedDate == todayKey(clock())
            ? BatchStatus.today
            : BatchStatus.pending;
        database.db.execute(
          'UPDATE batches SET status=?,done_at=NULL WHERE id=?',
          [status, batch.id],
        );
      }
    });
    _afterBatchChange(batch.taskId);
  }

  void completeBatch(String id, {required bool done}) {
    final batch = batchRepo.byId(id);
    if (batch == null || _batchWriteBlocked(batch, completing: done)) return;
    if ((done && batch.status == BatchStatus.done) ||
        (!done && batch.status != BatchStatus.done)) {
      return;
    }
    batchRepo.complete(
      id,
      clock(),
      done: done,
      fillAllChecks: done,
    );
    eventRepo.add(done ? 'batch_done' : 'batch_reopened', {'batch_id': id});
    _afterBatchChange(batch.taskId);
  }

  bool _batchWriteBlocked(Batch batch, {required bool completing}) {
    final task = taskRepo.byId(batch.taskId);
    if (task == null ||
        task.status == TaskStatus.degraded ||
        task.status == TaskStatus.abandoned ||
        batch.status == BatchStatus.frozen) {
      return true;
    }
    return task.status == TaskStatus.done && completing;
  }

  void _afterBatchChange(String taskId) {
    final task = taskRepo.byId(taskId);
    if (task != null) {
      final progress = taskRepo.progress(task);
      if (progress.remainingMin == 0 && task.status != TaskStatus.done) {
        taskRepo.update(task.copyWith(
          status: TaskStatus.done,
          updatedAt: clock().millisecondsSinceEpoch,
        ));
      } else if (progress.remainingMin > 0 && task.status == TaskStatus.done) {
        taskRepo.update(task.copyWith(
          status: TaskStatus.active,
          updatedAt: clock().millisecondsSinceEpoch,
        ));
      }
    }
    refresh(notify: false);
    generateToday();
  }

  void setBatchLocked(String id, bool locked) {
    batchRepo.setLocked(id, locked);
    refresh();
  }

  void addCheck(String batchId, String label) {
    if (label.trim().isEmpty) return;
    final batch = batchRepo.byId(batchId);
    if (batch == null ||
        batch.status == BatchStatus.done ||
        _batchWriteBlocked(batch, completing: true)) {
      return;
    }
    batchRepo.addCheck(batchId, label.trim());
    refresh();
  }

  void saveProfile(Profile value) {
    profileRepo.save(value);
    refresh();
    generateToday();
  }


  /// 用今天勾掉的批次反推他更看重什么，把权重往那边挪一点。
  void _learnWeightsFromToday(DateTime now) {
    final int dayStart = DateTime(now.year, now.month, now.day)
            .subtract(const Duration(hours: 4))
            .millisecondsSinceEpoch;
    final Map<String, Task> byId = {for (final t in tasks) t.id: t};
    final samples = <WeightSample>[];
    for (final batch in batches) {
      if (batch.status != BatchStatus.done) continue;
      final int? doneAt = batch.doneAt;
      if (doneAt == null || doneAt < dayStart) continue;
      final Task? task = byId[batch.taskId];
      if (task == null) continue;
      final double daysLeft = ((task.dueAt - now.millisecondsSinceEpoch) / 86400000)
          .clamp(0, 30)
          .toDouble();
      samples.add(WeightSample(
        urgency: (1 - daysLeft / 30).clamp(0, 1).toDouble(),
        importance: task.importance / 5,
        complexity: task.complexity / 5,
      ));
    }
    if (samples.isEmpty) return;
    // 从库里取最新一行，避免覆盖刚写进去的 calibrate / stall_days
    final current = profileRepo.get();
    final next = learnWeights(current.weights, samples);
    profileRepo.save(current.copyWith(weights: next));
  }

  void settle() {
    final now = clock();
    final today = todayKey(now);
    if (profile.lastSettledDate == today) return;
    final settleBatches = batches.map((batch) {
      final batchChecks = checks[batch.id] ?? const <BatchCheck>[];
      final ratio = batchChecks.isEmpty
          ? (batch.status == BatchStatus.done ? 1.0 : 0.0)
          : batchChecks.where((item) => item.checked).length /
              batchChecks.length;
      return SettleBatch(
        id: batch.id,
        taskId: batch.taskId,
        status: _settleStatus(batch.status),
        estMin: batch.estMin,
        doneMin: (batch.estMin * ratio).round(),
        carry: batch.carryCount,
        plannedDate: batch.plannedDate,
      );
    }).toList(growable: false);
    final result = settleDay(
      now: now,
      batches: settleBatches,
      lastSettled: profile.lastSettledDate,
      taskCarry: {for (final task in tasks) task.id: task.taskCarry},
      oldCalibration: profile.calibration,
      stallDays: profile.stallDays,
      isProbe: businessDay(now).weekday == 1,
    );
    if (!result.settled) return;
    database.transaction(() {
      for (final updated in result.batches) {
        database.db.execute(
          'UPDATE batches SET status=?,carry_count=?,planned_date=? WHERE id=?',
          [
            _batchStatus(updated.status),
            updated.carry,
            updated.plannedDate,
            updated.id
          ],
        );
      }
      for (final task in tasks) {
        if (task.status == TaskStatus.done ||
            task.status == TaskStatus.abandoned) {
          continue;
        }
        final carry = result.taskCarry[task.id] ?? task.taskCarry;
        final isOverdue = isOverdueAt04(task.dueAt, now);
        final status = carry >= 2
            ? TaskStatus.degraded
            : isOverdue
                ? TaskStatus.overdue
                : task.status;
        if (carry != task.taskCarry || status != task.status) {
          database.db.execute(
            'UPDATE tasks SET task_carry=?,status=?,updated_at=? WHERE id=?',
            [carry, status, now.millisecondsSinceEpoch, task.id],
          );
        }
      }
      profileRepo.save(profile.copyWith(
        calibration: result.calibration,
        stallDays: result.stallDays,
        lastSettledDate: today,
      ));
      eventRepo.add('daily_settled', {
        'date': today,
        'missed': result.missedBatchIds.length,
        'frozen': result.frozenBatchIds.length,
        'actual_ratio': result.actualRatio,
        'calibration': result.calibration,
      });
    });
    _learnWeightsFromToday(now);
    if (result.stallNegotiation) {
      notice = '已经三天没开始了。要不要先砍小一点，从十分钟开始？';
    } else if (result.missedBatchIds.isNotEmpty) {
      notice = result.needsNegotiation ? '做不完了。砍掉一部分，还是往后挪？' : '昨天那批没动，摊到今天了。';
    }
    _updateCapacityDeclineNotice();
    refresh(notify: false);
    generateToday();
  }

  SettleBatchStatus _settleStatus(String status) {
    switch (status) {
      case BatchStatus.today:
        return SettleBatchStatus.today;
      case BatchStatus.done:
        return SettleBatchStatus.done;
      case BatchStatus.deferred:
        return SettleBatchStatus.deferred;
      case BatchStatus.frozen:
        return SettleBatchStatus.frozen;
      case BatchStatus.skipped:
        return SettleBatchStatus.skipped;
      default:
        return SettleBatchStatus.pending;
    }
  }

  String _batchStatus(SettleBatchStatus status) {
    switch (status) {
      case SettleBatchStatus.today:
        return BatchStatus.today;
      case SettleBatchStatus.done:
        return BatchStatus.done;
      case SettleBatchStatus.deferred:
        return BatchStatus.deferred;
      case SettleBatchStatus.frozen:
        return BatchStatus.frozen;
      case SettleBatchStatus.skipped:
        return BatchStatus.skipped;
      case SettleBatchStatus.pending:
        return BatchStatus.pending;
    }
  }

  void _updateCapacityDeclineNotice() {
    final events = eventRepo
        .recent(limit: 30)
        .where((event) => event['type'] == 'daily_settled')
        .map((event) {
          try {
            final payload =
                jsonDecode(event['payload'] as String? ?? '{}') as Map;
            return (payload['actual_ratio'] as num?)?.toDouble();
          } catch (_) {
            return null;
          }
        })
        .whereType<double>()
        .toList()
        .reversed
        .toList();
    final prompt = capacityDeclinePrompt(events);
    if (prompt != null) notice = '最近状态不太好，先把目标调低一点？';
  }

  void clearNotice() {
    notice = null;
    notifyListeners();
  }

  /// Replaces business data with one of the three deterministic demo snapshots.
  /// API configuration and consent stay untouched.
  void loadDemoData(int day) {
    if (day != 1 && day != 3 && day != 5) {
      throw ArgumentError.value(day, 'day', '仅支持第 1、3、5 天演示');
    }
    final now = clock();
    final key = todayKey(now);
    database.transaction(() {
      database.db.execute('DELETE FROM checks');
      database.db.execute('DELETE FROM batches');
      database.db.execute('DELETE FROM stages');
      database.db.execute('DELETE FROM tasks');
      database.db.execute('DELETE FROM events');
      profileRepo.save(profile.copyWith(
        onboardingDone: true,
        dailyCapacityMin: 180,
        mode: 'balanced',
        bufferRatio: .25,
        maxBatchMin: 45,
        calibration: day == 1 ? 1 : (day == 3 ? .95 : .9),
        lastSettledDate: key,
      ));
    });
    refresh(notify: false);

    Task demoTask({
      required String title,
      required int estMin,
      required int dueInDays,
      required int importance,
      required int complexity,
      String? detail,
      bool collab = false,
    }) {
      final timestamp = now.millisecondsSinceEpoch;
      return Task(
        id: newId('task'),
        title: title,
        detail: detail,
        dueAt: endOfDay(now.add(Duration(days: dueInDays))).millisecondsSinceEpoch,
        importance: importance,
        complexity: complexity,
        estMin: estMin,
        createdAt: timestamp,
        updatedAt: timestamp,
        isCollab: collab,
      );
    }

    final paper = demoTask(
      title: '近代史论文',
      estMin: 720,
      dueInDays: 20,
      importance: 5,
      complexity: 5,
      detail: '完成资料整理、提纲、正文与格式检查。',
      collab: true,
    );
    final math = demoTask(
      title: '高数习题册',
      estMin: 180,
      dueInDays: day >= 3 ? 1 : 4,
      importance: 4,
      complexity: 3,
      detail: '第 4 章到第 6 章，按章节完成。',
    );
    final english = demoTask(
      title: '英语阅读报告',
      estMin: 90,
      dueInDays: day >= 5 ? 0 : 7,
      importance: 3,
      complexity: 2,
      detail: '读完指定文章并写一页摘要。',
    );
    saveTask(paper);
    saveTask(math);
    saveTask(english);

    if (day >= 3) {
      final paperBatches = taskRepo.batches(paper.id);
      if (paperBatches.isNotEmpty) {
        completeBatch(paperBatches.first.id, done: true);
      }
      final mathBatches = taskRepo.batches(math.id);
      if (mathBatches.isNotEmpty) {
        database.transaction(() {
          database.db.execute(
            "UPDATE batches SET status='frozen' WHERE task_id=?",
            [math.id],
          );
          database.db.execute(
            "UPDATE tasks SET status='degraded',task_carry=2 WHERE id=?",
            [math.id],
          );
        });
      }
    }

    if (day >= 5) {
      final batches = taskRepo.batches(english.id);
      for (var index = 0; index < batches.length - 1; index++) {
        completeBatch(batches[index].id, done: true);
      }
      final remaining = taskRepo
          .batches(english.id)
          .where((batch) => batch.status != BatchStatus.done)
          .toList(growable: false);
      if (remaining.isNotEmpty) {
        database.db.execute(
          "UPDATE batches SET status='today',planned_date=? WHERE id=?",
          [key, remaining.first.id],
        );
      }
    }

    notice = day == 1
        ? '演示数据：第 1 天。三件事，先开始一件。'
        : day == 3
            ? '做不完了。砍掉一部分，还是往后挪？'
            : '演示数据：第 5 天。最后一天，只剩这一批。';
    eventRepo.add('demo_loaded', {'day': day});
    refresh(notify: false);
    generateToday();
  }

  void negotiateCutScope(String taskId, double factor) {
    final task = taskById(taskId);
    if (task == null) return;
    final done = progressOf(task).doneMin;
    final target =
        (task.estMin * factor).round().clamp(done, task.estMin).toInt();
    saveTask(task.copyWith(
      estMin: target,
      status: TaskStatus.active,
      taskCarry: 0,
      updatedAt: clock().millisecondsSinceEpoch,
    ));
    _unfreeze(taskId);
    eventRepo
        .add('negotiate_cut_scope', {'task_id': taskId, 'est_min': target});
  }

  void negotiateLowerStandard(String taskId) {
    final task = taskById(taskId);
    if (task == null) return;
    final cap = (batchCapFor(task) * .7).round().clamp(10, batchCapFor(task));
    saveTask(task.copyWith(
      batchCapOverride: cap,
      status: TaskStatus.active,
      taskCarry: 0,
      updatedAt: clock().millisecondsSinceEpoch,
    ));
    _unfreeze(taskId);
    eventRepo.add('negotiate_lower_standard', {'task_id': taskId, 'cap': cap});
  }

  void negotiatePostpone(String taskId, DateTime newDue) {
    final task = taskById(taskId);
    if (task == null || !newDue.isAfter(clock())) return;
    saveTask(task.copyWith(
      dueAt: newDue.millisecondsSinceEpoch,
      status: TaskStatus.active,
      taskCarry: 0,
      updatedAt: clock().millisecondsSinceEpoch,
    ));
    _unfreeze(taskId);
    eventRepo.add('negotiate_postpone',
        {'task_id': taskId, 'due_at': newDue.millisecondsSinceEpoch});
  }

  void abandonTask(String taskId) {
    final task = taskById(taskId);
    if (task == null) return;
    taskRepo.update(task.copyWith(
      status: TaskStatus.abandoned,
      updatedAt: clock().millisecondsSinceEpoch,
    ));
    eventRepo.add('task_abandoned', {'task_id': taskId});
    refresh(notify: false);
    if (!tasks.any((item) => item.status == TaskStatus.degraded)) {
      notice = null;
    }
    generateToday();
  }

  void _unfreeze(String taskId) {
    database.transaction(() {
      database.db.execute(
        "UPDATE batches SET status='pending',carry_count=0 WHERE task_id=? AND status IN ('frozen','deferred','today')",
        [taskId],
      );
      database.db.execute(
        "UPDATE tasks SET status='active',task_carry=0,updated_at=? WHERE id=?",
        [clock().millisecondsSinceEpoch, taskId],
      );
    });
    refresh(notify: false);
    if (!tasks.any((task) => task.status == TaskStatus.degraded)) {
      notice = null;
    }
    generateToday();
  }

  Task importAiDraft(AiTaskDraft draft, {required DateTime dueAt}) {
    final now = clock().millisecondsSinceEpoch;
    final task = Task(
      id: newId('task'),
      title: draft.title,
      detail: draft.detail,
      note: '估时 ${draft.estMinHours}–${draft.estMaxHours} 小时。${draft.estBasis}',
      dueAt: dueAt.millisecondsSinceEpoch,
      importance: draft.importance,
      complexity: draft.complexity,
      estMin: ((draft.estMinHours + draft.estMaxHours) * 30).round(),
      estSource: 'model',
      aiAssist: true,
      createdAt: now,
      updatedAt: now,
    );
    saveTask(
      task,
      stageDrafts: draft.stages
          .map((stage) => StageDraft(
                name: stage.name,
                pct: stage.pct,
                dueAt: stage.dueAt?.millisecondsSinceEpoch,
              ))
          .toList(growable: false),
    );
    return task;
  }

  String exportBackup() {
    final allStages = tasks
        .expand((task) => taskRepo.stages(task.id))
        .toList(growable: false);
    final allChecks = batches
        .expand((batch) => taskRepo.checks(batch.id))
        .toList(growable: false);
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'pland_backup',
      'version': 1,
      'exported_at': clock().millisecondsSinceEpoch,
      'profile': profile.toMap(),
      'tasks': tasks.map((task) => task.toMap()).toList(),
      'stages': allStages.map((stage) => stage.toMap()).toList(),
      'batches': batches.map((batch) => batch.toMap()).toList(),
      'checks': allChecks.map((check) => check.toMap()).toList(),
      'events': eventRepo.recent(limit: 10000),
    });
  }

  void importBackup(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map ||
        decoded['format'] != 'pland_backup' ||
        decoded['version'] != 1) {
      throw const FormatException('不是受支持的 PLand 备份文件');
    }
    final rawTasks = decoded['tasks'] as List? ?? const [];
    final rawStages = decoded['stages'] as List? ?? const [];
    final rawBatches = decoded['batches'] as List? ?? const [];
    final rawChecks = decoded['checks'] as List? ?? const [];
    final importedTasks = rawTasks
        .map((item) => Task.fromMap((item as Map).cast<String, Object?>()))
        .toList();
    final importedStages = rawStages
        .map((item) => Stage.fromMap((item as Map).cast<String, Object?>()))
        .toList();
    final importedBatches = rawBatches
        .map((item) => Batch.fromMap((item as Map).cast<String, Object?>()))
        .toList();
    final importedChecks = rawChecks
        .map(
            (item) => BatchCheck.fromMap((item as Map).cast<String, Object?>()))
        .toList();
    final importedProfile = decoded['profile'] is Map
        ? Profile.fromMap((decoded['profile'] as Map).cast<String, Object?>())
        : const Profile();
    database.transaction(() {
      database.db.execute('DELETE FROM checks');
      database.db.execute('DELETE FROM batches');
      database.db.execute('DELETE FROM stages');
      database.db.execute('DELETE FROM tasks');
      database.db.execute('DELETE FROM events');
      for (final task in importedTasks) {
        taskRepo.insert(task);
      }
      for (final stage in importedStages) {
        taskRepo.insertStage(stage);
      }
      for (final batch in importedBatches) {
        taskRepo.insertBatch(batch, withDefaultCheck: false);
      }
      for (final check in importedChecks) {
        database.db.execute(
          'INSERT INTO checks(id,batch_id,seq,label,checked) VALUES(?,?,?,?,?)',
          [
            check.id,
            check.batchId,
            check.seq,
            check.label,
            check.checked ? 1 : 0
          ],
        );
      }
      profileRepo.save(importedProfile);
    });
    refresh(notify: false);
    generateToday();
  }

  String exportShare(String groupName) {
    final collab = tasks.where((task) => task.isCollab).toList();
    final members = collab.map((task) {
      final progress = progressOf(task);
      return ShareMember(
        id: task.collabId ?? task.id,
        name: task.title,
        doneMin: progress.doneMin,
        estMin: progress.estMin,
      );
    }).toList(growable: false);
    final share = PlandShare(
      groupName: groupName.trim().isEmpty ? '小组快照' : groupName.trim(),
      exportedAt: clock().millisecondsSinceEpoch,
      members: members,
      tasks: collab.map((task) => task.toMap()).toList(growable: false),
    );
    lastShare = share;
    return const JsonEncoder.withIndent('  ').convert(share.toJson());
  }

  void importShare(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map) throw const FormatException('不是受支持的 .pland 文件');
    lastShare = PlandShare.fromJson(decoded.cast<String, Object?>());
    notifyListeners();
  }

  @override
  void dispose() {
    database.close();
    super.dispose();
  }
}

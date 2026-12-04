import '../../core/clock.dart';
import '../db.dart';
import '../models/batch.dart';

class BatchRepo {
  final AppDatabase database;

  const BatchRepo(this.database);

  List<Batch> all() => database.db
      .select('SELECT * FROM batches ORDER BY planned_date,seq')
      .map((row) => Batch.fromMap(Map<String, Object?>.from(row)))
      .toList(growable: false);

  Batch? byId(String id) {
    final rows = database.db.select('SELECT * FROM batches WHERE id=?', [id]);
    return rows.isEmpty
        ? null
        : Batch.fromMap(Map<String, Object?>.from(rows.first));
  }

  List<Batch> forTask(String taskId) => database.db
      .select('SELECT * FROM batches WHERE task_id=? ORDER BY seq', [taskId])
      .map((row) => Batch.fromMap(Map<String, Object?>.from(row)))
      .toList(growable: false);

  List<Batch> forToday(DateTime now) {
    final key = todayKey(now);
    return database.db
        .select("""SELECT * FROM batches
          WHERE status='today'
             OR (planned_date=? AND status IN ('pending','deferred','done'))
          ORDER BY seq""", [key])
        .map((row) => Batch.fromMap(Map<String, Object?>.from(row)))
        .toList(growable: false);
  }

  void update(Batch batch) => database.db.execute(
        '''UPDATE batches SET stage_id=?,seq=?,est_min=?,planned_date=?,status=?,
          carry_count=?,locked=?,done_at=? WHERE id=?''',
        [
          batch.stageId,
          batch.seq,
          batch.estMin,
          batch.plannedDate,
          batch.status,
          batch.carryCount,
          batch.locked ? 1 : 0,
          batch.doneAt,
          batch.id
        ],
      );

  void setLocked(String id, bool locked) => database.db.execute(
        'UPDATE batches SET locked=? WHERE id=?',
        [locked ? 1 : 0, id],
      );

  void setCheck(String checkId, bool checked) => database.db.execute(
        'UPDATE checks SET checked=? WHERE id=?',
        [checked ? 1 : 0, checkId],
      );

  void complete(
    String id,
    DateTime now, {
    required bool done,
    bool fillAllChecks = false,
  }) {
    final batch = byId(id);
    if (batch == null) return;
    database.transaction(() {
      if (done && fillAllChecks) {
        database.db.execute(
          'UPDATE checks SET checked=1 WHERE batch_id=?',
          [id],
        );
      }
      if (!done) {
        database.db.execute(
          'UPDATE checks SET checked=0 WHERE batch_id=?',
          [id],
        );
      }
      final reopenStatus = batch.plannedDate == todayKey(now)
          ? BatchStatus.today
          : BatchStatus.pending;
      database.db.execute(
        'UPDATE batches SET status=?,done_at=? WHERE id=?',
        [
          done ? BatchStatus.done : reopenStatus,
          done ? now.millisecondsSinceEpoch : null,
          id
        ],
      );
    });
  }

  void addCheck(String batchId, String label) {
    final rows = database.db.select(
      'SELECT COALESCE(MAX(seq),0) FROM checks WHERE batch_id=?',
      [batchId],
    );
    final seq = (rows.first.columnAt(0) as int) + 1;
    database.db.execute(
      'INSERT INTO checks(id,batch_id,seq,label,checked) VALUES(?,?,?,?,0)',
      [newId('check'), batchId, seq, label],
    );
  }

  void clearTodayFlags(String date) => database.db.execute(
        "UPDATE batches SET status='pending' WHERE status='today' AND planned_date<>?",
        [date],
      );

  void replacePlanDates(String taskId, Map<String, String?> dates) {
    database.transaction(() {
      for (final entry in dates.entries) {
        database.db.execute(
          "UPDATE batches SET planned_date=? WHERE id=? AND status!='done' AND locked=0",
          [entry.value, entry.key],
        );
      }
    });
  }
}

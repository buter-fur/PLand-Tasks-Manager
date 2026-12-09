import '../db.dart';
import '../models/batch.dart';
import '../models/stage.dart';
import '../models/task.dart';

class TaskProgress {
  final int estMin;
  final int doneMin;

  const TaskProgress({required this.estMin, required this.doneMin});

  double get value =>
      estMin <= 0 ? 0 : (doneMin / estMin).clamp(0, 1).toDouble();
  int get remainingMin => (estMin - doneMin).clamp(0, estMin).toInt();
}

class TaskRepo {
  final AppDatabase database;

  const TaskRepo(this.database);

  List<Task> all() => database.db
      .select('SELECT * FROM tasks ORDER BY created_at DESC')
      .map((row) => Task.fromMap(Map<String, Object?>.from(row)))
      .toList(growable: false);

  Task? byId(String id) {
    final rows = database.db.select('SELECT * FROM tasks WHERE id = ?', [id]);
    return rows.isEmpty
        ? null
        : Task.fromMap(Map<String, Object?>.from(rows.first));
  }

  void insert(Task task) {
    database.db.execute(
      '''INSERT INTO tasks(
        id,title,detail,note,due_at,importance,complexity,est_min,est_source,
        ai_assist,earliest_start_at,is_collab,collab_id,mode_override,
        buffer_override,batch_cap_override,status,task_carry,created_at,updated_at
      ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)''',
      [
        task.id,
        task.title,
        task.detail,
        task.note,
        task.dueAt,
        task.importance,
        task.complexity,
        task.estMin,
        task.estSource,
        task.aiAssist ? 1 : 0,
        task.earliestStartAt,
        task.isCollab ? 1 : 0,
        task.collabId,
        task.modeOverride,
        task.bufferOverride,
        task.batchCapOverride,
        task.status,
        task.taskCarry,
        task.createdAt,
        task.updatedAt,
      ],
    );
  }

  void update(Task task) {
    database.db.execute(
      '''UPDATE tasks SET title=?,detail=?,note=?,due_at=?,importance=?,complexity=?,
        est_min=?,est_source=?,ai_assist=?,earliest_start_at=?,is_collab=?,collab_id=?,
        mode_override=?,buffer_override=?,batch_cap_override=?,status=?,task_carry=?,
        updated_at=? WHERE id=?''',
      [
        task.title,
        task.detail,
        task.note,
        task.dueAt,
        task.importance,
        task.complexity,
        task.estMin,
        task.estSource,
        task.aiAssist ? 1 : 0,
        task.earliestStartAt,
        task.isCollab ? 1 : 0,
        task.collabId,
        task.modeOverride,
        task.bufferOverride,
        task.batchCapOverride,
        task.status,
        task.taskCarry,
        task.updatedAt,
        task.id,
      ],
    );
  }

  void delete(String id) =>
      database.db.execute('DELETE FROM tasks WHERE id = ?', [id]);

  List<Stage> stages(String taskId) => database.db
      .select('SELECT * FROM stages WHERE task_id=? ORDER BY seq', [taskId])
      .map((row) => Stage.fromMap(Map<String, Object?>.from(row)))
      .toList(growable: false);

  List<Batch> batches(String taskId) => database.db
      .select('SELECT * FROM batches WHERE task_id=? ORDER BY seq', [taskId])
      .map((row) => Batch.fromMap(Map<String, Object?>.from(row)))
      .toList(growable: false);

  List<BatchCheck> checks(String batchId) => database.db
      .select('SELECT * FROM checks WHERE batch_id=? ORDER BY seq', [batchId])
      .map((row) => BatchCheck.fromMap(Map<String, Object?>.from(row)))
      .toList(growable: false);

  List<BatchCheck> checksForTask(String taskId) => database.db
      .select('''SELECT c.* FROM checks c JOIN batches b ON b.id=c.batch_id
        WHERE b.task_id=? ORDER BY b.seq,c.seq''', [taskId])
      .map((row) => BatchCheck.fromMap(Map<String, Object?>.from(row)))
      .toList(growable: false);

  TaskProgress progress(Task task) {
    final batches = this.batches(task.id);
    var done = 0.0;
    for (final batch in batches) {
      final checks = this.checks(batch.id);
      if (checks.isEmpty) {
        if (batch.status == BatchStatus.done) done += batch.estMin;
      } else {
        final checked = checks.where((item) => item.checked).length;
        done += batch.estMin * checked / checks.length;
      }
    }
    return TaskProgress(estMin: task.estMin, doneMin: done.round());
  }

  void saveNew(Task task, List<Stage> stages, List<Batch> batches) {
    database.transaction(() {
      insert(task);
      for (final stage in stages) {
        database.db.execute(
          'INSERT INTO stages(id,task_id,seq,name,est_min,locked,due_at) VALUES(?,?,?,?,?,?,?)',
          [
            stage.id,
            stage.taskId,
            stage.seq,
            stage.name,
            stage.estMin,
            stage.locked ? 1 : 0,
            stage.dueAt,
          ],
        );
      }
      for (final batch in batches) {
        _insertBatch(batch);
        database.db.execute(
          'INSERT INTO checks(id,batch_id,seq,label,checked) VALUES(?,?,?,?,0)',
          [newId('check'), batch.id, 1, '完成这一批'],
        );
      }
    });
  }

  void insertStage(Stage stage) => database.db.execute(
        'INSERT INTO stages(id,task_id,seq,name,est_min,locked,due_at) VALUES(?,?,?,?,?,?,?)',
        [
          stage.id,
          stage.taskId,
          stage.seq,
          stage.name,
          stage.estMin,
          stage.locked ? 1 : 0,
          stage.dueAt,
        ],
      );

  void insertBatch(Batch batch, {bool withDefaultCheck = true}) {
    _insertBatch(batch);
    if (withDefaultCheck) {
      database.db.execute(
        'INSERT INTO checks(id,batch_id,seq,label,checked) VALUES(?,?,?,?,0)',
        [newId('check'), batch.id, 1, '完成这一批'],
      );
    }
  }

  void _insertBatch(Batch batch) => database.db.execute(
        '''INSERT INTO batches(id,task_id,stage_id,seq,est_min,planned_date,status,
          carry_count,locked,done_at) VALUES(?,?,?,?,?,?,?,?,?,?)''',
        [
          batch.id,
          batch.taskId,
          batch.stageId,
          batch.seq,
          batch.estMin,
          batch.plannedDate,
          batch.status,
          batch.carryCount,
          batch.locked ? 1 : 0,
          batch.doneAt
        ],
      );

  void deletePendingBatches(String taskId) => database.db.execute(
        "DELETE FROM batches WHERE task_id=? AND status!='done' AND locked=0",
        [taskId],
      );
}

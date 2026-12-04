const Object _unset = Object();

abstract final class BatchStatus {
  static const pending = 'pending';
  static const today = 'today';
  static const done = 'done';
  static const deferred = 'deferred';
  static const skipped = 'skipped';
  static const frozen = 'frozen';
}

class Batch {
  final String id;
  final String taskId;
  final String? stageId;
  final int seq;
  final int estMin;
  final String? plannedDate;
  final String status;
  final int carryCount;
  final bool locked;
  final int? doneAt;

  const Batch({
    required this.id,
    required this.taskId,
    required this.seq,
    required this.estMin,
    this.stageId,
    this.plannedDate,
    this.status = BatchStatus.pending,
    this.carryCount = 0,
    this.locked = false,
    this.doneAt,
  });

  factory Batch.fromMap(Map<String, Object?> map) => Batch(
        id: map['id']! as String,
        taskId: map['task_id']! as String,
        stageId: map['stage_id'] as String?,
        seq: map['seq']! as int,
        estMin: map['est_min']! as int,
        plannedDate: map['planned_date'] as String?,
        status: map['status']! as String,
        carryCount: map['carry_count']! as int,
        locked: map['locked'] == 1,
        doneAt: map['done_at'] as int?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'task_id': taskId,
        'stage_id': stageId,
        'seq': seq,
        'est_min': estMin,
        'planned_date': plannedDate,
        'status': status,
        'carry_count': carryCount,
        'locked': locked ? 1 : 0,
        'done_at': doneAt,
      };

  Batch copyWith({
    int? seq,
    int? estMin,
    Object? stageId = _unset,
    Object? plannedDate = _unset,
    String? status,
    int? carryCount,
    bool? locked,
    Object? doneAt = _unset,
  }) =>
      Batch(
        id: id,
        taskId: taskId,
        stageId: identical(stageId, _unset) ? this.stageId : stageId as String?,
        seq: seq ?? this.seq,
        estMin: estMin ?? this.estMin,
        plannedDate: identical(plannedDate, _unset)
            ? this.plannedDate
            : plannedDate as String?,
        status: status ?? this.status,
        carryCount: carryCount ?? this.carryCount,
        locked: locked ?? this.locked,
        doneAt: identical(doneAt, _unset) ? this.doneAt : doneAt as int?,
      );
}

class BatchCheck {
  final String id;
  final String batchId;
  final int seq;
  final String label;
  final bool checked;

  const BatchCheck({
    required this.id,
    required this.batchId,
    required this.seq,
    required this.label,
    this.checked = false,
  });

  factory BatchCheck.fromMap(Map<String, Object?> map) => BatchCheck(
        id: map['id']! as String,
        batchId: map['batch_id']! as String,
        seq: map['seq']! as int,
        label: map['label']! as String,
        checked: map['checked'] == 1,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'batch_id': batchId,
        'seq': seq,
        'label': label,
        'checked': checked ? 1 : 0,
      };
}

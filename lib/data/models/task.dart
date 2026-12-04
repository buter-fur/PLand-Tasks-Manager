const Object _unset = Object();

abstract final class TaskStatus {
  static const draft = 'draft';
  static const unscheduled = 'unscheduled';
  static const active = 'active';
  static const overdue = 'overdue';
  static const degraded = 'degraded';
  static const done = 'done';
  static const abandoned = 'abandoned';
}

class Task {
  final String id;
  final String title;
  final String? detail;
  final String? note;
  final int dueAt;
  final int importance;
  final int complexity;
  final int estMin;
  final String estSource;
  final bool aiAssist;
  final int? earliestStartAt;
  final bool isCollab;
  final String? collabId;
  final String? modeOverride;
  final double? bufferOverride;
  final int? batchCapOverride;
  final String status;
  final int taskCarry;
  final int createdAt;
  final int updatedAt;

  const Task({
    required this.id,
    required this.title,
    required this.dueAt,
    required this.importance,
    required this.complexity,
    required this.estMin,
    required this.createdAt,
    required this.updatedAt,
    this.detail,
    this.note,
    this.estSource = 'manual',
    this.aiAssist = false,
    this.earliestStartAt,
    this.isCollab = false,
    this.collabId,
    this.modeOverride,
    this.bufferOverride,
    this.batchCapOverride,
    this.status = TaskStatus.active,
    this.taskCarry = 0,
  });

  factory Task.fromMap(Map<String, Object?> map) => Task(
        id: map['id']! as String,
        title: map['title']! as String,
        detail: map['detail'] as String?,
        note: map['note'] as String?,
        dueAt: map['due_at']! as int,
        importance: map['importance']! as int,
        complexity: map['complexity']! as int,
        estMin: map['est_min']! as int,
        estSource: map['est_source']! as String,
        aiAssist: map['ai_assist'] == 1,
        earliestStartAt: map['earliest_start_at'] as int?,
        isCollab: map['is_collab'] == 1,
        collabId: map['collab_id'] as String?,
        modeOverride: map['mode_override'] as String?,
        bufferOverride: (map['buffer_override'] as num?)?.toDouble(),
        batchCapOverride: map['batch_cap_override'] as int?,
        status: map['status']! as String,
        taskCarry: map['task_carry']! as int,
        createdAt: map['created_at']! as int,
        updatedAt: map['updated_at']! as int,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'detail': detail,
        'note': note,
        'due_at': dueAt,
        'importance': importance,
        'complexity': complexity,
        'est_min': estMin,
        'est_source': estSource,
        'ai_assist': aiAssist ? 1 : 0,
        'earliest_start_at': earliestStartAt,
        'is_collab': isCollab ? 1 : 0,
        'collab_id': collabId,
        'mode_override': modeOverride,
        'buffer_override': bufferOverride,
        'batch_cap_override': batchCapOverride,
        'status': status,
        'task_carry': taskCarry,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  Task copyWith({
    String? title,
    Object? detail = _unset,
    Object? note = _unset,
    int? dueAt,
    int? importance,
    int? complexity,
    int? estMin,
    String? estSource,
    bool? aiAssist,
    Object? earliestStartAt = _unset,
    bool? isCollab,
    Object? collabId = _unset,
    Object? modeOverride = _unset,
    Object? bufferOverride = _unset,
    Object? batchCapOverride = _unset,
    String? status,
    int? taskCarry,
    int? updatedAt,
  }) =>
      Task(
        id: id,
        title: title ?? this.title,
        detail: identical(detail, _unset) ? this.detail : detail as String?,
        note: identical(note, _unset) ? this.note : note as String?,
        dueAt: dueAt ?? this.dueAt,
        importance: importance ?? this.importance,
        complexity: complexity ?? this.complexity,
        estMin: estMin ?? this.estMin,
        estSource: estSource ?? this.estSource,
        aiAssist: aiAssist ?? this.aiAssist,
        earliestStartAt: identical(earliestStartAt, _unset)
            ? this.earliestStartAt
            : earliestStartAt as int?,
        isCollab: isCollab ?? this.isCollab,
        collabId:
            identical(collabId, _unset) ? this.collabId : collabId as String?,
        modeOverride: identical(modeOverride, _unset)
            ? this.modeOverride
            : modeOverride as String?,
        bufferOverride: identical(bufferOverride, _unset)
            ? this.bufferOverride
            : bufferOverride as double?,
        batchCapOverride: identical(batchCapOverride, _unset)
            ? this.batchCapOverride
            : batchCapOverride as int?,
        status: status ?? this.status,
        taskCarry: taskCarry ?? this.taskCarry,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

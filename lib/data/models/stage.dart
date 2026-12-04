class Stage {
  final String id;
  final String taskId;
  final int seq;
  final String name;
  final int estMin;
  final bool locked;

  const Stage({
    required this.id,
    required this.taskId,
    required this.seq,
    required this.name,
    required this.estMin,
    this.locked = false,
  });

  factory Stage.fromMap(Map<String, Object?> map) => Stage(
        id: map['id']! as String,
        taskId: map['task_id']! as String,
        seq: map['seq']! as int,
        name: map['name']! as String,
        estMin: map['est_min']! as int,
        locked: map['locked'] == 1,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'task_id': taskId,
        'seq': seq,
        'name': name,
        'est_min': estMin,
        'locked': locked ? 1 : 0,
      };
}

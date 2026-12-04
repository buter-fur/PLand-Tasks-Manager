class ShareMember {
  final String id;
  final String name;
  final int doneMin;
  final int estMin;

  const ShareMember({
    required this.id,
    required this.name,
    this.doneMin = 0,
    this.estMin = 0,
  });

  double get progress =>
      estMin <= 0 ? 0 : (doneMin / estMin).clamp(0, 1).toDouble();

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'done_min': doneMin,
        'est_min': estMin,
      };

  factory ShareMember.fromJson(Map<String, Object?> json) => ShareMember(
        id: json['id']! as String,
        name: json['name']! as String,
        doneMin: (json['done_min'] as num?)?.toInt() ?? 0,
        estMin: (json['est_min'] as num?)?.toInt() ?? 0,
      );
}

class PlandShare {
  final String groupName;
  final int exportedAt;
  final List<ShareMember> members;
  final List<Map<String, Object?>> tasks;

  const PlandShare({
    required this.groupName,
    required this.exportedAt,
    this.members = const [],
    this.tasks = const [],
  });

  Map<String, Object?> toJson() => {
        'format': 'pland',
        'version': 1,
        'group_name': groupName,
        'exported_at': exportedAt,
        'members': members.map((member) => member.toJson()).toList(),
        'tasks': tasks,
      };

  factory PlandShare.fromJson(Map<String, Object?> json) {
    if (json['format'] != 'pland' || json['version'] != 1) {
      throw const FormatException('不是受支持的 .pland 文件');
    }
    final rawMembers = json['members'] as List? ?? const [];
    final rawTasks = json['tasks'] as List? ?? const [];
    return PlandShare(
      groupName: json['group_name'] as String? ?? '小组快照',
      exportedAt: (json['exported_at'] as num?)?.toInt() ?? 0,
      members: rawMembers
          .whereType<Map>()
          .map((item) => ShareMember.fromJson(item.cast<String, Object?>()))
          .toList(growable: false),
      tasks: rawTasks
          .whereType<Map>()
          .map((item) => item.cast<String, Object?>())
          .toList(growable: false),
    );
  }
}

import 'dart:convert';

import '../db.dart';

class EventRepo {
  final AppDatabase database;

  const EventRepo(this.database);

  void add(String type, [Map<String, Object?> payload = const {}]) {
    database.db.execute(
      'INSERT INTO events(id,type,payload,at) VALUES(?,?,?,?)',
      [
        newId('event'),
        type,
        jsonEncode(payload),
        DateTime.now().millisecondsSinceEpoch
      ],
    );
  }

  List<Map<String, Object?>> recent({int limit = 100}) => database.db
      .select('SELECT * FROM events ORDER BY at DESC LIMIT ?', [limit])
      .map(Map<String, Object?>.from)
      .toList(growable: false);
}

import 'dart:math';

import 'package:sqlite3/common.dart';

import 'db_opener_native.dart'
    if (dart.library.js_interop) 'db_opener_web.dart' as opener;

class AppDatabase {
  final CommonDatabase db;

  AppDatabase._(this.db) {
    db.execute('PRAGMA foreign_keys = ON');
    _migrate();
  }

  static Future<AppDatabase> open() async =>
      AppDatabase._(await opener.openPersistentDatabase());

  static AppDatabase inMemory() => AppDatabase._(opener.openMemoryDatabase());

  void _migrate() {
    var version = db.select('PRAGMA user_version').first.columnAt(0) as int;
    if (version < 1) {
      db.execute('''
        CREATE TABLE IF NOT EXISTS tasks (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          detail TEXT,
          note TEXT,
          due_at INTEGER NOT NULL,
          importance INTEGER NOT NULL CHECK (importance BETWEEN 1 AND 5),
          complexity INTEGER NOT NULL CHECK (complexity BETWEEN 1 AND 5),
          est_min INTEGER NOT NULL CHECK (est_min > 0),
          est_source TEXT NOT NULL DEFAULT 'manual',
          ai_assist INTEGER NOT NULL DEFAULT 0,
          earliest_start_at INTEGER,
          is_collab INTEGER NOT NULL DEFAULT 0,
          collab_id TEXT,
          mode_override TEXT,
          buffer_override REAL,
          batch_cap_override INTEGER,
          status TEXT NOT NULL,
          task_carry INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS stages (
          id TEXT PRIMARY KEY,
          task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
          seq INTEGER NOT NULL, name TEXT NOT NULL,
          est_min INTEGER NOT NULL, locked INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE IF NOT EXISTS batches (
          id TEXT PRIMARY KEY,
          task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
          stage_id TEXT REFERENCES stages(id) ON DELETE CASCADE,
          seq INTEGER NOT NULL, est_min INTEGER NOT NULL,
          planned_date TEXT,
          status TEXT NOT NULL,
          carry_count INTEGER NOT NULL DEFAULT 0,
          locked INTEGER NOT NULL DEFAULT 0,
          done_at INTEGER
        );
        CREATE TABLE IF NOT EXISTS checks (
          id TEXT PRIMARY KEY,
          batch_id TEXT NOT NULL REFERENCES batches(id) ON DELETE CASCADE,
          seq INTEGER NOT NULL, label TEXT NOT NULL,
          checked INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE IF NOT EXISTS profile (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          daily_capacity_min INTEGER NOT NULL DEFAULT 180,
          weekday_json TEXT, mode TEXT NOT NULL DEFAULT 'balanced',
          weights_json TEXT NOT NULL DEFAULT '{"t":0.35,"i":0.4,"c":0.25}',
          buffer_ratio REAL NOT NULL DEFAULT 0.25,
          max_batch_min INTEGER NOT NULL DEFAULT 45,
          calibration REAL NOT NULL DEFAULT 1.0,
          onboarding_done INTEGER NOT NULL DEFAULT 0,
          model_consent INTEGER NOT NULL DEFAULT 0,
          api_base TEXT, api_model TEXT,
          last_settled_date TEXT
        );
        CREATE TABLE IF NOT EXISTS events (
          id TEXT PRIMARY KEY, type TEXT NOT NULL, payload TEXT, at INTEGER NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_batches_task ON batches(task_id, seq);
        CREATE INDEX IF NOT EXISTS idx_batches_plan ON batches(planned_date, status);
        CREATE INDEX IF NOT EXISTS idx_checks_batch ON checks(batch_id, seq);
        INSERT OR IGNORE INTO profile(id) VALUES(1);
        PRAGMA user_version = 1;
      ''');
      version = 1;
    }
    if (version < 2) {
      _migrateTo2();
      version = 2;
    }
    if (version < 3) {
      db.execute("ALTER TABLE profile ADD COLUMN stall_days INTEGER NOT NULL DEFAULT 0");
      db.execute('PRAGMA user_version = 3');
      version = 3;
    }
    if (version < 4) {
      db.execute('ALTER TABLE stages ADD COLUMN due_at INTEGER');
      db.execute('PRAGMA user_version = 4');
      version = 4;
    }
  }

  void _migrateTo2() {
    db.execute("ALTER TABLE profile ADD COLUMN theme_mode TEXT NOT NULL DEFAULT 'system'");
    db.execute('PRAGMA user_version = 2');
  }

  T transaction<T>(T Function() action) {
    db.execute('BEGIN IMMEDIATE');
    try {
      final result = action();
      db.execute('COMMIT');
      return result;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void close() => db.dispose();
}

int _idSequence = 0;
final _random = Random();

String newId(String prefix) {
  _idSequence = (_idSequence + 1) & 0xffff;
  final time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final random = _random.nextInt(0xffffff).toRadixString(36).padLeft(5, '0');
  return '${prefix}_${time}_${_idSequence.toRadixString(36)}_$random';
}

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'reminder.dart';

/// Reminders are stored on the phone only (SQLite). No server needed.
class ReminderDb {
  static Database? _db;

  static Future<Database> get db async => _db ??= await openDatabase(
        p.join(await getDatabasesPath(), 'neatly.db'),
        version: 1,
        onCreate: (d, v) => d.execute('''
          CREATE TABLE reminders(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            notes TEXT,
            start_at INTEGER NOT NULL,
            repeat TEXT NOT NULL,
            interval_hours INTEGER NOT NULL DEFAULT 1,
            weekdays TEXT NOT NULL DEFAULT '',
            enabled INTEGER NOT NULL DEFAULT 1
          )
        '''),
      );

  static Future<List<Reminder>> all() async {
    final rows = await (await db).query('reminders', orderBy: 'start_at ASC');
    return rows.map(Reminder.fromMap).toList();
  }

  static Future<Reminder> save(Reminder r) async {
    final d = await db;
    if (r.id == null) {
      r.id = await d.insert('reminders', r.toMap());
    } else {
      await d.update('reminders', r.toMap(), where: 'id = ?', whereArgs: [r.id]);
    }
    return r;
  }

  static Future<void> delete(int id) async =>
      (await db).delete('reminders', where: 'id = ?', whereArgs: [id]);
}

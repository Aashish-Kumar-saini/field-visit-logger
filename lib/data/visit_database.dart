import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

class VisitDatabase {
  static const table = 'visits';
  Future<Database>? _opening;

  Future<Database> get connection => _opening ??= _open();

  Future<Database> _open() async {
    try {
      return await openDatabase(
        path.join(await getDatabasesPath(), 'fieldtrack.db'),
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE visits (
              id TEXT NOT NULL PRIMARY KEY,
              shop_name TEXT NOT NULL,
              outcome TEXT NOT NULL,
              note TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              sync_status TEXT NOT NULL,
              retry_count INTEGER NOT NULL,
              last_attempt_at INTEGER,
              next_retry_at INTEGER
            )
          ''');
          await db.execute(
            'CREATE INDEX visits_created_at ON visits(created_at)',
          );
          await db.execute(
            'CREATE INDEX visits_queue ON visits(sync_status, next_retry_at)',
          );
        },
      );
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<void> close() async {
    final opening = _opening;
    if (opening == null) return;

    final Database db;
    try {
      db = await opening;
    } catch (_) {
      // A failed open already reports to its callers and leaves no handle.
      return;
    }
    await db.close();
    _opening = null;
  }
}

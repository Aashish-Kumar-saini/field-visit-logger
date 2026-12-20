import 'dart:async';

import 'package:sqflite/sqflite.dart';

import 'visit.dart';
import 'visit_database.dart';

abstract interface class SyncQueue {
  Future<void> recoverInterrupted();
  Future<List<VisitModel>> readyVisits(DateTime now, {required bool manual});
  Future<DateTime?> nextRetryAt();
  Future<void> updateSync(VisitModel visit);
}

class VisitRepository implements SyncQueue {
  VisitRepository(this._database);

  final VisitDatabase _database;
  final _changes = StreamController<void>.broadcast();

  Stream<void> get changes => _changes.stream;

  Future<void> insert(VisitModel visit) async {
    final db = await _database.connection;
    try {
      await db.insert(VisitDatabase.table, visit.toMap());
    } on DatabaseException catch (error) {
      // Repeating the same draft keeps the first committed row intact.
      if (!error.isUniqueConstraintError('visits.id')) rethrow;
    }
    _notifyChanged();
  }

  Future<List<VisitModel>> visitsOn(DateTime day) async {
    final localDay = day.toLocal();
    final start = DateTime(localDay.year, localDay.month, localDay.day);
    final end = DateTime(localDay.year, localDay.month, localDay.day + 1);
    final db = await _database.connection;
    final rows = await db.query(
      VisitDatabase.table,
      where: 'created_at >= ? AND created_at < ?',
      whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(VisitModel.fromMap).toList(growable: false);
  }

  @override
  Future<List<VisitModel>> readyVisits(
    DateTime now, {
    required bool manual,
  }) async {
    final db = await _database.connection;
    final rows = await db.query(
      VisitDatabase.table,
      where: manual
          ? 'sync_status IN (?, ?)'
          : 'sync_status = ? OR (sync_status = ? '
                'AND (next_retry_at IS NULL OR next_retry_at <= ?))',
      whereArgs: [
        SyncStatus.pending.name,
        SyncStatus.failed.name,
        if (!manual) now.millisecondsSinceEpoch,
      ],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(VisitModel.fromMap).toList(growable: false);
  }

  @override
  Future<DateTime?> nextRetryAt() async {
    final db = await _database.connection;
    final rows = await db.query(
      VisitDatabase.table,
      columns: ['next_retry_at'],
      where: 'sync_status = ? AND next_retry_at IS NOT NULL',
      whereArgs: [SyncStatus.failed.name],
      orderBy: 'next_retry_at ASC',
      limit: 1,
    );
    return rows.isEmpty
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            rows.single['next_retry_at'] as int,
          );
  }

  @override
  Future<void> recoverInterrupted() async {
    final db = await _database.connection;
    final count = await db.update(
      VisitDatabase.table,
      {'sync_status': SyncStatus.pending.name, 'next_retry_at': null},
      where: 'sync_status = ?',
      whereArgs: [SyncStatus.syncing.name],
    );
    if (count > 0) _notifyChanged();
  }

  @override
  Future<void> updateSync(VisitModel visit) async {
    final db = await _database.connection;
    final count = await db.update(
      VisitDatabase.table,
      visit.syncColumns(),
      where: 'id = ?',
      whereArgs: [visit.id],
    );
    if (count != 1) throw StateError('The queued visit could not be updated.');
    _notifyChanged();
  }

  void _notifyChanged() {
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> close() async {
    await _changes.close();
    await _database.close();
  }
}

import 'dart:async';

import 'package:field_visit_logger/data/sync_service.dart';
import 'package:field_visit_logger/data/visit.dart';
import 'package:field_visit_logger/data/visit_api.dart';
import 'package:field_visit_logger/data/visit_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late _MemoryQueue queue;
  late _TestClock clock;
  late FakeApiService api;
  late SyncService service;
  late bool online;

  setUp(() {
    clock = _TestClock(DateTime(2026, 12, 20, 10));
    queue = _MemoryQueue([_visit('visit-1', clock.now)]);
    api = FakeApiService(latency: Duration.zero);
    online = true;
  });

  SyncService start({
    VisitApi? usingApi,
    Duration timeout = const Duration(seconds: 10),
  }) {
    service = SyncService(
      queue: queue,
      api: usingApi ?? api,
      canSync: () => online,
      now: () => clock.now,
      scheduleTimer: clock.schedule,
      requestTimeout: timeout,
    );
    return service;
  }

  test(
    'a pending visit is synced using its UUID as the idempotency key',
    () async {
      final visit = queue.rows.values.single;
      final submittedKeys = <String>[];
      addTearDown(
        start(
          usingApi: _CallbackApi((payload, key) async {
            submittedKeys.add(key);
            expect(queue.rows[key]?.syncStatus, SyncStatus.syncing);
            await api.submit(
              payload,
              idempotencyKey: key,
              timeout: const Duration(seconds: 10),
            );
          }),
        ).close,
      );

      await service.requestSync();
      await service.requestSync();
      await api.submit(
        visit,
        idempotencyKey: visit.id,
        timeout: const Duration(seconds: 10),
      );

      final stored = queue.rows[visit.id]!;
      expect(submittedKeys, [visit.id]);
      expect(stored.syncStatus, SyncStatus.synced);
      expect(stored.lastAttemptAt, clock.now);
      expect(stored.retryCount, 0);
      expect(stored.nextRetryAt, isNull);
      expect(api.acceptedCount, 1);
    },
  );

  test(
    'an API failure persists a retry and the timer retries when due',
    () async {
      api = FakeApiService(latency: Duration.zero, failuresPerVisit: 1);
      addTearDown(start().close);
      await service.requestSync();

      final failed = queue.rows.values.single;
      expect(failed.syncStatus, SyncStatus.failed);
      expect(failed.retryCount, 1);
      expect(failed.nextRetryAt, clock.now.add(const Duration(seconds: 5)));
      expect(api.acceptedCount, 0);

      clock.advance(const Duration(seconds: 4));
      await service.requestSync();
      expect(queue.rows.values.single.syncStatus, SyncStatus.failed);

      clock.advance(const Duration(seconds: 1));
      expect(clock.fired, 1);
      expect(service.activity.value, SyncActivity.working);
      await service.requestSync(); // Joins the worker started by the timer.
      final synced = queue.rows.values.single;
      expect(synced.syncStatus, SyncStatus.synced);
      expect(synced.retryCount, 1);
      expect(synced.nextRetryAt, isNull);
      expect(api.acceptedCount, 1);
    },
  );

  test(
    'restart respects stored retry deadlines and syncs overdue rows',
    () async {
      api = FakeApiService(latency: Duration.zero, failuresPerVisit: 1);
      final firstRun = start();
      await firstRun.requestSync();
      await firstRun.close();

      // A new worker, API and repository load exactly what was stored on disk.
      queue = _MemoryQueue(
        queue.rows.values.map((row) => VisitModel.fromMap(row.toMap())),
      );
      api = FakeApiService(latency: Duration.zero);
      final secondRun = start();
      await secondRun.requestSync();
      expect(api.acceptedCount, 0);
      expect(queue.rows.values.single.syncStatus, SyncStatus.failed);
      await secondRun.close();

      clock.advance(const Duration(seconds: 6));
      expect(clock.fired, 0);
      addTearDown(start().close);
      await service.requestSync();
      expect(queue.rows.values.single.syncStatus, SyncStatus.synced);
      expect(api.acceptedCount, 1);
    },
  );

  test(
    'recovers an interrupted older visit offline and syncs after reconnect',
    () async {
      final interrupted =
          _visit('older', clock.now.subtract(const Duration(days: 2))).copyWith(
            syncStatus: SyncStatus.syncing,
            retryCount: 2,
            lastAttemptAt: clock.now,
          );
      queue = _MemoryQueue([interrupted]);
      online = false;
      addTearDown(start().close);
      await service.requestSync();

      expect(queue.rows['older']?.syncStatus, SyncStatus.pending);
      expect(queue.rows['older']?.retryCount, 2);
      expect(api.acceptedCount, 0);

      online = true;
      await service.requestSync();
      expect(queue.rows['older']?.syncStatus, SyncStatus.synced);
    },
  );

  test('manual sync can retry a failed visit before its deadline', () async {
    api = FakeApiService(latency: Duration.zero, failuresPerVisit: 1);
    addTearDown(start().close);
    await service.requestSync();
    expect(queue.rows.values.single.syncStatus, SyncStatus.failed);

    await service.requestSync(manual: true);
    expect(queue.rows.values.single.syncStatus, SyncStatus.synced);
    expect(clock.fired, 0);
    expect(clock.timer?.isActive, isFalse);
  });

  test('repeated manual taps do not bypass a newly written deadline', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    var attempts = 0;
    addTearDown(
      start(
        usingApi: _CallbackApi((_, _) async {
          attempts++;
          if (attempts == 1) started.complete();
          await release.future;
          throw const FakeApiException();
        }),
      ).close,
    );

    final first = service.requestSync(manual: true);
    await started.future;
    final second = service.requestSync(manual: true);
    release.complete();
    await first;
    await second;
    expect(attempts, 1);
    expect(queue.rows.values.single.syncStatus, SyncStatus.failed);
    expect(clock.timer?.isActive, isTrue);
  });

  test(
    'overlapping triggers share a worker and pick up visits added during sync',
    () async {
      final firstStarted = Completer<void>();
      final releaseFirst = Completer<void>();
      final submittedKeys = <String>[];
      addTearDown(
        start(
          usingApi: _CallbackApi((_, key) async {
            submittedKeys.add(key);
            if (key == 'visit-1') {
              firstStarted.complete();
              await releaseFirst.future;
            }
          }),
        ).close,
      );

      final first = service.requestSync();
      await firstStarted.future;
      queue.rows['visit-2'] = _visit('visit-2', clock.now);
      final overlapping = service.requestSync(manual: true);
      expect(identical(first, overlapping), isTrue);
      expect(submittedKeys, ['visit-1']);

      releaseFirst.complete();
      await overlapping;
      expect(submittedKeys, ['visit-1', 'visit-2']);
      expect(
        queue.rows.values.map((row) => row.syncStatus),
        everyElement(SyncStatus.synced),
      );
    },
  );

  testWidgets(
    'a timed-out request leaves no late acceptance and persists a retry',
    (tester) async {
      api = FakeApiService(latency: const Duration(seconds: 20));
      addTearDown(start(timeout: const Duration(seconds: 1)).close);
      final syncing = service.requestSync();
      await tester.pump();
      expect(queue.rows.values.single.syncStatus, SyncStatus.syncing);
      await tester.pump(const Duration(seconds: 1));
      await syncing;

      final visit = queue.rows.values.single;
      expect(visit.syncStatus, SyncStatus.failed);
      expect(visit.retryCount, 1);
      expect(visit.nextRetryAt, clock.now.add(const Duration(seconds: 5)));

      await tester.pump(const Duration(seconds: 20));
      expect(api.acceptedCount, 0);
    },
  );

  test(
    'a disconnect while marking syncing restores the previous state',
    () async {
      queue.onUpdate = (visit) {
        if (visit.syncStatus == SyncStatus.syncing) online = false;
      };
      addTearDown(start().close);
      await service.requestSync();

      final pending = queue.rows.values.single;
      expect(pending.syncStatus, SyncStatus.pending);
      expect(pending.lastAttemptAt, isNull);
      expect(pending.retryCount, 0);
      expect(api.acceptedCount, 0);

      queue.onUpdate = null;
      online = true;
      await service.requestSync();
      expect(queue.rows.values.single.syncStatus, SyncStatus.synced);
      expect(api.acceptedCount, 1);
    },
  );

  test('a failed row missing its deadline is eligible on startup', () async {
    final queued = queue.rows.values.single;
    queue.rows[queued.id] = queued.copyWith(syncStatus: SyncStatus.failed);
    addTearDown(start().close);
    await service.requestSync();
    expect(queue.rows.values.single.syncStatus, SyncStatus.synced);
  });

  test(
    'a failed local acknowledgement retries with the same accepted ID',
    () async {
      final submittedKeys = <String>[];
      queue.onUpdate = (row) {
        if (row.syncStatus == SyncStatus.synced) {
          queue.onUpdate = null;
          throw StateError('Simulated failed SQLite update');
        }
      };
      addTearDown(
        start(
          usingApi: _CallbackApi((visit, key) async {
            submittedKeys.add(key);
            await api.submit(
              visit,
              idempotencyKey: key,
              timeout: const Duration(seconds: 10),
            );
          }),
        ).close,
      );

      await service.requestSync();
      expect(service.activity.value, SyncActivity.storageError);
      expect(queue.rows.values.single.syncStatus, SyncStatus.syncing);
      expect(api.acceptedCount, 1);

      clock.advance(const Duration(seconds: 5));
      expect(clock.fired, 1);
      await service.requestSync();
      expect(queue.rows.values.single.syncStatus, SyncStatus.synced);
      expect(submittedKeys, ['visit-1', 'visit-1']);
      expect(api.acceptedCount, 1);
    },
  );

  test('retry delay doubles and is capped for a long outage', () {
    final policy = RetryPolicy();
    expect(policy.delayFor(1), const Duration(seconds: 5));
    expect(policy.delayFor(2), const Duration(seconds: 10));
    expect(policy.delayFor(1000), const Duration(minutes: 5));
  });
}

VisitModel _visit(String id, DateTime time) => VisitModel(
  id: id,
  shopName: 'Corner Market',
  outcome: VisitOutcome.successful,
  note: 'Spoke to the manager.',
  createdAt: time,
);

class _MemoryQueue implements SyncQueue {
  _MemoryQueue(Iterable<VisitModel> visits)
    : rows = {for (final visit in visits) visit.id: visit};

  final Map<String, VisitModel> rows;
  void Function(VisitModel)? onUpdate;

  @override
  Future<void> recoverInterrupted() async {
    rows.updateAll(
      (id, row) => row.syncStatus == SyncStatus.syncing
          ? row.copyWith(syncStatus: SyncStatus.pending, clearNextRetryAt: true)
          : row,
    );
  }

  @override
  Future<List<VisitModel>> readyVisits(
    DateTime now, {
    required bool manual,
  }) async => rows.values
      .where(
        (row) =>
            row.syncStatus == SyncStatus.pending ||
            (row.syncStatus == SyncStatus.failed &&
                (manual || row.nextRetryAt?.isAfter(now) != true)),
      )
      .toList();

  @override
  Future<DateTime?> nextRetryAt() async {
    final deadlines =
        rows.values
            .where((row) => row.syncStatus == SyncStatus.failed)
            .map((row) => row.nextRetryAt)
            .whereType<DateTime>()
            .toList()
          ..sort();
    return deadlines.firstOrNull;
  }

  @override
  Future<void> updateSync(VisitModel visit) async {
    onUpdate?.call(visit);
    rows[visit.id] = visit;
  }
}

class _CallbackApi implements VisitApi {
  _CallbackApi(this.submitVisit);

  final Future<void> Function(VisitModel, String) submitVisit;

  @override
  Future<void> submit(
    VisitModel visit, {
    required String idempotencyKey,
    required Duration timeout,
  }) => submitVisit(visit, idempotencyKey);
}

class _TestClock {
  _TestClock(this.now);

  DateTime now;
  _TestTimer? timer;
  int fired = 0;

  Timer schedule(Duration delay, void Function() callback) =>
      timer = _TestTimer(now.add(delay), callback);

  void advance(Duration duration) {
    now = now.add(duration);
    final scheduled = timer;
    if (scheduled != null &&
        scheduled.isActive &&
        !scheduled.deadline.isAfter(now)) {
      scheduled.fire();
      fired++;
    }
  }
}

class _TestTimer implements Timer {
  _TestTimer(this.deadline, this.callback);

  final DateTime deadline;
  final void Function() callback;

  @override
  bool isActive = true;
  @override
  int tick = 0;

  @override
  void cancel() => isActive = false;

  void fire() {
    isActive = false;
    tick++;
    callback();
  }
}

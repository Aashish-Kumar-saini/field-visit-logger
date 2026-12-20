import 'dart:async';

import 'package:flutter/foundation.dart';

import 'visit.dart';
import 'visit_api.dart';
import 'visit_repository.dart';

enum SyncActivity { idle, working, storageError }

class RetryPolicy {
  RetryPolicy({
    this.initialDelay = const Duration(seconds: 5),
    this.maximumDelay = const Duration(minutes: 5),
  }) : assert(initialDelay > Duration.zero),
       assert(maximumDelay >= initialDelay);

  final Duration initialDelay;
  final Duration maximumDelay;

  Duration delayFor(int failures) {
    var delay = initialDelay;
    for (
      var attempt = 1;
      attempt < failures && delay < maximumDelay;
      attempt++
    ) {
      delay *= 2;
    }
    return delay > maximumDelay ? maximumDelay : delay;
  }
}

class SyncService {
  SyncService({
    required this._queue,
    required this._api,
    required this._canSync,
    DateTime Function()? now,
    Timer Function(Duration, void Function())? scheduleTimer,
    RetryPolicy? retryPolicy,
    this.requestTimeout = const Duration(seconds: 10),
    this.storageRetryDelay = const Duration(seconds: 5),
  }) : _now = now ?? DateTime.now,
       _scheduleTimer = scheduleTimer ?? Timer.new,
       retryPolicy = retryPolicy ?? RetryPolicy();

  final SyncQueue _queue;
  final VisitApi _api;
  final bool Function() _canSync;
  final DateTime Function() _now;
  final Timer Function(Duration, void Function()) _scheduleTimer;
  final RetryPolicy retryPolicy;
  final Duration requestTimeout;
  final Duration storageRetryDelay;
  final _activity = ValueNotifier(SyncActivity.idle);

  ValueListenable<SyncActivity> get activity => _activity;

  Timer? _retryTimer;
  Future<void>? _running;
  bool _requested = false;
  bool _manualRequested = false;
  bool _manualHandled = false;
  bool _needsRecovery = true;
  bool _closed = false;

  Future<void> requestSync({bool manual = false}) {
    if (_closed) return Future.value();
    _retryTimer?.cancel();
    _requested = true;
    _manualRequested |= manual && !_manualHandled;

    final running = _running;
    if (running != null) return running;

    // Publish the shared future before notifying listeners or running any work.
    final completion = Completer<void>();
    _running = completion.future;
    unawaited(_run(completion));
    return completion.future;
  }

  Future<void> _run(Completer<void> completion) async {
    var settledActivity = SyncActivity.idle;
    _activity.value = SyncActivity.working;
    try {
      if (_needsRecovery) {
        await _queue.recoverInterrupted();
        _needsRecovery = false;
      }

      while (_requested && !_closed) {
        final manual = _manualRequested;
        _requested = false;
        _manualRequested = false;
        if (!_canSync()) break;
        _manualHandled |= manual;

        final visits = await _queue.readyVisits(_now(), manual: manual);
        for (final visit in visits) {
          if (_closed || !_canSync()) break;
          await _attempt(visit);
        }

        if (_closed || !_canSync() || _requested) continue;
        final nextRetry = await _queue.nextRetryAt();
        if (nextRetry != null && !_requested && _canSync()) {
          _scheduleRetry(nextRetry.difference(_now()));
        }
      }
    } catch (error, stack) {
      // A failed write may have left a committed syncing row behind.
      _needsRecovery = true;
      _scheduleRetry(storageRetryDelay);
      debugPrint('FieldTrack storage sync error: $error');
      debugPrintStack(stackTrace: stack);
      settledActivity = SyncActivity.storageError;
    } finally {
      _manualHandled = false;
      _running = null;
      _activity.value = settledActivity;
      completion.complete();
    }
  }

  Future<void> _attempt(VisitModel visit) async {
    final attempt = visit.copyWith(
      syncStatus: SyncStatus.syncing,
      lastAttemptAt: _now(),
      clearNextRetryAt: true,
    );
    await _queue.updateSync(attempt);
    if (_closed || !_canSync()) {
      // The connection changed while the syncing marker was being committed.
      await _queue.updateSync(visit);
      return;
    }

    try {
      await _api.submit(
        attempt,
        idempotencyKey: visit.id,
        timeout: requestTimeout,
      );
    } on Exception {
      final failures = visit.retryCount + 1;
      await _queue.updateSync(
        attempt.copyWith(
          syncStatus: SyncStatus.failed,
          retryCount: failures,
          nextRetryAt: _now().add(retryPolicy.delayFor(failures)),
        ),
      );
      return;
    }

    await _queue.updateSync(attempt.copyWith(syncStatus: SyncStatus.synced));
  }

  void _scheduleRetry(Duration delay) {
    if (_closed) return;
    _retryTimer?.cancel();
    _retryTimer = _scheduleTimer(
      delay.isNegative ? Duration.zero : delay,
      () => unawaited(requestSync()),
    );
  }

  Future<void> close() async {
    _closed = true;
    _retryTimer?.cancel();
    await _running;
    _activity.dispose();
  }
}

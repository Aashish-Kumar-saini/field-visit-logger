import 'dart:async';

import 'visit.dart';

abstract interface class VisitApi {
  /// Stops waiting and releases client-side request resources at [timeout].
  Future<void> submit(
    VisitModel visit, {
    required String idempotencyKey,
    required Duration timeout,
  });
}

class FakeApiService implements VisitApi {
  FakeApiService({
    this.latency = const Duration(milliseconds: 650),
    this.failuresPerVisit = 0,
  }) : assert(failuresPerVisit >= 0);

  final Duration latency;
  final int failuresPerVisit;
  final _failures = <String, int>{};
  final _accepted = <String>{};

  int get acceptedCount => _accepted.length;

  @override
  Future<void> submit(
    VisitModel visit, {
    required String idempotencyKey,
    required Duration timeout,
  }) async {
    if (idempotencyKey != visit.id) {
      throw ArgumentError('The idempotency key must match the visit ID.');
    }
    if (latency > timeout) {
      await Future<void>.delayed(timeout);
      throw TimeoutException(
        'Simulated request exceeded its deadline',
        timeout,
      );
    }
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (_accepted.contains(idempotencyKey)) return;

    final failures = _failures[idempotencyKey] ?? 0;
    if (failures < failuresPerVisit) {
      _failures[idempotencyKey] = failures + 1;
      throw const FakeApiException();
    }
    _failures.remove(idempotencyKey);
    _accepted.add(idempotencyKey);
  }
}

class FakeApiException implements Exception {
  const FakeApiException();

  @override
  String toString() => 'Simulated API failure';
}

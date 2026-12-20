import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

enum NetworkStatus { checking, online, offline, unknown }

class NetworkMonitor {
  NetworkMonitor() {
    _subscription = _connectivity.onConnectivityChanged.listen(
      (results) {
        _revision++;
        _update(results);
      },
      onError: (Object error) {
        _revision++;
        _status.value = NetworkStatus.unknown;
      },
    );
  }

  static const _checkTimeout = Duration(seconds: 3);
  final _connectivity = Connectivity();
  final _status = ValueNotifier(NetworkStatus.checking);
  late final StreamSubscription<List<ConnectivityResult>> _subscription;
  int _revision = 0;
  bool _closed = false;

  ValueListenable<NetworkStatus> get status => _status;
  bool get canSync =>
      _status.value == NetworkStatus.online ||
      _status.value == NetworkStatus.unknown;

  Future<void> refresh() async {
    final revision = ++_revision;
    try {
      final results = await _connectivity.checkConnectivity().timeout(
        _checkTimeout,
      );
      if (!_closed && revision == _revision) _update(results);
    } on Exception {
      if (!_closed && revision == _revision) {
        _status.value = NetworkStatus.unknown;
      }
    }
  }

  void _update(List<ConnectivityResult> results) {
    _status.value = results.any((result) => result != ConnectivityResult.none)
        ? NetworkStatus.online
        : NetworkStatus.offline;
  }

  Future<void> close() async {
    _closed = true;
    await _subscription.cancel();
    _status.dispose();
  }
}

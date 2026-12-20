import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../data/network_monitor.dart';
import '../../data/sync_service.dart';
import '../../data/visit.dart';
import '../../data/visit_repository.dart';

class TodayVisitsController extends GetxController {
  TodayVisitsController(this._repository, this.network, this.sync);

  final VisitRepository _repository;
  final NetworkMonitor network;
  final SyncService sync;

  final day = DateTime.now().obs;
  final visits = <VisitModel>[].obs;
  final loading = true.obs;
  final hasError = false.obs;

  late final StreamSubscription<void> _changes;
  late final AppLifecycleListener _lifecycle;
  Timer? _midnight;
  Future<void>? _refreshing;
  bool _refreshRequested = false;

  @override
  void onInit() {
    super.onInit();
    _changes = _repository.changes.listen((_) => unawaited(reloadVisits()));
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(reloadVisits()),
    );
    unawaited(reloadVisits());
  }

  Future<void> reloadVisits() {
    if (isClosed) return Future.value();
    _refreshRequested = true;
    return _refreshing ??= _reload().whenComplete(() => _refreshing = null);
  }

  Future<void> _reload() async {
    while (_refreshRequested && !isClosed) {
      _refreshRequested = false;
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final tomorrow = DateTime(now.year, now.month, now.day + 1);
      _midnight?.cancel();
      _midnight = Timer(
        tomorrow.difference(now),
        () => unawaited(reloadVisits()),
      );
      if (!DateUtils.isSameDay(day.value, today)) {
        day.value = today;
        visits.clear();
        loading.value = true;
      }

      try {
        final rows = await _repository.visitsOn(today);
        if (isClosed) return;
        visits.assignAll(rows);
        hasError.value = false;
      } catch (_) {
        if (isClosed) return;
        hasError.value = true;
      } finally {
        if (!isClosed) loading.value = false;
      }
    }
  }

  @override
  void onClose() {
    _lifecycle.dispose();
    _midnight?.cancel();
    unawaited(_changes.cancel());
    super.onClose();
  }
}

import 'dart:async';

import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../../data/network_monitor.dart';
import '../../data/sync_service.dart';
import '../../data/visit.dart';
import '../../data/visit_repository.dart';

class LogVisitController extends GetxController {
  LogVisitController(this._repository, this.network, this._sync);

  final VisitRepository _repository;
  final NetworkMonitor network;
  final SyncService _sync;
  final _draftId = const Uuid().v4();

  final saving = false.obs;
  final hasError = false.obs;

  Future<bool> save({
    required String shopName,
    required VisitOutcome outcome,
    required String note,
  }) async {
    if (saving.value || shopName.trim().isEmpty) return false;
    saving.value = true;
    hasError.value = false;

    try {
      await _repository.insert(
        VisitModel(
          id: _draftId,
          shopName: shopName.trim(),
          outcome: outcome,
          note: note.trim(),
          createdAt: DateTime.now(),
        ),
      );
    } catch (_) {
      if (!isClosed) hasError.value = true;
      return false;
    } finally {
      if (!isClosed) saving.value = false;
    }

    unawaited(_sync.requestSync());
    return true;
  }
}

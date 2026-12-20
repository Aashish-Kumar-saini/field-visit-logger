import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'app/routes.dart';
import 'app/theme.dart';
import 'data/network_monitor.dart';
import 'data/sync_service.dart';
import 'data/visit_api.dart';
import 'data/visit_database.dart';
import 'data/visit_repository.dart';
import 'presentation/controllers/log_visit_controller.dart';
import 'presentation/controllers/today_visits_controller.dart';
import 'presentation/screens/log_visit_screen.dart';
import 'presentation/screens/today_visits_screen.dart';

void main() => runApp(const FieldTrackApp());

class FieldTrackApp extends StatefulWidget {
  const FieldTrackApp({super.key});

  @override
  State<FieldTrackApp> createState() => _FieldTrackAppState();
}

class _FieldTrackAppState extends State<FieldTrackApp> {
  static const _demoFailures = int.fromEnvironment('FAKE_API_FAILURES');
  late final VisitRepository _repository;
  late final NetworkMonitor _network;
  late final SyncService _sync;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _repository = VisitRepository(VisitDatabase());
    _network = NetworkMonitor();
    _sync = SyncService(
      queue: _repository,
      api: FakeApiService(failuresPerVisit: _demoFailures.clamp(0, 100)),
      canSync: () => _network.canSync,
    );
    _network.status.addListener(_onNetworkChanged);
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_onResume()));
    unawaited(_onResume());
  }

  void _onNetworkChanged() => unawaited(_sync.requestSync());

  Future<void> _onResume() async {
    await _network.refresh();
    if (mounted) unawaited(_sync.requestSync());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _network.status.removeListener(_onNetworkChanged);
    unawaited(_closeServices());
    super.dispose();
  }

  Future<void> _closeServices() async {
    await _sync.close();
    await _network.close();
    await _repository.close();
  }

  @override
  Widget build(BuildContext context) => GetMaterialApp(
    title: 'FieldTrack',
    debugShowCheckedModeBanner: false,
    theme: fieldTrackTheme(),
    initialRoute: AppRoutes.today,
    getPages: [
      GetPage<void>(
        name: AppRoutes.today,
        page: TodayVisitsScreen.new,
        binding: BindingsBuilder(() {
          Get.lazyPut(
            () => TodayVisitsController(_repository, _network, _sync),
          );
        }),
      ),
      GetPage<void>(
        name: AppRoutes.logVisit,
        page: LogVisitScreen.new,
        binding: BindingsBuilder(() {
          Get.lazyPut(() => LogVisitController(_repository, _network, _sync));
        }),
      ),
    ],
  );
}

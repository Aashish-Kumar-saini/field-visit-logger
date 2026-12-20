import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../data/sync_service.dart';
import '../../data/visit.dart';
import '../controllers/today_visits_controller.dart';
import '../widgets/status_badge.dart';

class TodayVisitsScreen extends GetView<TodayVisitsController> {
  const TodayVisitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.location_on_rounded, color: Color(0xFF3447A8)),
            SizedBox(width: 8),
            Flexible(child: Text('FieldTrack')),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Get.toNamed<void>(AppRoutes.logVisit),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Log visit'),
      ),
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: RefreshIndicator(
              onRefresh: controller.reloadVisits,
              child: Obx(() {
                final visits = controller.visits.toList(growable: false);
                final hasError = controller.hasError.value;
                final loading = controller.loading.value;
                final date = MaterialLocalizations.of(context)
                    .formatFullDate(controller.day.value);
                final synced = visits
                    .where((visit) => visit.syncStatus == SyncStatus.synced)
                    .length;

                return CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Today’s visits',
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              date,
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _SyncControls(controller: controller),
                            if (!loading &&
                                (!hasError || visits.isNotEmpty)) ...[
                              const SizedBox(height: 12),
                              _VisitSummary(
                                total: visits.length,
                                synced: synced,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (loading)
                      const SliverToBoxAdapter(
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.all(32),
                            child: CircularProgressIndicator(
                              semanticsLabel: 'Loading visits',
                            ),
                          ),
                        ),
                      ),
                    if (hasError)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                        sliver: SliverToBoxAdapter(
                          child: _MessageCard(
                            icon: Icons.error_outline_rounded,
                            title: 'Couldn’t load visits',
                            message: 'Try reading your saved visits again.',
                            action: TextButton(
                              onPressed: () =>
                                  unawaited(controller.reloadVisits()),
                              child: const Text('Try again'),
                            ),
                          ),
                        ),
                      ),
                    if (!loading && !hasError && visits.isEmpty)
                      const SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: 20),
                        sliver: SliverToBoxAdapter(
                          child: _MessageCard(
                            icon: Icons.storefront_outlined,
                            title: 'No visits logged today',
                            message: 'Use Log visit to record your first stop.',
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        0,
                        20,
                        96 + MediaQuery.paddingOf(context).bottom,
                      ),
                      sliver: SliverList.builder(
                        itemCount: visits.length,
                        itemBuilder: (context, index) => Padding(
                          key: ValueKey(visits[index].id),
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _VisitCard(visit: visits[index]),
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _SyncControls extends StatelessWidget {
  const _SyncControls({required this.controller});

  final TodayVisitsController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      controller.network.status,
      controller.sync.activity,
    ]),
    builder: (context, _) {
      final activity = controller.sync.activity.value;
      final working = activity == SyncActivity.working;
      final canSync = controller.network.canSync;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge.network(controller.network.status.value),
              OutlinedButton.icon(
                onPressed: working || !canSync
                    ? null
                    : () =>
                          unawaited(controller.sync.requestSync(manual: true)),
                icon: working && canSync
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded, size: 18),
                label: Text(working && canSync ? 'Syncing…' : 'Sync now'),
              ),
            ],
          ),
          if (activity == SyncActivity.storageError)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Sync couldn’t update local storage. It will retry shortly.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      );
    },
  );
}

class _VisitSummary extends StatelessWidget {
  const _VisitSummary({required this.total, required this.synced});

  final int total;
  final int synced;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 8.0;
      final cards = [
        _SummaryCard(
          label: 'Total visits',
          count: total,
          accent: Theme.of(context).colorScheme.primary,
        ),
        _SummaryCard(
          label: 'Synced',
          count: synced,
          accent: const Color(0xFF176349),
        ),
        _SummaryCard(
          label: 'Unsynced',
          count: total - synced,
          accent: const Color(0xFF815003),
        ),
      ];
      final showRow =
          constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(280);
      if (!showRow) {
        return Column(
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: cards,
        );
      }
      return IntrinsicHeight(
        child: Row(
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final card in cards) Expanded(child: card)],
        ),
      );
    },
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.count,
    required this.accent,
  });

  final String label;
  final int count;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$count',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisitCard extends StatelessWidget {
  const _VisitCard({required this.visit});

  final VisitModel visit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(visit.createdAt.toLocal()),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              visit.shopName,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              visit.outcome.label,
              style: TextStyle(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (visit.note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                visit.note,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge.sync(visit.syncStatus),
                Text(
                  time,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(icon, size: 32, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (action != null) Center(child: action),
          ],
        ),
      ),
    );
  }
}

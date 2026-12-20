import 'package:flutter/material.dart';

import '../../data/network_monitor.dart';
import '../../data/visit.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
  });

  factory StatusBadge.network(NetworkStatus status) => switch (status) {
    NetworkStatus.online => const StatusBadge(
      label: 'Online',
      icon: Icons.wifi_rounded,
      foreground: Color(0xFF176349),
      background: Color(0xFFE4F5EB),
    ),
    NetworkStatus.offline => const StatusBadge(
      label: 'Offline',
      icon: Icons.wifi_off_rounded,
      foreground: Color(0xFF815003),
      background: Color(0xFFFFF1D4),
    ),
    NetworkStatus.checking || NetworkStatus.unknown => StatusBadge(
      label: status == NetworkStatus.checking
          ? 'Checking network'
          : 'Network unknown',
      icon: Icons.wifi_find_rounded,
      foreground: const Color(0xFF4C5C78),
      background: const Color(0xFFE9EDF6),
    ),
  };

  factory StatusBadge.sync(SyncStatus status) => switch (status) {
    SyncStatus.pending => const StatusBadge(
      label: 'Pending',
      icon: Icons.schedule_rounded,
      foreground: Color(0xFF815003),
      background: Color(0xFFFFF1D4),
    ),
    SyncStatus.syncing => const StatusBadge(
      label: 'Syncing',
      icon: Icons.sync_rounded,
      foreground: Color(0xFF2454A4),
      background: Color(0xFFE8F0FF),
    ),
    SyncStatus.synced => const StatusBadge(
      label: 'Synced',
      icon: Icons.check_circle_outline_rounded,
      foreground: Color(0xFF176349),
      background: Color(0xFFE4F5EB),
    ),
    SyncStatus.failed => const StatusBadge(
      label: 'Failed',
      icon: Icons.error_outline_rounded,
      foreground: Color(0xFF9B343F),
      background: Color(0xFFFBE9EC),
    ),
  };

  final String label;
  final IconData icon;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: foreground, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}

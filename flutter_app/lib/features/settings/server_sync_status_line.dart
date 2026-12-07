import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/server_sync/server_sync_controller.dart';

/// One line that says where the phone stands with the server replica.
///
/// It is deliberately small and never blocks anything: the screens below it read
/// the phone's own database whether the server is reachable or not.
class ServerSyncStatusLine extends StatelessWidget {
  const ServerSyncStatusLine({super.key, required this.controller});

  /// Null when the server is not configured for this device.
  final ServerSyncController? controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final controller = this.controller;

    if (controller == null) {
      return _Line(
        icon: Icons.cloud_off_outlined,
        color: theme.colorScheme.onSurfaceVariant,
        label: l10n.t('syncStatusDisabled'),
        detail: l10n.t('syncStatusDisabledHelp'),
      );
    }

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final pending = controller.pending;
        if (controller.syncing) {
          return _Line(
            icon: Icons.cloud_sync_outlined,
            color: theme.colorScheme.primary,
            label: l10n.t('syncStatusRunning'),
            detail: pending == 0 ? null : '$pending ${l10n.t('syncStatusPendingSuffix')}',
          );
        }
        if (controller.error != null) {
          return _Line(
            icon: Icons.cloud_off_outlined,
            color: theme.colorScheme.error,
            label: l10n.t('syncStatusFailed'),
            detail: pending == 0
                ? controller.error
                : '$pending ${l10n.t('syncStatusPendingSuffix')}',
          );
        }
        if (pending > 0) {
          return _Line(
            icon: Icons.cloud_upload_outlined,
            color: theme.colorScheme.tertiary,
            label: l10n.t('syncStatusPending'),
            detail: '$pending ${l10n.t('syncStatusPendingSuffix')}',
          );
        }
        final last = controller.lastSyncAt;
        return _Line(
          icon: Icons.cloud_done_outlined,
          color: theme.colorScheme.primary,
          label: l10n.t('syncStatusUpToDate'),
          detail: last == null
              ? l10n.t('syncStatusNever')
              : '${l10n.t('syncStatusLastAt')} ${_clock(last)}',
        );
      },
    );
  }

  static String _clock(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.color,
    required this.label,
    this.detail,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (detail != null)
          Flexible(
            child: Text(
              detail!,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

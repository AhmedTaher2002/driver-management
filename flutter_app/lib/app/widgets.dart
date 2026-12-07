import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../domain/enums.dart';
import '../l10n/app_localizations.dart';

class ScreenScaffold extends StatelessWidget {
  const ScreenScaffold({
    super.key,
    required this.title,
    required this.role,
    required this.currentPath,
    required this.child,
    this.actions,
    this.floatingActionButton,
  });

  final String title;
  final AppRole role;
  final String currentPath;
  final Widget child;
  final List<Widget>? actions;
  final Widget? floatingActionButton;

  static const adminTabs = <({String label, IconData icon, String path})>[
    (label: 'dashboard', icon: Icons.dashboard_outlined, path: '/admin'),
    (
      label: 'vehicles',
      icon: Icons.local_shipping_outlined,
      path: '/admin/vehicles',
    ),
    (label: 'drivers', icon: Icons.people_outline, path: '/admin/drivers'),
    (label: 'trips', icon: Icons.route_outlined, path: '/admin/trips'),
    (
      label: 'driverEntries',
      icon: Icons.add_circle_outline,
      path: '/admin/entries',
    ),
    (label: 'settings', icon: Icons.more_horiz, path: '/admin/more'),
  ];

  /// The super admin adds a page in front of the admin ones: the owner
  /// accounts. Everything else he sees is the same fleet screens.
  static const superAdminTabs = <({String label, IconData icon, String path})>[
    (label: 'owners', icon: Icons.business_outlined, path: '/owners'),
    (label: 'dashboard', icon: Icons.dashboard_outlined, path: '/admin'),
    (
      label: 'vehicles',
      icon: Icons.local_shipping_outlined,
      path: '/admin/vehicles',
    ),
    (label: 'drivers', icon: Icons.people_outline, path: '/admin/drivers'),
    (label: 'settings', icon: Icons.more_horiz, path: '/admin/more'),
  ];

  static const driverTabs = <({String label, IconData icon, String path})>[
    (label: 'dashboard', icon: Icons.dashboard_outlined, path: '/driver'),
    (label: 'trips', icon: Icons.route_outlined, path: '/driver/trips'),
    (
      label: 'driverEntries',
      icon: Icons.add_circle_outline,
      path: '/driver/entry',
    ),
    (
      label: 'expenses',
      icon: Icons.receipt_long_outlined,
      path: '/driver/expenses',
    ),
    (label: 'settings', icon: Icons.more_horiz, path: '/driver/more'),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tabs = switch (role) {
      AppRole.superAdmin => superAdminTabs,
      AppRole.admin => adminTabs,
      AppRole.driver => driverTabs,
    };
    var index = tabs.indexWhere((tab) => tab.path == currentPath);
    if (index < 0)
      index = tabs.indexWhere((tab) => currentPath.startsWith('${tab.path}/'));
    if (index < 0) index = 0;
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: SafeArea(child: child),
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => context.go(tabs[value].path),
        destinations: [
          for (final tab in tabs)
            NavigationDestination(
              icon: Icon(tab.icon),
              label: l10n.t(tab.label),
            ),
        ],
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.tone,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: tone ?? scheme.primary),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.titleSmall),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
  });

  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: scheme.outline),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, this.tone});

  final String label;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = tone ?? scheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }
}

String formatDate(DateTime? value) {
  if (value == null) return '-';
  final local = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)}';
}

String formatDay(DateTime? value) {
  if (value == null) return '-';
  final local = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year}';
}

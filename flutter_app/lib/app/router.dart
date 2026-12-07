import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../domain/enums.dart';
import '../features/dashboard/admin_dashboard_screen.dart';
import '../features/dashboard/driver_dashboard_screen.dart';
import '../features/drivers/drivers_screen.dart';
import '../features/driver/driver_entry_screen.dart';
import '../features/expenses/expenses_screen.dart';
import '../features/finance/accounts_screen.dart';
import '../features/finance/approvals_screen.dart';
import '../features/finance/commission_rules_screen.dart';
import '../features/finance/driver_statement_screen.dart';
import '../features/finance/ledger_entry_screen.dart';
import '../features/finance/settlement_screen.dart';
import '../features/finance/vehicle_account_screen.dart';
import '../features/finance/vehicle_income_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/settings/backup_screen.dart';
import '../features/toll_cards/toll_cards_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/settings/sync_screen.dart';
import '../features/setup/role_setup_screen.dart';
import '../features/setup/super_admin_setup_screen.dart';
import '../features/owners/owners_screen.dart';
import '../features/tracking/tracking_screen.dart';
import '../features/trips/trip_detail_screen.dart';
import '../features/trips/trips_screen.dart';
import '../features/vehicles/vehicles_screen.dart';
import 'session.dart';

String _home(AppRole role) => switch (role) {
  AppRole.superAdmin => '/owners',
  AppRole.admin => '/admin',
  AppRole.driver => '/driver',
};

GoRouter buildRouter(AppSession session) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: session,
    redirect: (context, state) {
      final role = session.role;
      final location = state.matchedLocation;
      // First run: the super admin account has to exist before anything else.
      if (!session.superAdminReady) {
        return location == '/setup' ? null : '/setup';
      }
      // Once it exists the setup screen is gone for good, even by URL. The
      // normal sign-in is the lock screen over the role home.
      if (location == '/setup') {
        return role == null ? '/role' : _home(role);
      }
      if (role == null) return location == '/role' ? null : '/role';
      if (location == '/' || location == '/role') return _home(role);
      // A page outside the role's permissions never opens: the permission set
      // decides, not the fact that the URL was typed.
      if (role != AppRole.superAdmin && location.startsWith('/owners')) {
        return _home(role);
      }
      if (role == AppRole.driver &&
          (location.startsWith('/admin') || location.startsWith('/owners'))) {
        return '/driver';
      }
      if (role != AppRole.driver && location.startsWith('/driver')) {
        return _home(role);
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', redirect: (context, state) => '/setup'),
      GoRoute(
        path: '/setup',
        builder: (context, state) => SuperAdminSetupScreen(session: session),
      ),
      GoRoute(
        path: '/role',
        builder: (context, state) => RoleSetupScreen(session: session),
      ),
      GoRoute(path: '/owners', builder: (context, state) => const OwnersScreen()),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const AdminDashboardScreen(),
      ),
      GoRoute(
        path: '/admin/vehicles',
        builder: (context, state) => const VehiclesScreen(),
      ),
      GoRoute(
        path: '/admin/drivers',
        builder: (context, state) => const DriversScreen(),
      ),
      GoRoute(
        path: '/admin/trips',
        builder: (context, state) => const TripsScreen(role: AppRole.admin),
      ),
      GoRoute(
        path: '/admin/trips/:id',
        builder: (context, state) =>
            TripDetailScreen(tripId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/admin/accounts',
        builder: (context, state) => const AccountsScreen(),
      ),
      GoRoute(
        path: '/admin/toll-cards',
        builder: (context, state) => const TollCardsScreen(role: AppRole.admin),
      ),
      GoRoute(
        path: '/admin/expenses',
        builder: (context, state) => const ExpensesScreen(role: AppRole.admin),
      ),
      GoRoute(
        path: '/admin/ledger-entry',
        builder: (context, state) => const LedgerEntryScreen(),
      ),
      GoRoute(
        path: '/admin/driver-statement',
        builder: (context, state) => const DriverStatementScreen(),
      ),
      GoRoute(
        path: '/admin/approvals',
        builder: (context, state) => const ApprovalsScreen(),
      ),
      GoRoute(
        path: '/admin/settlement',
        builder: (context, state) => const SettlementScreen(),
      ),
      GoRoute(
        path: '/admin/vehicle-account',
        builder: (context, state) => const VehicleAccountScreen(),
      ),
      GoRoute(
        path: '/admin/vehicle-income',
        builder: (context, state) => const VehicleIncomeScreen(),
      ),
      GoRoute(
        path: '/admin/commission',
        builder: (context, state) => const CommissionRulesScreen(),
      ),
      GoRoute(
        path: '/admin/reports',
        builder: (context, state) => const ReportsScreen(),
      ),
      GoRoute(
        path: '/admin/tracking',
        builder: (context, state) => const TrackingScreen(),
      ),
      GoRoute(
        path: '/admin/sync',
        builder: (context, state) => const SyncScreen(),
      ),
      GoRoute(
        path: '/admin/backup',
        builder: (context, state) => const BackupScreen(),
      ),
      GoRoute(
        path: '/admin/settings',
        builder: (context, state) => const SettingsScreen(role: AppRole.admin),
      ),
      GoRoute(
        path: '/admin/more',
        builder: (context, state) =>
            const SettingsScreen(role: AppRole.admin, isMore: true),
      ),
      GoRoute(
        path: '/driver',
        builder: (context, state) => const DriverDashboardScreen(),
      ),
      GoRoute(
        path: '/driver/trips',
        builder: (context, state) => const TripsScreen(role: AppRole.driver),
      ),
      GoRoute(
        path: '/driver/trips/:id',
        builder: (context, state) =>
            TripDetailScreen(tripId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/driver/entry',
        builder: (context, state) =>
            const DriverEntryScreen(role: AppRole.driver),
      ),
      GoRoute(
        path: '/admin/entries',
        builder: (context, state) =>
            const DriverEntryScreen(role: AppRole.admin),
      ),
      GoRoute(
        path: '/driver/toll-cards',
        builder: (context, state) =>
            const TollCardsScreen(role: AppRole.driver),
      ),
      GoRoute(
        path: '/driver/expenses',
        builder: (context, state) => const ExpensesScreen(role: AppRole.driver),
      ),
      GoRoute(
        path: '/driver/sync',
        builder: (context, state) => const SyncScreen(),
      ),
      GoRoute(
        path: '/driver/settings',
        builder: (context, state) => const SettingsScreen(role: AppRole.driver),
      ),
      GoRoute(
        path: '/driver/more',
        builder: (context, state) =>
            const SettingsScreen(role: AppRole.driver, isMore: true),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Not found')),
      body: Center(child: Text('No route for ${state.uri}')),
    ),
  );
}

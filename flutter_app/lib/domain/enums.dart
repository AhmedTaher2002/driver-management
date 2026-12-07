/// Domain enumerations shared by the database, services and UI.
///
/// Persisted values are the enum names, so renaming a value is a schema
/// change and needs a migration.
library;

/// Three levels: the super admin adds car owners, an owner admin runs his own
/// cars and drivers, a driver only records his own side.
enum AppRole { superAdmin, admin, driver }

enum TripStatus { draft, pendingReview, approved, rejected, cancelled }

enum TripSource { automaticGps, driverManual, adminManual }

enum ExpenseCategory {
  fuel,
  roadCard,
  tolls,
  maintenance,
  food,
  accommodation,
  other,
}

enum ApprovalStatus { pending, approved, rejected }

enum FinancialTransactionType {
  commission,
  payment,
  advance,
  deduction,
  bonus,
  adjustment,
  reversal,
}

enum CommissionRuleType { percentage, fixedAmount }

enum TrackingDeviceStatus { unknown, online, offline, stale }

enum DetectionPhase {
  idle,
  movementCandidate,
  tripStarted,
  inProgress,
  stopCandidate,
  temporarilyStopped,
  completionCandidate,
  completed,
  pendingReview,
  approved,
  rejected,
}

enum GpsDataSource { live, playback, alarm, manual }

enum SyncOperationType { create, update, delete, statusChange }

enum SyncOperationStatus { pending, inFlight, acknowledged, failed }

enum SyncProcessingStatus { pending, applied, duplicate, conflict, failed }

enum SyncDirection { push, pull }

enum SyncRunStatus { completed, failed, partial }

enum AttachmentOwnerType {
  trip,
  expense,
  fuelRecord,
  maintenance,
  loading,
  unloading,
  driver,
  vehicle,

  /// A receipt attached to one ledger entry (advance, deduction, bonus).
  financialTransaction,
}

enum AttachmentKind {
  fuelMeter,
  receipt,
  loadingPhoto,
  unloadingPhoto,
  document,
  other,
}

enum NotificationType {
  tripStarted,
  tripCompleted,
  movementWithoutDriver,
  trackingDeviceOffline,
  staleLocation,
  syncCompleted,
  syncFailed,
  expenseSubmitted,
  expenseReviewed,
  tripReviewed,
  financialTransactionAdded,
  backupReminder,
}

enum AuditAction {
  create,
  update,
  deactivate,
  activate,
  approve,
  reject,
  assign,
  reverse,
  pair,
  revoke,
}

extension TripStatusX on TripStatus {
  bool get isFinancial => this == TripStatus.approved;
  bool get isOpen =>
      this == TripStatus.draft || this == TripStatus.pendingReview;
}

/// What kind of maintenance a driver is recording. Stored by name, so the list
/// can grow without a migration.
enum MaintenanceType {
  oilChange,
  tires,
  brakes,
  electrical,
  mechanical,
  wash,
  other,
}

/// Which line of a driver statement a settlement mark belongs to.
///
/// The statement mixes three kinds of line, each from a different table, so a
/// mark has to name both the kind and the row it points at.
enum StatementLineType { trip, expense, entry }

/// What happened to a line's settlement mark. The mark itself lives in
/// [StatementSettlements]; every change is appended to
/// [StatementSettlementEvents] so the history can be shown.
enum StatementSettlementAction { settled, unsettled }

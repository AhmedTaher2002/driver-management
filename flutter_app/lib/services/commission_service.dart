import 'dart:convert';

import '../core/money/money.dart';
import '../domain/enums.dart';

/// A commission rule as needed for calculation, independent of the database.
class CommissionRuleInput {
  const CommissionRuleInput({
    required this.id,
    required this.name,
    required this.type,
    required this.value,
    required this.currency,
    required this.effectiveFrom,
    this.effectiveTo,
    this.driverId,
    this.vehicleId,
    this.isActive = true,
  });

  final String id;
  final String name;
  final CommissionRuleType type;

  /// Basis points for percentage rules, minor units for fixed rules.
  final int value;
  final String currency;
  final DateTime effectiveFrom;
  final DateTime? effectiveTo;
  final String? driverId;
  final String? vehicleId;
  final bool isActive;
}

class CommissionResult {
  const CommissionResult({
    required this.ruleId,
    required this.amount,
    required this.snapshot,
  });

  final String ruleId;
  final Money amount;
  final Map<String, Object?> snapshot;

  String get snapshotJson => jsonEncode(snapshot);
}

/// Resolves which commission rule applies to a trip and computes the amount.
///
/// Specificity order: driver+vehicle, driver, vehicle, global. Ties are broken
/// by the most recent effective date. Money is computed with integers only.
class CommissionCalculator {
  const CommissionCalculator._();

  static CommissionRuleInput? resolveRule({
    required List<CommissionRuleInput> rules,
    required String driverId,
    required String vehicleId,
    required DateTime tripDate,
    required String currency,
  }) {
    final candidates = rules.where((rule) {
      if (!rule.isActive) return false;
      if (rule.currency != currency) return false;
      if (rule.effectiveFrom.isAfter(tripDate)) return false;
      if (rule.effectiveTo != null && rule.effectiveTo!.isBefore(tripDate))
        return false;
      final matchesDriver = rule.driverId == null || rule.driverId == driverId;
      final matchesVehicle =
          rule.vehicleId == null || rule.vehicleId == vehicleId;
      return matchesDriver && matchesVehicle;
    }).toList();

    if (candidates.isEmpty) return null;

    int specificity(CommissionRuleInput rule) {
      var score = 0;
      if (rule.driverId != null) score += 2;
      if (rule.vehicleId != null) score += 1;
      return score;
    }

    candidates.sort((a, b) {
      final bySpecificity = specificity(b).compareTo(specificity(a));
      if (bySpecificity != 0) return bySpecificity;
      return b.effectiveFrom.compareTo(a.effectiveFrom);
    });
    return candidates.first;
  }

  static CommissionResult? compute({
    required CommissionRuleInput? rule,
    required Money tripPrice,
    required String driverId,
    required String vehicleId,
    required DateTime tripDate,
  }) {
    if (rule == null) return null;
    final Money amount;
    switch (rule.type) {
      case CommissionRuleType.percentage:
        amount = tripPrice.applyBasisPoints(rule.value);
      case CommissionRuleType.fixedAmount:
        amount = Money(rule.value, rule.currency);
    }
    final snapshot = <String, Object?>{
      'ruleId': rule.id,
      'ruleName': rule.name,
      'ruleType': rule.type.name,
      'ruleValue': rule.value,
      'currency': rule.currency,
      'effectiveFrom': rule.effectiveFrom.toUtc().toIso8601String(),
      'effectiveTo': rule.effectiveTo?.toUtc().toIso8601String(),
      'driverId': driverId,
      'vehicleId': vehicleId,
      'tripDate': tripDate.toUtc().toIso8601String(),
      'tripPriceMinor': tripPrice.minorUnits,
      'commissionMinor': amount.minorUnits,
      'computedAt': DateTime.now().toUtc().toIso8601String(),
    };
    return CommissionResult(
      ruleId: rule.id,
      amount: amount,
      snapshot: snapshot,
    );
  }
}

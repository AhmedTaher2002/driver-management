import 'package:fleet_system/core/validation/expense_photo_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ExpensePhotoPolicy', () {
    final expenseDate = DateTime(2026, 12, 7, 9, 30);

    test('a photo with no timestamp is allowed (photo stays optional)', () {
      expect(
        ExpensePhotoPolicy.validate(expenseDate: expenseDate),
        isNull,
      );
    });

    test('a photo captured the same day is allowed', () {
      expect(
        ExpensePhotoPolicy.validate(
          expenseDate: expenseDate,
          photoCapturedAt: DateTime(2026, 12, 7, 18, 45),
        ),
        isNull,
      );
    });

    test('a photo captured the day before is rejected', () {
      final message = ExpensePhotoPolicy.validate(
        expenseDate: expenseDate,
        photoCapturedAt: DateTime(2026, 12, 6, 23, 59),
      );
      expect(message, isNotNull);
      expect(message, contains('نفس يوم المصروف'));
      expect(message, contains('2026-12-07'));
      expect(message, contains('2026-12-06'));
    });

    test('a photo captured the next day is rejected', () {
      expect(
        ExpensePhotoPolicy.validate(
          expenseDate: expenseDate,
          photoCapturedAt: DateTime(2026, 12, 8, 0, 1),
        ),
        isNotNull,
      );
    });

    test('same day but a different month is rejected', () {
      expect(
        ExpensePhotoPolicy.validate(
          expenseDate: expenseDate,
          photoCapturedAt: DateTime(2026, 11, 7, 12),
        ),
        isNotNull,
      );
    });

    test('isSameDay ignores the time of day', () {
      expect(
        ExpensePhotoPolicy.isSameDay(
          DateTime(2026, 12, 7, 0, 0),
          DateTime(2026, 12, 7, 23, 59, 59),
        ),
        isTrue,
      );
    });
  });
}

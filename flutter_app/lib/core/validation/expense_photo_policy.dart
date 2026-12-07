/// Business rule from the fleet owner (Dec 7 2026): every expense may carry a
/// photo, but a photo only counts if it was taken on the same calendar day as
/// the expense it documents — a fuel receipt photographed at the pump, a gate
/// card at the gate. The photo stays optional: an entry with no photo is valid.
class ExpensePhotoPolicy {
  const ExpensePhotoPolicy._();

  /// True when [a] and [b] fall on the same calendar day in local time.
  static bool isSameDay(DateTime a, DateTime b) {
    final localA = a.toLocal();
    final localB = b.toLocal();
    return localA.year == localB.year &&
        localA.month == localB.month &&
        localA.day == localB.day;
  }

  /// Returns `null` when the entry may be saved, or the Arabic message that
  /// explains why the photo is rejected.
  static String? validate({
    required DateTime expenseDate,
    DateTime? photoCapturedAt,
  }) {
    if (photoCapturedAt == null) return null;
    if (isSameDay(expenseDate, photoCapturedAt)) return null;
    return 'صورة المصروف لازم تكون متصورة في نفس يوم المصروف (${formatDay(expenseDate)}). '
        'الصورة دي بتاريخ ${formatDay(photoCapturedAt)} — صور صورة جديدة من الكاميرا، '
        'أو سجّل المصروف في يومه.';
  }

  /// `yyyy-mm-dd`, the shape the app shows everywhere else.
  static String formatDay(DateTime value) {
    final local = value.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
  }
}

/// Date precision carried by a transaction.
///
/// Legacy local rows and old API responses have no `datePrecision` field and
/// are treated as [time], preserving their original wall-clock value. [day]
/// stores the date at midnight and is rendered without a time component.
abstract final class TransactionDatePrecision {
  static const String time = 'TIME';
  static const String day = 'DAY';

  static String normalize(Object? value) {
    return value?.toString().trim().toUpperCase() == day ? day : time;
  }

  static bool isDay(Object? value) => normalize(value) == day;

  static DateTime apply(DateTime value, Object? precision) {
    if (!isDay(precision)) return value;
    final local = value.isUtc ? value.toLocal() : value;
    return DateTime(local.year, local.month, local.day);
  }
}

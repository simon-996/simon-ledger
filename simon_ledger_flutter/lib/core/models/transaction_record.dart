import 'transaction_date_precision.dart';

class TransactionRecord {
  int id = 0;
  late String uuid;

  late String ledgerUuid;

  // Type: 0 for expense (支出), 1 for income (收入)
  int type = 0;
  String splitMode = 'EQUAL';
  Map<String, double>? personShareAmounts;
  Map<String, double>? personShareRatios;

  // Null means the transaction uses the shared ledger pool. For expense only,
  // a non-null value means this person paid for the selected participants.
  String? payerPersonUuid;

  String? clientOperationId;

  int version = 1;

  late double amount;

  late String currencyCode;

  late String category;

  List<String> personUuids = [];

  late String note;

  String? createdByUserUuid;

  String? createdByNickname;

  String? createdByAvatar;

  String? localAccountUuid;

  late DateTime createdAt;

  /// [TransactionDatePrecision.time] or [TransactionDatePrecision.day].
  String datePrecision = TransactionDatePrecision.time;

  bool pendingSync = false;

  String? syncError;

  bool isDeleted = false;
}

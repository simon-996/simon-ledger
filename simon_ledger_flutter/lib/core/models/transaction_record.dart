import 'transaction_date_precision.dart';

class TransactionRecord {
  int id = 0;
  late String uuid;

  late String ledgerUuid;

  // A wallet repayment is a settlement with an explicit target and no member recipient.
  static const walletSettlementCategory = '归还共同钱包';
  bool get isWalletSettlement =>
      type == 2 && personUuids.isEmpty && category == walletSettlementCategory;

  // Type: 0 expense, 1 income, 2 settlement.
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

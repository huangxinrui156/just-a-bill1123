import 'package:uuid/uuid.dart';
import 'summaries.dart';

enum TransactionType { expense, income, transfer }

class LedgerTransaction {
  final String id;
  final TransactionType type;
  final double amount;
  final String currency;
  final double? originalAmount;
  final String? originalCurrency;
  final String? categoryId;
  final String accountId;
  final String? toAccountId;
  final DateTime occurredAt;
  final String merchant;
  final String note;
  final String source;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String syncStatus;

  LedgerTransaction({
    String? id,
    required this.type,
    required this.amount,
    this.currency = 'CNY',
    this.originalAmount,
    this.originalCurrency,
    this.categoryId,
    required this.accountId,
    this.toAccountId,
    required this.occurredAt,
    this.merchant = '',
    this.note = '',
    this.source = 'manual',
    DateTime? createdAt,
    DateTime? updatedAt,
    this.deletedAt,
    this.syncStatus = 'local',
  }) : id = id ?? const Uuid().v4(),
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now() {
    if (syncStatus != 'local' && syncStatus != 'synced') {
      throw ArgumentError.value(syncStatus, 'syncStatus');
    }
    if (!const {'manual', 'ai', 'mcp', 'seed'}.contains(source)) {
      throw ArgumentError.value(source, 'source');
    }
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Must be positive and finite');
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'amount': amount,
    'currency': currency,
    'originalAmount': originalAmount,
    'originalCurrency': originalCurrency,
    'categoryId': categoryId,
    'accountId': accountId,
    'toAccountId': toAccountId,
    'occurredAt': formatIsoWithTimeZone(occurredAt),
    'merchant': merchant,
    'note': note,
    'source': source,
    'createdAt': formatIsoWithTimeZone(createdAt),
    'updatedAt': formatIsoWithTimeZone(updatedAt),
    'deletedAt': deletedAt == null ? null : formatIsoWithTimeZone(deletedAt!),
    'syncStatus': syncStatus,
  };

  factory LedgerTransaction.fromJson(Map<String, dynamic> map) => LedgerTransaction(
    id: map['id'] as String,
    type: TransactionType.values.byName(map['type'] as String),
    amount: (map['amount'] as num).toDouble(),
    currency: map['currency'] as String,
    originalAmount: (map['originalAmount'] as num?)?.toDouble(),
    originalCurrency: map['originalCurrency'] as String?,
    categoryId: map['categoryId'] as String?,
    accountId: map['accountId'] as String,
    toAccountId: map['toAccountId'] as String?,
    occurredAt: DateTime.parse(map['occurredAt'] as String),
    merchant: map['merchant'] as String,
    note: map['note'] as String,
    source: map['source'] as String,
    createdAt: DateTime.parse(map['createdAt'] as String),
    updatedAt: DateTime.parse(map['updatedAt'] as String),
    deletedAt: map['deletedAt'] == null ? null : DateTime.parse(map['deletedAt'] as String),
    syncStatus: map['syncStatus'] as String,
  );

  Map<String, dynamic> toDbMap() => {
    'id': id,
    'type': type.name,
    'amount': amount,
    'currency': currency,
    'original_amount': originalAmount,
    'original_currency': originalCurrency,
    'category_id': categoryId,
    'account_id': accountId,
    'to_account_id': toAccountId,
    'occurred_at': occurredAt.toIso8601String(),
    'merchant': merchant,
    'note': note,
    'source': source,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
    'sync_status': syncStatus,
  };

  factory LedgerTransaction.fromDbMap(Map<String, dynamic> map) => LedgerTransaction(
    id: map['id'] as String,
    type: TransactionType.values.byName(map['type'] as String),
    amount: (map['amount'] as num).toDouble(),
    currency: map['currency'] as String,
    originalAmount: (map['original_amount'] as num?)?.toDouble(),
    originalCurrency: map['original_currency'] as String?,
    categoryId: map['category_id'] as String?,
    accountId: map['account_id'] as String,
    toAccountId: map['to_account_id'] as String?,
    occurredAt: DateTime.parse(map['occurred_at'] as String),
    merchant: map['merchant'] as String,
    note: map['note'] as String,
    source: map['source'] as String,
    createdAt: DateTime.parse(map['created_at'] as String),
    updatedAt: DateTime.parse(map['updated_at'] as String),
    deletedAt: map['deleted_at'] == null ? null : DateTime.parse(map['deleted_at'] as String),
    syncStatus: map['sync_status'] as String,
  );

  LedgerTransaction copyWith({
    String? id,
    TransactionType? type,
    double? amount,
    String? currency,
    Object? originalAmount = _unchanged,
    Object? originalCurrency = _unchanged,
    Object? categoryId = _unchanged,
    String? accountId,
    Object? toAccountId = _unchanged,
    DateTime? occurredAt,
    String? merchant,
    String? note,
    String? source,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? deletedAt = _unchanged,
    String? syncStatus,
  }) => LedgerTransaction(
    id: id ?? this.id,
    type: type ?? this.type,
    amount: amount ?? this.amount,
    currency: currency ?? this.currency,
    originalAmount: identical(originalAmount, _unchanged) ? this.originalAmount : originalAmount as double?,
    originalCurrency: identical(originalCurrency, _unchanged) ? this.originalCurrency : originalCurrency as String?,
    categoryId: identical(categoryId, _unchanged) ? this.categoryId : categoryId as String?,
    accountId: accountId ?? this.accountId,
    toAccountId: identical(toAccountId, _unchanged) ? this.toAccountId : toAccountId as String?,
    occurredAt: occurredAt ?? this.occurredAt,
    merchant: merchant ?? this.merchant,
    note: note ?? this.note,
    source: source ?? this.source,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: identical(deletedAt, _unchanged) ? this.deletedAt : deletedAt as DateTime?,
    syncStatus: syncStatus ?? this.syncStatus,
  );
}

const _unchanged = Object();

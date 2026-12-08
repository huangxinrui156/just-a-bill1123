import 'package:uuid/uuid.dart';
import 'summaries.dart';

enum AccountType { wechat, alipay, bankCard, cash, other }

class Account {
  final String id;
  final String name;
  final AccountType type;
  final double balance;
  final int colorHex;
  final String iconKey;
  final int sortOrder;
  final bool isSeed;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String syncStatus;

  Account({
    String? id,
    required this.name,
    required this.type,
    this.balance = 0,
    this.colorHex = 0xff568f96,
    this.iconKey = 'wallet',
    this.sortOrder = 0,
    this.isSeed = false,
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
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'balance': balance,
    'colorHex': colorHex,
    'iconKey': iconKey,
    'sortOrder': sortOrder,
    'isSeed': isSeed,
    'createdAt': formatIsoWithTimeZone(createdAt),
    'updatedAt': formatIsoWithTimeZone(updatedAt),
    'deletedAt': deletedAt == null ? null : formatIsoWithTimeZone(deletedAt!),
    'syncStatus': syncStatus,
  };

  factory Account.fromJson(Map<String, dynamic> map) => Account(
    id: map['id'] as String,
    name: map['name'] as String,
    type: AccountType.values.byName(map['type'] as String),
    balance: (map['balance'] as num).toDouble(),
    colorHex: map['colorHex'] as int,
    iconKey: map['iconKey'] as String,
    sortOrder: map['sortOrder'] as int,
    isSeed: map['isSeed'] as bool,
    createdAt: DateTime.parse(map['createdAt'] as String),
    updatedAt: DateTime.parse(map['updatedAt'] as String),
    deletedAt: map['deletedAt'] == null ? null : DateTime.parse(map['deletedAt'] as String),
    syncStatus: map['syncStatus'] as String,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'type': type.name,
    'balance': balance,
    'color_hex': colorHex,
    'icon_key': iconKey,
    'sort_order': sortOrder,
    'is_seed': isSeed ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
    'sync_status': syncStatus,
  };

  factory Account.fromMap(Map<String, dynamic> map) => Account(
    id: map['id'] as String,
    name: map['name'] as String,
    type: AccountType.values.byName(map['type'] as String),
    balance: (map['balance'] as num).toDouble(),
    colorHex: map['color_hex'] as int,
    iconKey: map['icon_key'] as String,
    sortOrder: map['sort_order'] as int,
    isSeed: map['is_seed'] == 1,
    createdAt: DateTime.parse(map['created_at'] as String),
    updatedAt: DateTime.parse(map['updated_at'] as String),
    deletedAt: map['deleted_at'] == null ? null : DateTime.parse(map['deleted_at'] as String),
    syncStatus: map['sync_status'] as String,
  );

  Account copyWith({
    String? id,
    String? name,
    AccountType? type,
    double? balance,
    int? colorHex,
    String? iconKey,
    int? sortOrder,
    bool? isSeed,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? deletedAt = _unchanged,
    String? syncStatus,
  }) => Account(
    id: id ?? this.id,
    name: name ?? this.name,
    type: type ?? this.type,
    balance: balance ?? this.balance,
    colorHex: colorHex ?? this.colorHex,
    iconKey: iconKey ?? this.iconKey,
    sortOrder: sortOrder ?? this.sortOrder,
    isSeed: isSeed ?? this.isSeed,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: identical(deletedAt, _unchanged) ? this.deletedAt : deletedAt as DateTime?,
    syncStatus: syncStatus ?? this.syncStatus,
  );
}

const _unchanged = Object();

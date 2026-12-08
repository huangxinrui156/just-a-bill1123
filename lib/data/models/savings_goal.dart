import 'package:uuid/uuid.dart';
import 'summaries.dart';

enum GoalTrackingMode { totalBalance, linkedAccount, manual }

class SavingsGoal {
  final String id;
  final String name;
  final double targetAmount;
  final double currentManualAmount;
  final GoalTrackingMode trackingMode;
  final String? linkedAccountId;
  final int colorHex;
  final String iconKey;
  final DateTime? deadline;
  final bool isSeed;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String syncStatus;

  SavingsGoal({
    String? id,
    required this.name,
    required this.targetAmount,
    this.currentManualAmount = 0,
    required this.trackingMode,
    this.linkedAccountId,
    this.colorHex = 0xff638cc7,
    this.iconKey = 'savings',
    this.deadline,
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
    'targetAmount': targetAmount,
    'currentManualAmount': currentManualAmount,
    'trackingMode': trackingMode.name,
    'linkedAccountId': linkedAccountId,
    'colorHex': colorHex,
    'iconKey': iconKey,
    'deadline': deadline == null ? null : formatIsoWithTimeZone(deadline!),
    'isSeed': isSeed,
    'createdAt': formatIsoWithTimeZone(createdAt),
    'updatedAt': formatIsoWithTimeZone(updatedAt),
    'deletedAt': deletedAt == null ? null : formatIsoWithTimeZone(deletedAt!),
    'syncStatus': syncStatus,
  };

  factory SavingsGoal.fromJson(Map<String, dynamic> map) => SavingsGoal(
    id: map['id'] as String,
    name: map['name'] as String,
    targetAmount: (map['targetAmount'] as num).toDouble(),
    currentManualAmount: (map['currentManualAmount'] as num).toDouble(),
    trackingMode: GoalTrackingMode.values.byName(map['trackingMode'] as String),
    linkedAccountId: map['linkedAccountId'] as String?,
    colorHex: map['colorHex'] as int,
    iconKey: map['iconKey'] as String,
    deadline: map['deadline'] == null ? null : DateTime.parse(map['deadline'] as String),
    isSeed: map['isSeed'] as bool,
    createdAt: DateTime.parse(map['createdAt'] as String),
    updatedAt: DateTime.parse(map['updatedAt'] as String),
    deletedAt: map['deletedAt'] == null ? null : DateTime.parse(map['deletedAt'] as String),
    syncStatus: map['syncStatus'] as String,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'target_amount': targetAmount,
    'current_manual_amount': currentManualAmount,
    'tracking_mode': trackingMode.name,
    'linked_account_id': linkedAccountId,
    'color_hex': colorHex,
    'icon_key': iconKey,
    'deadline': deadline?.toIso8601String(),
    'is_seed': isSeed ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
    'sync_status': syncStatus,
  };

  factory SavingsGoal.fromMap(Map<String, dynamic> map) => SavingsGoal(
    id: map['id'] as String,
    name: map['name'] as String,
    targetAmount: (map['target_amount'] as num).toDouble(),
    currentManualAmount: (map['current_manual_amount'] as num).toDouble(),
    trackingMode: GoalTrackingMode.values.byName(map['tracking_mode'] as String),
    linkedAccountId: map['linked_account_id'] as String?,
    colorHex: map['color_hex'] as int,
    iconKey: map['icon_key'] as String,
    deadline: map['deadline'] == null ? null : DateTime.parse(map['deadline'] as String),
    isSeed: map['is_seed'] == 1,
    createdAt: DateTime.parse(map['created_at'] as String),
    updatedAt: DateTime.parse(map['updated_at'] as String),
    deletedAt: map['deleted_at'] == null ? null : DateTime.parse(map['deleted_at'] as String),
    syncStatus: map['sync_status'] as String,
  );

  SavingsGoal copyWith({
    String? id,
    String? name,
    double? targetAmount,
    double? currentManualAmount,
    GoalTrackingMode? trackingMode,
    Object? linkedAccountId = _unchanged,
    int? colorHex,
    String? iconKey,
    Object? deadline = _unchanged,
    bool? isSeed,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? deletedAt = _unchanged,
    String? syncStatus,
  }) => SavingsGoal(
    id: id ?? this.id,
    name: name ?? this.name,
    targetAmount: targetAmount ?? this.targetAmount,
    currentManualAmount: currentManualAmount ?? this.currentManualAmount,
    trackingMode: trackingMode ?? this.trackingMode,
    linkedAccountId: identical(linkedAccountId, _unchanged) ? this.linkedAccountId : linkedAccountId as String?,
    colorHex: colorHex ?? this.colorHex,
    iconKey: iconKey ?? this.iconKey,
    deadline: identical(deadline, _unchanged) ? this.deadline : deadline as DateTime?,
    isSeed: isSeed ?? this.isSeed,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: identical(deletedAt, _unchanged) ? this.deletedAt : deletedAt as DateTime?,
    syncStatus: syncStatus ?? this.syncStatus,
  );
}

const _unchanged = Object();

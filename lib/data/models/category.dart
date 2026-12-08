import 'package:uuid/uuid.dart';
import 'summaries.dart';

class Category {
  final String id;
  final String name;
  final bool isFood;
  final bool isIncome;
  final String iconKey;
  final int colorHex;
  final String themeKey;
  final int sortOrder;
  final bool isSystem;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String syncStatus;

  Category({
    String? id,
    required this.name,
    this.isFood = false,
    this.isIncome = false,
    this.iconKey = 'category',
    this.colorHex = 0xff648e91,
    this.themeKey = 'other',
    this.sortOrder = 0,
    this.isSystem = false,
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
    'isFood': isFood,
    'isIncome': isIncome,
    'iconKey': iconKey,
    'colorHex': colorHex,
    'themeKey': themeKey,
    'sortOrder': sortOrder,
    'isSystem': isSystem,
    'createdAt': formatIsoWithTimeZone(createdAt),
    'updatedAt': formatIsoWithTimeZone(updatedAt),
    'deletedAt': deletedAt == null ? null : formatIsoWithTimeZone(deletedAt!),
    'syncStatus': syncStatus,
  };

  factory Category.fromJson(Map<String, dynamic> map) => Category(
    id: map['id'] as String,
    name: map['name'] as String,
    isFood: map['isFood'] as bool,
    isIncome: map['isIncome'] as bool,
    iconKey: map['iconKey'] as String,
    colorHex: map['colorHex'] as int,
    themeKey: map['themeKey'] as String,
    sortOrder: map['sortOrder'] as int,
    isSystem: map['isSystem'] as bool,
    createdAt: DateTime.parse(map['createdAt'] as String),
    updatedAt: DateTime.parse(map['updatedAt'] as String),
    deletedAt: map['deletedAt'] == null ? null : DateTime.parse(map['deletedAt'] as String),
    syncStatus: map['syncStatus'] as String,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'is_food': isFood ? 1 : 0,
    'is_income': isIncome ? 1 : 0,
    'icon_key': iconKey,
    'color_hex': colorHex,
    'theme_key': themeKey,
    'sort_order': sortOrder,
    'is_system': isSystem ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
    'sync_status': syncStatus,
  };

  factory Category.fromMap(Map<String, dynamic> map) => Category(
    id: map['id'] as String,
    name: map['name'] as String,
    isFood: map['is_food'] == 1,
    isIncome: map['is_income'] == 1,
    iconKey: map['icon_key'] as String,
    colorHex: map['color_hex'] as int,
    themeKey: map['theme_key'] as String,
    sortOrder: map['sort_order'] as int,
    isSystem: map['is_system'] == 1,
    createdAt: DateTime.parse(map['created_at'] as String),
    updatedAt: DateTime.parse(map['updated_at'] as String),
    deletedAt: map['deleted_at'] == null ? null : DateTime.parse(map['deleted_at'] as String),
    syncStatus: map['sync_status'] as String,
  );

  Category copyWith({
    String? id,
    String? name,
    bool? isFood,
    bool? isIncome,
    String? iconKey,
    int? colorHex,
    String? themeKey,
    int? sortOrder,
    bool? isSystem,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? deletedAt = _unchanged,
    String? syncStatus,
  }) => Category(
    id: id ?? this.id,
    name: name ?? this.name,
    isFood: isFood ?? this.isFood,
    isIncome: isIncome ?? this.isIncome,
    iconKey: iconKey ?? this.iconKey,
    colorHex: colorHex ?? this.colorHex,
    themeKey: themeKey ?? this.themeKey,
    sortOrder: sortOrder ?? this.sortOrder,
    isSystem: isSystem ?? this.isSystem,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: identical(deletedAt, _unchanged) ? this.deletedAt : deletedAt as DateTime?,
    syncStatus: syncStatus ?? this.syncStatus,
  );
}

const _unchanged = Object();

abstract final class DefaultCategories {
  static List<Category> all() => [
    Category(id: 'category-1', name: '餐饮', isFood: true, isIncome: false, iconKey: 'restaurant', colorHex: 0xffee805f, themeKey: 'food', sortOrder: 1, isSystem: true),
    Category(id: 'category-2', name: '早餐', isFood: true, isIncome: false, iconKey: 'restaurant', colorHex: 0xffee805f, themeKey: 'food', sortOrder: 2, isSystem: true),
    Category(id: 'category-3', name: '午餐', isFood: true, isIncome: false, iconKey: 'restaurant', colorHex: 0xffee805f, themeKey: 'food', sortOrder: 3, isSystem: true),
    Category(id: 'category-4', name: '晚餐', isFood: true, isIncome: false, iconKey: 'restaurant', colorHex: 0xffee805f, themeKey: 'food', sortOrder: 4, isSystem: true),
    Category(id: 'category-5', name: '奶茶零食', isFood: true, isIncome: false, iconKey: 'local_cafe', colorHex: 0xffab7559, themeKey: 'coffee', sortOrder: 5, isSystem: true),
    Category(id: 'category-6', name: '买菜生鲜', isFood: true, isIncome: false, iconKey: 'eco', colorHex: 0xff74a469, themeKey: 'food', sortOrder: 6, isSystem: true),
    Category(id: 'category-7', name: '交通出行', isFood: false, isIncome: false, iconKey: 'directions_transit', colorHex: 0xff497ac0, themeKey: 'transport', sortOrder: 7, isSystem: true),
    Category(id: 'category-8', name: '购物消费', isFood: false, isIncome: false, iconKey: 'shopping_bag', colorHex: 0xffcc7696, themeKey: 'shopping', sortOrder: 8, isSystem: true),
    Category(id: 'category-9', name: '日用百货', isFood: false, isIncome: false, iconKey: 'shopping_bag', colorHex: 0xffcc7696, themeKey: 'shopping', sortOrder: 9, isSystem: true),
    Category(id: 'category-10', name: '休闲娱乐', isFood: false, isIncome: false, iconKey: 'sports_esports', colorHex: 0xff9979c0, themeKey: 'entertainment', sortOrder: 10, isSystem: true),
    Category(id: 'category-11', name: '数码订阅', isFood: false, isIncome: false, iconKey: 'subscriptions', colorHex: 0xff6877bd, themeKey: 'subscription', sortOrder: 11, isSystem: true),
    Category(id: 'category-12', name: '住房水电', isFood: false, isIncome: false, iconKey: 'home', colorHex: 0xffae8b57, themeKey: 'housing', sortOrder: 12, isSystem: true),
    Category(id: 'category-13', name: '医疗健康', isFood: false, isIncome: false, iconKey: 'category', colorHex: 0xff648e91, themeKey: 'other', sortOrder: 13, isSystem: true),
    Category(id: 'category-14', name: '其他支出', isFood: false, isIncome: false, iconKey: 'category', colorHex: 0xff648e91, themeKey: 'other', sortOrder: 14, isSystem: true),
    Category(id: 'category-15', name: '工资收入', isFood: false, isIncome: true, iconKey: 'payments', colorHex: 0xff49a182, themeKey: 'salary', sortOrder: 15, isSystem: true),
    Category(id: 'category-16', name: '兼职理财', isFood: false, isIncome: true, iconKey: 'payments', colorHex: 0xff49a182, themeKey: 'salary', sortOrder: 16, isSystem: true),
    Category(id: 'category-17', name: '红包退款', isFood: false, isIncome: true, iconKey: 'payments', colorHex: 0xff49a182, themeKey: 'salary', sortOrder: 17, isSystem: true),
    Category(id: 'category-18', name: '其他收入', isFood: false, isIncome: true, iconKey: 'payments', colorHex: 0xff49a182, themeKey: 'salary', sortOrder: 18, isSystem: true),
  ];
}

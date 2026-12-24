class ItemModel {
  final int? id;
  final String nameEn;
  final String nameBn;
  final String category; // Grocery, Sanitary, Household
  final String defaultUnit;
  final String iconName;
  final double defaultPrice;
  final bool isCustom;
  final bool isTcb;
  final String? createdAt;

  ItemModel({
    this.id,
    required this.nameEn,
    required this.nameBn,
    required this.category,
    required this.defaultUnit,
    required this.iconName,
    this.defaultPrice = 0.0,
    this.isCustom = false,
    this.isTcb = false,
    this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name_en': nameEn,
      'name_bn': nameBn,
      'category': category,
      'default_unit': defaultUnit,
      'icon_name': iconName,
      'default_price': defaultPrice,
      'is_custom': isCustom ? 1 : 0,
      'is_tcb': isTcb ? 1 : 0,
      'created_at': createdAt ?? DateTime.now().toIso8601String(),
    };
  }

  factory ItemModel.fromMap(Map<String, dynamic> map) {
    return ItemModel(
      id: map['id'],
      nameEn: map['name_en'] ?? '',
      nameBn: map['name_bn'] ?? '',
      category: map['category'] ?? 'Grocery',
      defaultUnit: map['default_unit'] ?? 'kg',
      iconName: map['icon_name'] ?? 'shopping_bag',
      defaultPrice: (map['default_price'] as num?)?.toDouble() ?? 0.0,
      isCustom: map['is_custom'] == 1,
      isTcb: map['is_tcb'] == 1,
      createdAt: map['created_at'],
    );
  }

  String getName(String lang) => lang == 'bn' ? nameBn : nameEn;
}

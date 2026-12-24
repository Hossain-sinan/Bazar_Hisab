class PriceHistoryModel {
  final int? id;
  final String itemNameEn;
  final String itemNameBn;
  final String unit;
  final double pricePerUnit;
  final double pricePerBaseUnit;
  final String purchaseDate;
  final String source; // 'user', 'market'
  final int? listItemId;

  PriceHistoryModel({
    this.id,
    required this.itemNameEn,
    required this.itemNameBn,
    required this.unit,
    required this.pricePerUnit,
    required this.pricePerBaseUnit,
    required this.purchaseDate,
    this.source = 'user',
    this.listItemId,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'item_name_en': itemNameEn,
      'item_name_bn': itemNameBn,
      'unit': unit,
      'price_per_unit': pricePerUnit,
      'price_per_base_unit': pricePerBaseUnit,
      'purchase_date': purchaseDate,
      'source': source,
      'list_item_id': listItemId,
    };
  }

  factory PriceHistoryModel.fromMap(Map<String, dynamic> map) {
    return PriceHistoryModel(
      id: map['id'],
      itemNameEn: map['item_name_en'] ?? '',
      itemNameBn: map['item_name_bn'] ?? map['item_name_en'] ?? '',
      unit: map['unit'] ?? 'kg',
      pricePerUnit: (map['price_per_unit'] as num?)?.toDouble() ?? 0.0,
      pricePerBaseUnit: (map['price_per_base_unit'] as num?)?.toDouble() ?? 0.0,
      purchaseDate: map['purchase_date'] ?? DateTime.now().toIso8601String(),
      source: map['source'] ?? 'user',
      listItemId: map['list_item_id'] as int?,
    );
  }

  String getName(String lang) => lang == 'bn' ? itemNameBn : itemNameEn;
}

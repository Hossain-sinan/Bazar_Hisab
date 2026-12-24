import '../services/unit_converter.dart';
import '../utils/app_translations.dart';

class ListItemModel {
  final int? id;
  final int? listId;
  final int? itemId;
  final String itemNameEn;
  final String itemNameBn;
  final String category;
  final String iconName;
  final String unit;
  final String estimatedPriceUnit;
  final double plannedQty;
  final double estimatedPrice; // Price per unit planned
  final double actualQty;
  final String actualUnit;
  final double actualPrice; // Price per unit actual
  final String actualPriceUnit;
  final bool isBought;
  final bool isSkipped;
  final String? note;

  ListItemModel({
    this.id,
    this.listId,
    this.itemId,
    required this.itemNameEn,
    required this.itemNameBn,
    required this.category,
    required this.iconName,
    required this.unit,
    this.estimatedPriceUnit = '',
    this.plannedQty = 1.0,
    this.estimatedPrice = 0.0,
    this.actualQty = 0.0,
    this.actualUnit = '',
    this.actualPrice = 0.0,
    this.actualPriceUnit = '',
    this.isBought = false,
    this.isSkipped = false,
    this.note,
  });

  String get effectiveEstimatedPriceUnit =>
      estimatedPriceUnit.isEmpty ? unit : estimatedPriceUnit;

  String get effectiveActualUnit => actualUnit.isEmpty ? unit : actualUnit;

  String get effectiveActualPriceUnit =>
      actualPriceUnit.isEmpty ? unit : actualPriceUnit;

  double get estimatedTotal {
    if (plannedQty <= 0 || estimatedPrice <= 0) return 0;
    final total = UnitConverter.calculateTotalPrice(
      unitPrice: estimatedPrice,
      priceUnit: effectiveEstimatedPriceUnit,
      quantity: plannedQty,
      quantityUnit: unit,
    );
    return total.isFinite ? total : 0;
  }

  double get actualTotal {
    if (!isBought || actualQty <= 0 || actualPrice <= 0) return 0;
    final total = UnitConverter.calculateTotalPrice(
      unitPrice: actualPrice,
      priceUnit: effectiveActualPriceUnit,
      quantity: actualQty,
      quantityUnit: effectiveActualUnit,
    );
    return total.isFinite ? total : 0;
  }

  double get displayTotal => isBought ? actualTotal : estimatedTotal;

  String getName(String lang) => lang == 'bn' ? itemNameBn : itemNameEn;

  String getPriceLine(String language) {
    final price = isBought ? actualPrice : estimatedPrice;
    final priceUnit =
        isBought ? effectiveActualPriceUnit : effectiveEstimatedPriceUnit;
    final quantity = isBought ? actualQty : plannedQty;
    final quantityUnit = isBought ? effectiveActualUnit : unit;
    if (!price.isFinite || !quantity.isFinite || price <= 0 || quantity <= 0) {
      return AppTranslations.getText('enter_price', language);
    }

    final quantityText = quantity == quantity.truncateToDouble()
        ? quantity.toStringAsFixed(0)
        : quantity.toStringAsFixed(2);
    return '৳${AppTranslations.localizeDigits(price.toStringAsFixed(2), language)}'
        '/$priceUnit × '
        '${AppTranslations.localizeDigits(quantityText, language)} '
        '$quantityUnit = '
        '৳${AppTranslations.localizeDigits(displayTotal.toStringAsFixed(2), language)}';
  }

  Map<String, dynamic> toMap(int parentListId) {
    return {
      'id': id,
      'list_id': listId ?? parentListId,
      'item_id': itemId,
      'item_name_en': itemNameEn,
      'item_name_bn': itemNameBn,
      'category': category,
      'icon_name': iconName,
      'unit': unit,
      'estimated_price_unit': effectiveEstimatedPriceUnit,
      'planned_qty': plannedQty,
      'estimated_price': estimatedPrice,
      'estimated_total': estimatedTotal,
      'actual_qty': actualQty,
      'actual_unit': effectiveActualUnit,
      'actual_price': actualPrice,
      'actual_price_unit': effectiveActualPriceUnit,
      'actual_total': actualTotal,
      'is_bought': isBought ? 1 : 0,
      'is_skipped': isSkipped ? 1 : 0,
      'note': note,
    };
  }

  factory ListItemModel.fromMap(Map<String, dynamic> map) {
    return ListItemModel(
      id: map['id'],
      listId: map['list_id'],
      itemId: map['item_id'],
      itemNameEn: map['item_name_en'] ?? '',
      itemNameBn: map['item_name_bn'] ?? map['item_name_en'] ?? '',
      category: map['category'] ?? 'Grocery',
      iconName: map['icon_name'] ?? 'shopping_bag',
      unit: map['unit'] ?? 'kg',
      estimatedPriceUnit:
          (map['estimated_price_unit'] as String?)?.isNotEmpty == true
              ? map['estimated_price_unit'] as String
              : (map['unit'] as String? ?? 'kg'),
      plannedQty: (map['planned_qty'] as num?)?.toDouble() ?? 1.0,
      estimatedPrice: (map['estimated_price'] as num?)?.toDouble() ?? 0.0,
      actualQty: (map['actual_qty'] as num?)?.toDouble() ?? 0.0,
      actualUnit: (map['actual_unit'] as String?)?.isNotEmpty == true
          ? map['actual_unit'] as String
          : (map['unit'] as String? ?? 'kg'),
      actualPrice: (map['actual_price'] as num?)?.toDouble() ?? 0.0,
      actualPriceUnit: (map['actual_price_unit'] as String?)?.isNotEmpty == true
          ? map['actual_price_unit'] as String
          : (map['unit'] as String? ?? 'kg'),
      isBought: map['is_bought'] == 1,
      isSkipped: map['is_skipped'] == 1,
      note: map['note'],
    );
  }

  ListItemModel copyWith({
    int? id,
    int? listId,
    int? itemId,
    String? itemNameEn,
    String? itemNameBn,
    String? category,
    String? iconName,
    String? unit,
    String? estimatedPriceUnit,
    double? plannedQty,
    double? estimatedPrice,
    double? actualQty,
    String? actualUnit,
    double? actualPrice,
    String? actualPriceUnit,
    bool? isBought,
    bool? isSkipped,
    String? note,
  }) {
    return ListItemModel(
      id: id ?? this.id,
      listId: listId ?? this.listId,
      itemId: itemId ?? this.itemId,
      itemNameEn: itemNameEn ?? this.itemNameEn,
      itemNameBn: itemNameBn ?? this.itemNameBn,
      category: category ?? this.category,
      iconName: iconName ?? this.iconName,
      unit: unit ?? this.unit,
      estimatedPriceUnit: estimatedPriceUnit ?? this.estimatedPriceUnit,
      plannedQty: plannedQty ?? this.plannedQty,
      estimatedPrice: estimatedPrice ?? this.estimatedPrice,
      actualQty: actualQty ?? this.actualQty,
      actualUnit: actualUnit ?? this.actualUnit,
      actualPrice: actualPrice ?? this.actualPrice,
      actualPriceUnit: actualPriceUnit ?? this.actualPriceUnit,
      isBought: isBought ?? this.isBought,
      isSkipped: isSkipped ?? this.isSkipped,
      note: note ?? this.note,
    );
  }
}

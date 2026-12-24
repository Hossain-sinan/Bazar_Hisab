class MarketPriceModel {
  final int? id;
  final int? itemId;
  final String itemNameEn;
  final String itemNameBn;
  final String category;
  final String unit;
  final double marketPrice;
  final double previousPrice;
  final String advice; // 'buy_now', 'wait', 'normal'
  final String reasonEn;
  final String reasonBn;
  final String confidence; // 'high', 'medium', 'low'
  final String bestDayEn;
  final String bestDayBn;
  final String updatedAt;
  final double lowPrice;
  final double highPrice;
  final String reportDate;
  final String reportLink;
  final String source;
  final String refreshedAt;
  final bool verified;
  final double previousWeekLow;
  final double previousWeekHigh;
  final double previousMonthLow;
  final double previousMonthHigh;
  final double previousYearLow;
  final double previousYearHigh;

  MarketPriceModel({
    this.id,
    this.itemId,
    required this.itemNameEn,
    required this.itemNameBn,
    required this.category,
    required this.unit,
    required this.marketPrice,
    required this.previousPrice,
    required this.advice,
    required this.reasonEn,
    required this.reasonBn,
    required this.confidence,
    required this.bestDayEn,
    required this.bestDayBn,
    required this.updatedAt,
    this.lowPrice = 0,
    this.highPrice = 0,
    this.reportDate = '',
    this.reportLink = '',
    this.source = 'TCB Dhaka retail',
    this.refreshedAt = '',
    this.verified = true,
    this.previousWeekLow = 0,
    this.previousWeekHigh = 0,
    this.previousMonthLow = 0,
    this.previousMonthHigh = 0,
    this.previousYearLow = 0,
    this.previousYearHigh = 0,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'item_id': itemId,
      'item_name_en': itemNameEn,
      'item_name_bn': itemNameBn,
      'category': category,
      'unit': unit,
      'market_price': marketPrice,
      'previous_price': previousPrice,
      'advice': advice,
      'reason_en': reasonEn,
      'reason_bn': reasonBn,
      'confidence': confidence,
      'best_day_en': bestDayEn,
      'best_day_bn': bestDayBn,
      'updated_at': updatedAt,
      'low_price': lowPrice,
      'high_price': highPrice,
      'report_date': reportDate,
      'report_link': reportLink,
      'source': source,
      'refreshed_at': refreshedAt,
      'verified': verified ? 1 : 0,
      'previous_week_low': previousWeekLow,
      'previous_week_high': previousWeekHigh,
      'previous_month_low': previousMonthLow,
      'previous_month_high': previousMonthHigh,
      'previous_year_low': previousYearLow,
      'previous_year_high': previousYearHigh,
    };
  }

  factory MarketPriceModel.fromMap(Map<String, dynamic> map) {
    return MarketPriceModel(
      id: map['id'],
      itemId: map['item_id'] as int?,
      itemNameEn: map['item_name_en'] ?? map['item_name'] ?? '',
      itemNameBn: map['item_name_bn'] ?? map['item_name'] ?? '',
      category: map['category'] ?? 'Grocery',
      unit: map['unit'] ?? 'kg',
      marketPrice: (map['market_price'] as num?)?.toDouble() ?? 0.0,
      previousPrice: (map['previous_price'] as num?)?.toDouble() ?? 0.0,
      advice: map['advice'] ?? 'normal',
      reasonEn: map['reason_en'] ?? map['reason'] ?? '',
      reasonBn: map['reason_bn'] ?? map['reason'] ?? '',
      confidence: map['confidence'] ?? 'medium',
      bestDayEn: map['best_day_en'] ?? 'Friday',
      bestDayBn: map['best_day_bn'] ?? 'শুক্রবার',
      updatedAt: map['updated_at'] ?? DateTime.now().toIso8601String(),
      lowPrice: (map['low_price'] as num?)?.toDouble() ?? 0,
      highPrice: (map['high_price'] as num?)?.toDouble() ?? 0,
      reportDate: map['report_date'] ?? '',
      reportLink: map['report_link'] ?? '',
      source: map['source'] ?? 'TCB Dhaka retail',
      refreshedAt: map['refreshed_at'] ?? '',
      verified: (map['verified'] as int?) != 0,
      previousWeekLow: (map['previous_week_low'] as num?)?.toDouble() ?? 0,
      previousWeekHigh: (map['previous_week_high'] as num?)?.toDouble() ?? 0,
      previousMonthLow: (map['previous_month_low'] as num?)?.toDouble() ?? 0,
      previousMonthHigh: (map['previous_month_high'] as num?)?.toDouble() ?? 0,
      previousYearLow: (map['previous_year_low'] as num?)?.toDouble() ?? 0,
      previousYearHigh: (map['previous_year_high'] as num?)?.toDouble() ?? 0,
    );
  }

  String getName(String lang) => lang == 'bn' ? itemNameBn : itemNameEn;
  String getReason(String lang) => lang == 'bn' ? reasonBn : reasonEn;
  String getBestDay(String lang) => lang == 'bn' ? bestDayBn : bestDayEn;
}

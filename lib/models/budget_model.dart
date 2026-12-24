class BudgetModel {
  final int? id;
  final String period; // 'weekly', 'monthly'
  final String?
      category; // null or 'Overall', 'Grocery', 'Sanitary', 'Household'
  final double amount;
  final String startDate;
  final String endDate;
  final bool isActive;

  BudgetModel({
    this.id,
    required this.period,
    this.category,
    required this.amount,
    required this.startDate,
    required this.endDate,
    this.isActive = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'period': period,
      'category': category,
      'amount': amount,
      'start_date': startDate,
      'end_date': endDate,
      'is_active': isActive ? 1 : 0,
    };
  }

  BudgetModel copyWith({
    int? id,
    String? period,
    String? category,
    double? amount,
    String? startDate,
    String? endDate,
    bool? isActive,
  }) {
    return BudgetModel(
      id: id ?? this.id,
      period: period ?? this.period,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isActive: isActive ?? this.isActive,
    );
  }

  factory BudgetModel.fromMap(Map<String, dynamic> map) {
    return BudgetModel(
      id: map['id'],
      period: map['period'] ?? 'monthly',
      category: map['category'],
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      startDate: map['start_date'] ?? DateTime.now().toIso8601String(),
      endDate: map['end_date'] ?? DateTime.now().toIso8601String(),
      isActive: (map['is_active'] as int?) == 1,
    );
  }
}

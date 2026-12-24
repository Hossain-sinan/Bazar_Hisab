import 'list_item_model.dart';

class BazarListModel {
  final int? id;
  final String title;
  final String date;
  final bool isTemplate;
  final String status; // 'draft', 'completed'
  final double totalEstimated;
  final double totalActual;
  final String? notes;
  final List<ListItemModel> items;

  BazarListModel({
    this.id,
    required this.title,
    required this.date,
    this.isTemplate = false,
    this.status = 'draft',
    this.totalEstimated = 0.0,
    this.totalActual = 0.0,
    this.notes,
    this.items = const [],
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'date': date,
      'is_template': isTemplate ? 1 : 0,
      'status': status,
      'total_estimated': totalEstimated,
      'total_actual': totalActual,
      'notes': notes,
    };
  }

  factory BazarListModel.fromMap(Map<String, dynamic> map,
      {List<ListItemModel>? items}) {
    return BazarListModel(
      id: map['id'],
      title: map['title'] ?? '',
      date: map['date'] ?? DateTime.now().toIso8601String(),
      isTemplate: map['is_template'] == 1,
      status: map['status'] ?? 'draft',
      totalEstimated: (map['total_estimated'] as num?)?.toDouble() ?? 0.0,
      totalActual: (map['total_actual'] as num?)?.toDouble() ?? 0.0,
      notes: map['notes'],
      items: items ?? [],
    );
  }

  BazarListModel copyWith({
    int? id,
    String? title,
    String? date,
    bool? isTemplate,
    String? status,
    double? totalEstimated,
    double? totalActual,
    String? notes,
    List<ListItemModel>? items,
  }) {
    return BazarListModel(
      id: id ?? this.id,
      title: title ?? this.title,
      date: date ?? this.date,
      isTemplate: isTemplate ?? this.isTemplate,
      status: status ?? this.status,
      totalEstimated: totalEstimated ?? this.totalEstimated,
      totalActual: totalActual ?? this.totalActual,
      notes: notes ?? this.notes,
      items: items ?? this.items,
    );
  }
}

class FareModel {
  final int? id;
  final String vehicleType;
  final String fromLocation;
  final String? toLocation;
  final double amount;
  final String? note;
  final String fareDate;
  final String? createdAt;

  FareModel({
    this.id,
    required this.vehicleType,
    required this.fromLocation,
    this.toLocation,
    required this.amount,
    this.note,
    required this.fareDate,
    this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'vehicle_type': vehicleType,
      'from_location': fromLocation,
      'to_location': toLocation,
      'amount': amount,
      'note': note,
      'fare_date': fareDate,
      'created_at': createdAt ?? DateTime.now().toIso8601String(),
    };
  }

  FareModel copyWith({
    int? id,
    String? vehicleType,
    String? fromLocation,
    String? toLocation,
    double? amount,
    String? note,
    String? fareDate,
    String? createdAt,
  }) {
    return FareModel(
      id: id ?? this.id,
      vehicleType: vehicleType ?? this.vehicleType,
      fromLocation: fromLocation ?? this.fromLocation,
      toLocation: toLocation ?? this.toLocation,
      amount: amount ?? this.amount,
      note: note ?? this.note,
      fareDate: fareDate ?? this.fareDate,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory FareModel.fromMap(Map<String, dynamic> map) {
    return FareModel(
      id: map['id'],
      vehicleType: map['vehicle_type'] ?? 'rickshaw',
      fromLocation: map['from_location'] ?? '',
      toLocation: map['to_location'],
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      note: map['note'],
      fareDate: map['fare_date'] ?? DateTime.now().toIso8601String(),
      createdAt: map['created_at'],
    );
  }
}

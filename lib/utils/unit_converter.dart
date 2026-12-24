class UnitConverter {
  // Base units for each category
  static const Map<String, String> _baseUnits = {
    'kg': 'kg',
    'g': 'kg',
    'gm': 'kg',
    'litre': 'litre',
    'ml': 'litre',
    'pcs': 'pcs',
    'dozen': 'pcs',
    'hali': 'pcs',
    'piece': 'pcs',
    'packet': 'pcs',
    'bag': 'kg',
    'bottle': 'litre',
    'can': 'litre',
    'box': 'pcs',
    'tin': 'kg',
  };

  // Conversion factors to base unit
  static const Map<String, double> _toBaseUnit = {
    'kg': 1.0,
    'g': 0.001,
    'gm': 0.001,
    'litre': 1.0,
    'ml': 0.001,
    'pcs': 1.0,
    'dozen': 12.0,
    'hali': 4.0,
    'piece': 1.0,
    'packet': 1.0,
    'bag': 25.0, // typical bag is 25kg
    'bottle': 1.0, // typical bottle is 1 litre
    'can': 0.5, // typical can is 500ml
    'box': 1.0,
    'tin': 15.0, // typical tin is 15kg
  };

  static String getBaseUnit(String unit) {
    return _baseUnits[unit.toLowerCase()] ?? unit;
  }

  static double convertToBaseUnit(double quantity, String fromUnit) {
    final factor = _toBaseUnit[fromUnit.toLowerCase()] ?? 1.0;
    return quantity * factor;
  }

  static double convertFromBaseUnit(double baseQuantity, String toUnit) {
    final factor = _toBaseUnit[toUnit.toLowerCase()] ?? 1.0;
    return baseQuantity / factor;
  }

  static double convert(double quantity, String fromUnit, String toUnit) {
    final baseQty = convertToBaseUnit(quantity, fromUnit);
    return convertFromBaseUnit(baseQty, toUnit);
  }

  static double getPricePerBaseUnit(double pricePerUnit, String unit) {
    final factor = _toBaseUnit[unit.toLowerCase()] ?? 1.0;
    return pricePerUnit / factor;
  }

  static String formatQuantity(double quantity, String unit) {
    if (unit == 'g' || unit == 'ml') {
      if (quantity >= 1000) {
        return '${(quantity / 1000).toStringAsFixed(quantity % 1000 == 0 ? 0 : 2)} ${unit == 'g' ? 'kg' : 'litre'}';
      }
    }
    if (quantity == quantity.toInt()) {
      return '${quantity.toInt()} $unit';
    }
    return '${quantity.toStringAsFixed(2)} $unit';
  }

  static bool areCompatible(String unit1, String unit2) {
    final base1 = getBaseUnit(unit1);
    final base2 = getBaseUnit(unit2);
    return base1 == base2;
  }

  static List<String> getCompatibleUnits(String unit) {
    final base = getBaseUnit(unit);
    return _baseUnits.entries
        .where((entry) => entry.value == base)
        .map((entry) => entry.key)
        .toList();
  }

  static List<String> getUnitsForFamily(String family) {
    return _baseUnits.entries
        .where((entry) => entry.value == family)
        .map((entry) => entry.key)
        .toList();
  }

  static String getFamily(String unit) {
    return getBaseUnit(unit);
  }
}

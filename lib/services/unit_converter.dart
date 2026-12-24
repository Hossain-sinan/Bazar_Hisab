class UnitConverter {
  // Families: weight, volume, count, package
  static const String familyWeight = 'weight';
  static const String familyVolume = 'volume';
  static const String familyCount = 'count';
  static const String familyPackage = 'package';

  // Return family for a unit string
  static String getFamily(String unit) {
    switch (unit.toLowerCase()) {
      case 'kg':
      case 'gm':
      case 'pao':
      case 'পোয়া':
      case 'কেজি':
      case 'গ্রাম':
        return familyWeight;
      case 'litre':
      case 'liter':
      case 'ml':
      case 'লিটার':
      case 'মিলি':
        return familyVolume;
      case 'piece':
      case 'pc':
      case 'dozen':
      case 'hali':
      case 'টি':
      case 'ডজন':
      case 'হালি':
        return familyCount;
      default:
        return familyPackage;
    }
  }

  // Factor relative to base unit of family:
  // Weight base: kg (kg=1.0, gm=0.001, pao=0.25)
  // Volume base: litre (litre=1.0, ml=0.001)
  // Count base: piece (piece=1.0, dozen=12.0, hali=4.0)
  static double getFactorToBase(String unit) {
    switch (unit.toLowerCase()) {
      case 'kg':
      case 'কেজি':
        return 1.0;
      case 'gm':
      case 'গ্রাম':
        return 0.001;
      case 'pao':
      case 'পোয়া':
        return 0.25;
      case 'litre':
      case 'liter':
      case 'লিটার':
        return 1.0;
      case 'ml':
      case 'মিলি':
        return 0.001;
      case 'piece':
      case 'pc':
      case 'টি':
        return 1.0;
      case 'dozen':
      case 'ডজন':
        return 12.0;
      case 'hali':
      case 'হালি':
        return 4.0;
      default:
        return 1.0;
    }
  }

  /// Calculates total price given unit price for [priceUnit] and actual quantity in [qtyUnit].
  /// Example 1: priceUnit = 'kg', unitPrice = 120, qtyUnit = 'gm', qty = 750
  ///   Price per base kg = 120 / 1.0 = 120.
  ///   Qty in base kg = 750 * 0.001 = 0.75 kg.
  ///   Total = 120 * 0.75 = 90.0.
  /// Example 2: priceUnit = 'hali', unitPrice = 48, qtyUnit = 'piece', qty = 2
  ///   Price per piece = 48 / 4.0 = 12.
  ///   Total = 12 * 2 = 24.0.
  static double calculateTotalPrice({
    required double unitPrice,
    required String priceUnit,
    required double quantity,
    required String quantityUnit,
  }) {
    String priceFamily = getFamily(priceUnit);
    String qtyFamily = getFamily(quantityUnit);

    if (priceFamily != qtyFamily || priceFamily == familyPackage) {
      // Direct multiplication if non-convertible or package
      return unitPrice * quantity;
    }

    double priceFactor = getFactorToBase(priceUnit);
    double qtyFactor = getFactorToBase(quantityUnit);

    // Price per 1 base unit
    double pricePerBaseUnit = unitPrice / priceFactor;
    // Quantity in base units
    double qtyInBaseUnit = quantity * qtyFactor;

    return pricePerBaseUnit * qtyInBaseUnit;
  }

  /// Normalizes quantity & unit to standard base unit for price history tracking (e.g. per kg or per litre or per pc)
  static double getPricePerBaseUnit(double unitPrice, String priceUnit) {
    double factor = getFactorToBase(priceUnit);
    return unitPrice / factor;
  }

  static double convert(double quantity, String fromUnit, String toUnit) {
    final fromFamily = getFamily(fromUnit);
    final toFamily = getFamily(toUnit);
    if (fromFamily != toFamily ||
        fromFamily == familyPackage ||
        toFamily == familyPackage) {
      return quantity;
    }
    final inBase = quantity * getFactorToBase(fromUnit);
    return inBase / getFactorToBase(toUnit);
  }

  static List<String> getUnitsForFamily(String family) {
    switch (family) {
      case familyWeight:
        return ['kg', 'gm', 'pao'];
      case familyVolume:
        return ['litre', 'ml'];
      case familyCount:
        return ['piece', 'hali', 'dozen'];
      default:
        return ['packet', 'bottle', 'box', 'bundle', 'piece'];
    }
  }
}

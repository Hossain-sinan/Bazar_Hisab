import 'package:flutter_test/flutter_test.dart';
import 'package:bazar_hisab/services/unit_converter.dart';

void main() {
  test('egg dozen and hali conversions match', () {
    expect(UnitConverter.getFactorToBase('dozen'), 12);
    expect(UnitConverter.getFactorToBase('hali'), 4);
    expect(
      UnitConverter.convert(1, 'dozen', 'hali'),
      3,
    );
  });

  test('egg price in base pieces is normalized', () {
    expect(UnitConverter.getPricePerBaseUnit(48, 'hali'), 12);
    expect(UnitConverter.getPricePerBaseUnit(144, 'dozen'), 12);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bazar_hisab/models/fare_model.dart';
import 'package:bazar_hisab/models/list_item_model.dart';
import 'package:bazar_hisab/screens/budget_screen.dart';
import 'package:bazar_hisab/screens/fare_screen.dart';
import 'package:bazar_hisab/screens/home_screen.dart';
import 'package:bazar_hisab/services/unit_converter.dart';

void main() {
  test('unit conversion and item serialization retain line totals', () {
    final item = ListItemModel(
      id: 8,
      listId: 3,
      itemNameEn: 'Onion',
      itemNameBn: 'পেঁয়াজ',
      category: 'Grocery',
      iconName: 'shopping_bag',
      unit: 'kg',
      estimatedPrice: 60,
      estimatedPriceUnit: 'kg',
      actualQty: 750,
      actualUnit: 'gm',
      actualPrice: 60,
      actualPriceUnit: 'kg',
      isBought: true,
    );

    expect(item.actualTotal, 45);
    expect(
      item.getPriceLine('en'),
      '৳60.00/kg × 750 gm = ৳45.00',
    );
    expect(
      item.getPriceLine('bn'),
      '৳৬০.০০/kg × ৭৫০ gm = ৳৪৫.০০',
    );
    final stored = item.toMap(3);
    expect(stored['actual_total'], 45);
    expect(stored['actual_unit'], 'gm');
    expect(stored['actual_price_unit'], 'kg');
    expect(ListItemModel.fromMap(stored).actualTotal, 45);

    final edited = item.copyWith(actualQty: 1, actualUnit: 'kg');
    expect(edited.actualTotal, 60);
    expect(
      UnitConverter.calculateTotalPrice(
        unitPrice: 48,
        priceUnit: 'hali',
        quantity: 2,
        quantityUnit: 'piece',
      ),
      24,
    );
  });

  testWidgets('purchase editor accepts different price and quantity units',
      (tester) async {
    Map<String, dynamic>? result;
    final item = ListItemModel(
      itemNameEn: 'Onion',
      itemNameBn: 'পেঁয়াজ',
      category: 'Grocery',
      iconName: 'shopping_bag',
      unit: 'kg',
      plannedQty: 1,
      estimatedPrice: 60,
      estimatedPriceUnit: 'kg',
    );
    await _pumpDialog<Map<String, dynamic>>(
      tester,
      (context) => ItemPurchaseDialog(item: item, language: 'en'),
      (value) => result = value,
    );

    await tester.enterText(
      find.byKey(const Key('purchase-price')),
      '60',
    );
    await tester.enterText(
      find.byKey(const Key('purchase-quantity')),
      '750',
    );
    await _selectUnit(tester, 'purchase-quantity-unit', 'gm');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(result?['price'], 60);
    expect(result?['priceUnit'], 'kg');
    expect(result?['quantity'], 750);
    expect(result?['quantityUnit'], 'gm');
    expect(
      UnitConverter.calculateTotalPrice(
        unitPrice: result!['price'] as double,
        priceUnit: result!['priceUnit'] as String,
        quantity: result!['quantity'] as double,
        quantityUnit: result!['quantityUnit'] as String,
      ),
      45,
    );
  });

  testWidgets('fare editor rejects invalid amounts and saves valid fares',
      (tester) async {
    FareModel? result;
    await _pumpDialog<FareModel>(
      tester,
      (_) => const FareEditorDialog(language: 'en'),
      (value) => result = value,
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a fare amount greater than zero'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('fare-from')), 'Market');
    await tester.enterText(find.byKey(const Key('fare-amount')), '50');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(result?.amount, 50);
    expect(result?.vehicleType, 'rickshaw');
    expect(result?.fromLocation, 'Market');
    expect(FareModel.fromMap(result!.toMap()).amount, 50);
  });

  testWidgets('budget editor rejects invalid values and parses Bangla digits',
      (tester) async {
    Map<String, dynamic>? result;
    await _pumpDialog<Map<String, dynamic>>(
      tester,
      (_) => const BudgetEditorDialog(
        language: 'bn',
        initialPeriod: 'monthly',
        initialCategory: null,
        initialAmount: 0,
        allowPeriodChange: false,
        allowCategoryChange: false,
      ),
      (value) => result = value,
    );

    await tester.tap(find.text('সংরক্ষণ করুন'));
    await tester.pumpAndSettle();
    expect(find.text('শূন্যের বেশি একটি পরিমাণ লিখুন'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('budget-amount')), 'abc');
    await tester.tap(find.text('সংরক্ষণ করুন'));
    await tester.pumpAndSettle();
    expect(find.text('শূন্যের বেশি একটি পরিমাণ লিখুন'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('budget-amount')), '0');
    await tester.tap(find.text('সংরক্ষণ করুন'));
    await tester.pumpAndSettle();
    expect(find.text('শূন্যের বেশি একটি পরিমাণ লিখুন'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('budget-amount')), '১৫০০০');
    await tester.tap(find.text('সংরক্ষণ করুন'));
    await tester.pumpAndSettle();

    expect(result?['amount'], 15000);
    expect(result?['period'], 'monthly');
  });
}

Future<void> _pumpDialog<T>(
  WidgetTester tester,
  Widget Function(BuildContext context) dialog,
  void Function(T? value) onResult,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            onPressed: () async {
              final result = await showDialog<T>(
                context: context,
                builder: dialog,
              );
              onResult(result);
            },
            child: const Text('Open dialog'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open dialog'));
  await tester.pumpAndSettle();
}

Future<void> _selectUnit(
  WidgetTester tester,
  String key,
  String unit,
) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(unit).last);
  await tester.pumpAndSettle();
}

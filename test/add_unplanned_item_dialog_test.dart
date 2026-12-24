import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bazar_hisab/screens/home_screen.dart';

void main() {
  testWidgets('custom item form preserves and returns entered values',
      (WidgetTester tester) async {
    Map<String, dynamic>? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                result = await showDialog<Map<String, dynamic>>(
                  context: context,
                  builder: (_) => const AddUnplannedItemDialog(language: 'en'),
                );
              },
              child: const Text('Open form'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open form'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Enter an item name'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('custom-item-name-en')),
      'Rice',
    );
    await tester.enterText(
      find.byKey(const Key('custom-item-price')),
      '72.50',
    );
    await tester.enterText(
      find.byKey(const Key('custom-item-quantity')),
      '2.5',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!['itemName'], 'Rice');
    expect(result!['itemNameBn'], 'Rice');
    expect(result!['price'], 72.5);
    expect(result!['qty'], 2.5);
    expect(result!['unit'], 'kg');
  });
}

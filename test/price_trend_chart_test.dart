import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bazar_hisab/charts/price_trend_chart.dart';
import 'package:bazar_hisab/models/price_history_model.dart';

void main() {
  testWidgets('shows a bilingual hint for a single purchase', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PriceTrendChart(
            priceHistory: [_purchase(60, DateTime.now())],
            itemName: 'Onion',
            unit: 'kg',
            days: 30,
            language: 'bn',
          ),
        ),
      ),
    );

    expect(
      find.text('চার্ট দেখতে এই পণ্যটি কমপক্ষে ২ বার কিনুন'),
      findsOneWidget,
    );
    expect(find.byType(LineChart), findsNothing);
  });

  testWidgets('draws a chart for two purchases in the selected range',
      (tester) async {
    final today = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PriceTrendChart(
            priceHistory: [
              _purchase(60, today.subtract(const Duration(days: 1))),
              _purchase(66, today),
            ],
            itemName: 'Onion',
            unit: 'kg',
            days: 30,
            language: 'en',
          ),
        ),
      ),
    );

    expect(find.byType(LineChart), findsOneWidget);
    expect(find.text('Trend: +10.0%'), findsOneWidget);
  });
}

PriceHistoryModel _purchase(double price, DateTime date) => PriceHistoryModel(
      itemNameEn: 'Onion',
      itemNameBn: 'পেঁয়াজ',
      unit: 'kg',
      pricePerUnit: price,
      pricePerBaseUnit: price,
      purchaseDate: date.toIso8601String(),
    );

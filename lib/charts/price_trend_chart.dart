import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:bazar_hisab/models/price_history_model.dart';
import 'package:bazar_hisab/utils/app_translations.dart';

// Chart spot with purchase date for chart labeling
class ChartSpot {
  final double x;
  final double y;
  final DateTime purchaseDate;

  ChartSpot({
    required this.x,
    required this.y,
    required this.purchaseDate,
  });
}

class PriceTrendChart extends StatelessWidget {
  final List<PriceHistoryModel> priceHistory;
  final String itemName;
  final String unit;
  final int days; // 7, 30, 180, 365
  final String language;

  const PriceTrendChart({
    Key? key,
    required this.priceHistory,
    required this.itemName,
    required this.unit,
    required this.days,
    required this.language,
  }) : super(key: key);

  // Get data points for the chart within the specified days
  List<ChartSpot> _getChartData() {
    final cutoffDate = DateTime.now().subtract(Duration(days: days));
    final filtered = priceHistory.where((ph) {
      if (ph.purchaseDate.isEmpty) return false;
      try {
        final date = DateTime.parse(ph.purchaseDate);
        return date.isAfter(cutoffDate) && date.isBefore(DateTime.now());
      } catch (e) {
        return false;
      }
    }).toList();

    // Sort by date
    filtered.sort((a, b) {
      try {
        final da = DateTime.parse(a.purchaseDate);
        final db = DateTime.parse(b.purchaseDate);
        return da.compareTo(db);
      } catch (e) {
        return 0;
      }
    });

    // Return up to 12 data points with purchase date
    final limit = math.min(12, filtered.length);
    final List<ChartSpot> spots = [];

    for (int i = 0; i < limit; i++) {
      final index =
          limit == 1 ? 0 : (i * (filtered.length - 1) / (limit - 1)).round();
      final ph = filtered[index];
      try {
        final date = DateTime.parse(ph.purchaseDate);
        spots.add(ChartSpot(
          x: i.toDouble(),
          y: ph.pricePerBaseUnit,
          purchaseDate: date,
        ));
      } catch (e) {
        // Skip invalid entries
      }
    }

    return spots;
  }

  // Get average price for the period
  double _getAveragePrice() {
    final data = _getChartData();
    if (data.isEmpty) return 0.0;

    final total = data.fold(0.0, (sum, spot) => sum + spot.y);
    return total / data.length;
  }

  // Get the latest price
  double _getLatestPrice() {
    final data = _getChartData();
    if (data.isEmpty) return 0.0;
    return data.last.y;
  }

  // Get the price change percent
  String _getPriceChangePercent() {
    final data = _getChartData();
    if (data.length >= 2) {
      final previous = data[data.length - 2].y;
      final last = data.last.y;
      if (previous > 0) {
        final change = ((last - previous) / previous) * 100;
        if (change > 0) return '+${change.toStringAsFixed(1)}%';
        if (change < 0) return '${change.toStringAsFixed(1)}%';
      }
    }
    return '0%';
  }

  @override
  Widget build(BuildContext context) {
    final data = _getChartData();
    if (data.length < 2) {
      return SizedBox(
        height: 150,
        child: Card(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                AppTranslations.getText('price_chart_empty', language),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 200,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    itemName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    AppTranslations.getText(
                      days == 7
                          ? 'period_7_days'
                          : days == 30
                              ? 'period_30_days'
                              : days == 180
                                  ? 'period_6_months'
                                  : 'period_1_year',
                      language,
                    ),
                    style: TextStyle(fontSize: 10, color: Colors.grey[500]),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: LineChart(
                  LineChartData(
                    gridData: const FlGridData(show: true),
                    titlesData: FlTitlesData(
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 22,
                          getTitlesWidget: (value, meta) {
                            if (value.toInt() < data.length) {
                              final ph = data[value.toInt()];
                              final date = AppTranslations.localizeDigits(
                                '${ph.purchaseDate.day.toString().padLeft(2, '0')}-'
                                '${ph.purchaseDate.month.toString().padLeft(2, '0')}',
                                language,
                              );
                              return Text(date,
                                  style: const TextStyle(fontSize: 8));
                            }
                            return const Text('');
                          },
                        ),
                      ),
                      leftTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                    ),
                    borderData: FlBorderData(show: false),
                    lineBarsData: [
                      LineChartBarData(
                        spots:
                            data.map((spot) => FlSpot(spot.x, spot.y)).toList(),
                        color: Colors.green,
                        barWidth: 2,
                        isCurved: true,
                        dotData: const FlDotData(show: false),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '৳${AppTranslations.localizeDigits(_getLatestPrice().toStringAsFixed(0), language)}',
                    style: const TextStyle(fontSize: 12, color: Colors.green),
                  ),
                  Text(
                    '৳${AppTranslations.localizeDigits(_getAveragePrice().toStringAsFixed(0), language)} '
                    '${AppTranslations.getText('average', language)}',
                    style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${AppTranslations.getText('trend', language)}: '
                '${AppTranslations.localizeDigits(_getPriceChangePercent(), language)}',
                style: TextStyle(
                  fontSize: 10,
                  color: _getPriceChangePercent().startsWith('-')
                      ? Colors.red
                      : _getPriceChangePercent().startsWith('+')
                          ? Colors.green
                          : Colors.grey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

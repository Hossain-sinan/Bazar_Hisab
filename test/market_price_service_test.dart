import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:bazar_hisab/services/market_price_service.dart';

void main() {
  test('parses DAM retail prices and Bangla digits, excluding wholesale data',
      () {
    final prices = MarketPriceService.parsePrices(
      '''
      <html><body>
        <h2>ঢাকা মহানগরীর আজকের বাজারদর (খুচরা)</h2>
        <div>পেঁয়াজ - দেশী (প্রতি কেজি) : ৫০ - ৬৫ ▲ ৮.০০ %</div>
        <div>সবজি - আলু (প্রতি কেজি) : ২৫ - ৩০ ≃ ০.০০ %</div>
        <h2>ঢাকা মহানগরীর বাজারদর (পাইকারি)</h2>
        <div>পেঁয়াজ - দেশী (প্রতি কেজি) : ৩৮ - ৫২ ▼ -৩.২৩ %</div>
      </body></html>
      ''',
      fetchedAt: DateTime(2026, 12, 19, 10),
    );

    expect(prices, hasLength(2));
    expect(prices.first.itemNameEn, 'Local Onion');
    expect(prices.first.marketPrice, 57.5);
    expect(prices.first.previousPrice, closeTo(57.5 / 1.08, .01));
    expect(prices.first.advice, 'wait');
    expect(prices.first.confidence, 'low');
    expect(prices.last.marketPrice, 27.5);
    expect(prices.last.advice, 'normal');
  });

  test('reports an unsupported market page instead of returning blank data',
      () {
    expect(
      () => MarketPriceService.parsePrices(
          '<html><body>Unavailable</body></html>'),
      throwsFormatException,
    );
  });

  test('parses valid TCB JSON and rejects a partial report', () {
    final items = List.generate(
      25,
      (index) => {
        'nameEn': 'Item $index',
        'nameBn': 'আইটেম $index',
        'unit': 'kg',
        'low': 50 + index,
        'high': 55 + index,
        'average': 52.5 + index,
        'previous': 51 + index,
      },
    );
    final prices = MarketPriceService.parseTcbJson(jsonEncode({
      'reports': [
        {
          'reportDate': '2026-12-23',
          'pdfLink': 'https://example.com/report.pdf',
          'items': items,
        }
      ],
    }));
    expect(prices, hasLength(25));
    expect(prices.first.marketPrice, 52.5);

    expect(
      () => MarketPriceService.parseTcbJson(jsonEncode({
        'reports': [
          {
            'reportDate': '2026-12-23',
            'items': items.take(5).toList(),
          }
        ],
      })),
      throwsFormatException,
    );
  });

  test('parses the TCB listing and preserves the PDF link', () {
    final reports = MarketPriceService.parseListing(
      '''
      <table><tr>
        <td>১</td>
        <td>ঢাকা মহানগরীর নিত্য প্রয়োজনীয় পণ্যের দৈনিক খুচরা বাজার দর</td>
        <td>২৩-১২-২০২৬</td>
        <td><a href="https://objectstorage.example/report.pdf">PDF</a></td>
      </tr></table>
      ''',
    );
    expect(reports, hasLength(1));
    expect(reports.first.reportDate, '2026-12-23');
    expect(reports.first.pdfLink, 'https://objectstorage.example/report.pdf');
  });

  test('parses snake_case top-level TCB JSON feed', () {
    final items = List.generate(
      25,
      (index) => {
        'name_bn': 'আইটেম $index',
        'name_en': 'Item $index',
        'unit': 'kg',
        'low_price': 50 + index,
        'high_price': 55 + index,
        'average_price': 52.5 + index,
      },
    );
    final prices = MarketPriceService.parseTcbJson(jsonEncode({
      'source': 'TCB Dhaka retail',
      'report_date': '2026-12-23',
      'report_url': 'https://objectstorage.example/report.pdf',
      'items': items,
    }));
    expect(prices, hasLength(25));
    expect(prices.first.reportDate, '2026-12-23');
    expect(prices.first.reportLink, 'https://objectstorage.example/report.pdf');
  });

  test('parses generated Gemini TCB JSON field names', () {
    final items = List.generate(
      25,
      (index) => {
        'name_bn': 'আইটেম $index',
        'name_en': 'Item $index',
        'group': 'other',
        'unit': 'kg',
        'price_low': 50 + index,
        'price_high': 55 + index,
        'price_avg': 52.5 + index,
        'verified': true,
      },
    );
    final prices = MarketPriceService.parseTcbJson(jsonEncode({
      'schema_version': 1,
      'report_date': '2026-12-23',
      'source_url': 'https://objectstorage.example/report.pdf',
      'items': items,
    }));
    expect(prices, hasLength(25));
    expect(prices.first.marketPrice, 52.5);
  });
}

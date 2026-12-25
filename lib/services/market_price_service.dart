import 'dart:convert';

import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../models/market_price_model.dart';
import 'tcb_config.dart';

class MarketPriceService {
  static final Uri defaultSource = Uri.parse(TcbConfig.listingUrl);
  static final Uri sourcePage = defaultSource;

  Future<List<TcbReport>> fetchListing({Uri? source, int pages = 3}) async {
    final base = source ?? defaultSource;
    final reports = <TcbReport>[];
    for (var page = 1; page <= pages; page++) {
      final uri = page == 1 ? base : Uri.parse('${base.toString()}?page=$page');
      final response = await http.get(uri, headers: {
        'User-Agent':
            'Mozilla/5.0 (Linux; Android 10) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'Accept-Language': 'bn-BD,bn;q=0.9,en;q=0.8',
      }).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw HttpException('TCB listing returned ${response.statusCode}.');
      }
      reports.addAll(parseListing(utf8.decode(response.bodyBytes)));
      if (page == 1 && reports.isEmpty) {
        throw const FormatException(
            'The TCB listing format changed or was not recognized.');
      }
    }
    final unique = <String, TcbReport>{};
    for (final report in reports) {
      unique[report.reportDate] = report;
    }
    return unique.values.toList()
      ..sort((a, b) => b.reportDate.compareTo(a.reportDate));
  }

  static List<TcbReport> parseListing(String html) {
    final document = html_parser.parse(html);
    final rows = document.querySelectorAll('tr');
    final reports = <TcbReport>[];
    for (final row in rows) {
      final pdfAnchor = row.querySelector('a[href*=".pdf"]');
      final text = row.text;
      if (pdfAnchor == null ||
          !text.contains('নিত্য') ||
          !text.contains('খুচরা')) {
        continue;
      }
      final dateMatch =
          RegExp(r'([০-৯0-9]{2})-([০-৯0-9]{2})-([০-৯0-9]{4})').firstMatch(text);
      if (dateMatch == null) continue;
      final iso =
          '${_number(dateMatch.group(3)!).toInt().toString().padLeft(4, '0')}-'
          '${_number(dateMatch.group(2)!).toInt().toString().padLeft(2, '0')}-'
          '${_number(dateMatch.group(1)!).toInt().toString().padLeft(2, '0')}';
      final href = pdfAnchor.attributes['href'];
      if (href == null || href.isEmpty) continue;
      reports.add(TcbReport(
        reportDate: iso,
        pdfLink: Uri.parse(href).isAbsolute ? href : 'https://tcb.gov.bd$href',
      ));
    }
    return reports;
  }

  static const Map<String, String> _browserHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 10) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'bn-BD,bn;q=0.9,en;q=0.8',
  };

  Future<List<MarketPriceModel>> fetchTcbJsonFeed({
    required Uri feed,
  }) async {
    final response = await http
        .get(feed, headers: _browserHeaders)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw HttpException('TCB JSON feed returned ${response.statusCode}.');
    }
    return parseTcbJson(utf8.decode(response.bodyBytes));
  }

  static List<MarketPriceModel> parseTcbJson(String jsonText) {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid TCB JSON feed.');
    }
    final reports = decoded['reports'];
    final reportMaps = reports is List
        ? reports
        : decoded['items'] is List
            ? [decoded]
            : const <dynamic>[];
    if (reportMaps.isEmpty) {
      throw const FormatException('TCB JSON feed contains no reports.');
    }
    final prices = <MarketPriceModel>[];
    for (final rawReport in reportMaps) {
      if (rawReport is! Map) continue;
      final report = Map<String, dynamic>.from(rawReport);
      final reportDate = (report['reportDate'] as String?) ??
          (report['date'] as String?) ??
          (report['report_date'] as String?) ??
          '';
      final reportLink = (report['pdfLink'] as String?) ??
          (report['reportLink'] as String?) ??
          (report['report_url'] as String?) ??
          '';
      if (!_isValidReportDate(reportDate)) {
        throw const FormatException(
            'TCB JSON has a missing or invalid report date.');
      }
      final items = report['items'];
      if (reportDate.isEmpty || items is! List) continue;
      for (final rawItem in items) {
        if (rawItem is! Map) continue;
        final item = Map<String, dynamic>.from(rawItem);
        final low = _mapDouble(
            item, ['low', 'lowPrice', 'low_price', 'price_low', 'priceLow']);
        final high = _mapDouble(item,
            ['high', 'highPrice', 'high_price', 'price_high', 'priceHigh']);
        final average = _mapDouble(item, [
          'average',
          'averagePrice',
          'average_price',
          'price_avg',
          'priceAverage'
        ]);
        final current = average > 0 ? average : (low + high) / 2;
        final previous =
            _mapDouble(item, ['previous', 'previousAverage', 'previousPrice']);
        final nameEn = (item['nameEn'] as String?)?.trim() ??
            (item['itemNameEn'] as String?)?.trim() ??
            (item['name_en'] as String?)?.trim() ??
            '';
        final nameBn = (item['nameBn'] as String?)?.trim() ??
            (item['itemNameBn'] as String?)?.trim() ??
            (item['name_bn'] as String?)?.trim() ??
            '';
        final unit = (item['unit'] as String?)?.trim() ?? 'kg';
        final verified =
            item['verified'] is bool ? item['verified'] as bool : true;
        final prevWeek = item['prev_week'] is Map
            ? Map<String, dynamic>.from(item['prev_week'])
            : const <String, dynamic>{};
        final prevMonth = item['prev_month'] is Map
            ? Map<String, dynamic>.from(item['prev_month'])
            : const <String, dynamic>{};
        final prevYear = item['prev_year'] is Map
            ? Map<String, dynamic>.from(item['prev_year'])
            : const <String, dynamic>{};
        final previousWeekLow = _mapDouble(prevWeek, ['low']);
        final previousWeekHigh = _mapDouble(prevWeek, ['high']);
        final previousMonthLow = _mapDouble(prevMonth, ['low']);
        final previousMonthHigh = _mapDouble(prevMonth, ['high']);
        final previousYearLow = _mapDouble(prevYear, ['low']);
        final previousYearHigh = _mapDouble(prevYear, ['high']);
        if (nameEn.isEmpty ||
            nameBn.isEmpty ||
            low <= 0 ||
            high <= 0 ||
            current <= 0 ||
            low > high ||
            (average > 0 && (average < low || average > high))) {
          continue;
        }
        final change = previous > 0 ? current - previous : 0;
        final percent = previous > 0 ? change / previous * 100 : 0;
        prices.add(MarketPriceModel(
          itemNameEn: nameEn,
          itemNameBn: nameBn,
          category: (item['group'] as String?) ?? 'Grocery',
          unit: unit,
          marketPrice: current,
          previousPrice: previous,
          lowPrice: low,
          highPrice: high,
          reportDate: reportDate,
          reportLink: reportLink,
          source: 'TCB Dhaka retail',
          refreshedAt: DateTime.now().toIso8601String(),
          verified: verified,
          previousWeekLow: previousWeekLow,
          previousWeekHigh: previousWeekHigh,
          previousMonthLow: previousMonthLow,
          previousMonthHigh: previousMonthHigh,
          previousYearLow: previousYearLow,
          previousYearHigh: previousYearHigh,
          advice: change < 0
              ? 'buy_now'
              : change > 0
                  ? 'wait'
                  : 'normal',
          reasonEn: percent == 0
              ? 'Published TCB price is stable'
              : 'Published TCB price changed ${percent.abs().toStringAsFixed(1)}%',
          reasonBn: percent == 0
              ? 'পিটিসিবির প্রকাশিত দাম স্থিতিশীল'
              : 'পিটিসিবির প্রকাশিত দাম ${percent.abs().toStringAsFixed(1)}% পরিবর্তিত',
          confidence: previous > 0 ? 'high' : 'medium',
          bestDayEn: '',
          bestDayBn: '',
          updatedAt: reportDate,
        ));
      }
    }
    if (prices.length < 25) {
      throw const FormatException(
          'Parsed report had too few valid items and was rejected.');
    }
    return prices;
  }

  static bool _isValidReportDate(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return false;
    return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value);
  }

  static double _mapDouble(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value is num) return value.toDouble();
      if (value is String) return _number(value);
    }
    return 0;
  }

  Future<List<MarketPriceModel>> fetchPrices({Uri? source}) async {
    final response = await http
        .get(source ?? defaultSource, headers: _browserHeaders)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw HttpException('Market source returned ${response.statusCode}.');
    }
    return parsePrices(utf8.decode(response.bodyBytes));
  }

  static List<MarketPriceModel> parsePrices(
    String html, {
    DateTime? fetchedAt,
  }) {
    final document = html_parser.parse(html);
    final pageText = _visibleText(document);
    final retailHeading = pageText.indexOf('আজকের');
    if (retailHeading < 0) {
      throw const FormatException('Could not find DAM retail price section.');
    }
    final wholesaleHeading = pageText.indexOf('পাইকারি', retailHeading);
    if (wholesaleHeading < 0) {
      throw const FormatException('Could not find DAM retail price section.');
    }
    final retailText = pageText.substring(retailHeading, wholesaleHeading);
    final productPattern = RegExp(
      r'(মোরগ/মুরগী|সয়াবিন|সয়াবিন|পামওয়েল|পেঁয়াজ|পেঁয়াজ|কাঁচা মরিচ|'
      r'মিষ্টি কুমড়া|কাঁচা পেঁপে|মুরগী|তেলাপিয়া|পাঙ্গাস|রসুন|সরিষা|'
      r'বেগুন|কাতল|ছোলা|মসুর|মুগ|আটা|চিনি|আদা|আলু|লাউ|শসা|রুই|'
      r'চাল|মাংস|ডিম|কলা)[^:|]{0,100}:\s*'
      r'([0-9০-৯,.]+)\s*-\s*([0-9০-৯,.]+)'
      r'(?:\s*(?:▲|▼|≃)\s*([+-]?[0-9০-৯,.]+)\s*%)?',
    );
    final products = productPattern.allMatches(retailText);

    final updatedAt = (fetchedAt ?? DateTime.now()).toIso8601String();
    final prices = <MarketPriceModel>[];
    final seen = <String>{};
    for (final match in products) {
      final bengaliName = match.group(0)!.split(':').first.trim();
      final categoryName = match.group(1)!;
      final currentPrice =
          (_number(match.group(2)!) + _number(match.group(3)!)) / 2;
      final changePercent =
          match.group(4) == null ? 0.0 : _number(match.group(4)!);
      if (currentPrice <= 0) continue;

      final englishName = _englishName(categoryName);
      if (!seen.add(englishName)) continue;
      final previousPrice = changePercent == 0
          ? currentPrice
          : currentPrice / (1 + changePercent / 100);
      final advice = changePercent < -1
          ? 'buy_now'
          : changePercent > 1
              ? 'wait'
              : 'normal';
      final reasonEn = changePercent < 0
          ? 'Published price fell ${changePercent.abs().toStringAsFixed(1)}% today'
          : changePercent > 0
              ? 'Published price rose ${changePercent.toStringAsFixed(1)}% today'
              : 'Published price is stable today';
      final reasonBn = changePercent < 0
          ? 'প্রকাশিত দাম আজ ${changePercent.abs().toStringAsFixed(1)}% কমেছে'
          : changePercent > 0
              ? 'প্রকাশিত দাম আজ ${changePercent.toStringAsFixed(1)}% বেড়েছে'
              : 'প্রকাশিত দাম আজ স্থিতিশীল';
      prices.add(MarketPriceModel(
        itemNameEn: englishName,
        itemNameBn: bengaliName,
        category: 'Grocery',
        unit: _unit(bengaliName),
        marketPrice: currentPrice,
        previousPrice: previousPrice,
        advice: advice,
        reasonEn: reasonEn,
        reasonBn: reasonBn,
        confidence: 'low',
        bestDayEn: '',
        bestDayBn: '',
        updatedAt: updatedAt,
      ));
    }
    if (prices.isEmpty) {
      throw const FormatException('No retail product prices were recognized.');
    }
    return prices;
  }

  static String _visibleText(html_dom.Node node) {
    if (node is html_dom.Text) return node.text;
    if (node is html_dom.Element &&
        const {'script', 'style', 'noscript'}.contains(node.localName)) {
      return '';
    }
    final blockTags = {
      'br',
      'div',
      'p',
      'li',
      'tr',
      'td',
      'h1',
      'h2',
      'h3',
      'section',
    };
    final isBlock =
        node is html_dom.Element && blockTags.contains(node.localName);
    return node.nodes.map(_visibleText).join(isBlock ? ' | ' : ' ');
  }

  static double _number(String value) {
    final english =
        value.replaceAll(',', '').replaceAllMapped(RegExp(r'[০-৯]'), (match) {
      return String.fromCharCode(match.group(0)!.codeUnitAt(0) - 0x09B6);
    });
    return double.tryParse(english) ?? 0;
  }

  static String _englishName(String category) {
    final base = switch (category) {
      'চাল' => 'Rice',
      'আটা' => 'Flour',
      'মসুর' => 'Lentils',
      'মুগ' => 'Mung beans',
      'ছোলা' => 'Chickpeas',
      'সয়াবিন' || 'সয়াবিন' => 'Soybean Oil',
      'পামওয়েল' => 'Palm Oil',
      'পেঁয়াজ' || 'পেঁয়াজ' => 'Local Onion',
      'কাঁচা মরিচ' => 'Green chili',
      'মিষ্টি কুমড়া' => 'Pumpkin',
      'কাঁচা পেঁপে' => 'Green papaya',
      'মুরগী' || 'মোরগ/মুরগী' => 'Chicken',
      'তেলাপিয়া' => 'Tilapia',
      'পাঙ্গাস' => 'Pangasius',
      'রসুন' => 'Garlic',
      'সরিষা' => 'Mustard oil',
      'বেগুন' => 'Eggplant',
      'কাতল' => 'Catla fish',
      'চিনি' => 'Sugar',
      'আদা' => 'Ginger',
      'আলু' => 'Potato',
      'লাউ' => 'Bottle gourd',
      'শসা' => 'Cucumber',
      'রুই' => 'Rohu fish',
      'মাংস' => 'Meat',
      'ডিম' => 'Egg',
      'কলা' => 'Banana',
      _ => category,
    };
    return base;
  }

  static String _unit(String label) {
    if (label.contains('লিটার')) return 'litre';
    if (label.contains('৪ টি')) return 'hali';
    if (label.contains('ডিম') || label.contains('প্রতিটি')) return 'piece';
    return 'kg';
  }
}

class TcbFeedNotConfiguredException implements Exception {}

class TcbReport {
  final String reportDate;
  final String pdfLink;

  const TcbReport({
    required this.reportDate,
    required this.pdfLink,
  });
}

class HttpException implements Exception {
  final String message;
  const HttpException(this.message);

  @override
  String toString() => message;
}

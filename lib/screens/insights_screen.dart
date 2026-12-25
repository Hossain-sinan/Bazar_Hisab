import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/list_item_model.dart';
import '../models/market_price_model.dart';
import '../models/price_history_model.dart';
import '../providers/theme_provider.dart';
import '../services/database_service.dart';
import '../services/market_price_service.dart';
import '../services/notification_service.dart';
import '../services/tcb_config.dart';
import '../utils/app_translations.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightItem {
  final String en;
  final String bn;
  final String unit;
  final IconData icon;
  final String group;

  const _InsightItem({
    required this.en,
    required this.bn,
    required this.unit,
    required this.icon,
    required this.group,
  });
}

class _RefreshError {
  final int step;
  final String stepLabelEn;
  final String stepLabelBn;
  final String host;
  final int? statusCode;
  final String exceptionType;
  final String messageEn;
  final String messageBn;
  final DateTime time;
  final String buildType;

  const _RefreshError({
    required this.step,
    required this.stepLabelEn,
    required this.stepLabelBn,
    required this.host,
    this.statusCode,
    required this.exceptionType,
    required this.messageEn,
    required this.messageBn,
    required this.time,
    required this.buildType,
  });
}

class _InsightsScreenState extends State<InsightsScreen> {
  final _db = DatabaseService();
  final _marketService = MarketPriceService();
  final _notifications = NotificationService();
  final _secureStorage = const FlutterSecureStorage();

  bool _loading = true;
  bool _refreshing = false;
  Timer? _dailyRefreshTimer;
  String _language = 'en';
  String _search = '';
  String _filter = 'all';
  String _sort = 'name';
  String _group = 'masala';
  String? _error;
  _RefreshError? _errorDetail;
  String? _statusMessage;
  String _lastRefreshed = '';
  String _latestReportDate = '';
  List<PriceHistoryModel> _history = [];
  List<MarketPriceModel> _market = [];
  Set<String> _watchlist = {};
  Map<String, Map<String, dynamic>> _alerts = {};
  List<_InsightItem> _customItems = [];

  static const _groups = <String, String>{
    'masala': 'Masala / মশলা',
    'mudi': 'Mudi / মুদি',
    'egg': 'Egg / ডিম',
    'meat': 'Meat / গোশত',
    'chicken': 'Chicken / মুরগি',
    'vegetables': 'Vegetables / সবজি',
    'fish': 'Fish / মাছ',
    'fruits': 'Fruits / ফল',
    'other': 'Other / অন্যান্য',
  };

  String get _buildType => kReleaseMode ? 'release' : 'debug';

  static const _baseItems = <_InsightItem>[
    _InsightItem(
        en: 'Onion',
        bn: 'পেঁয়াজ',
        unit: 'kg',
        icon: Icons.circle,
        group: 'masala'),
    _InsightItem(
        en: 'Garlic', bn: 'রসুন', unit: 'kg', icon: Icons.eco, group: 'masala'),
    _InsightItem(
        en: 'Ginger', bn: 'আদা', unit: 'kg', icon: Icons.spa, group: 'masala'),
    _InsightItem(
        en: 'Dry chilli',
        bn: 'শুকনা মরিচ',
        unit: 'kg',
        icon: Icons.whatshot,
        group: 'masala'),
    _InsightItem(
        en: 'Green chilli',
        bn: 'কাঁচা মরিচ',
        unit: 'kg',
        icon: Icons.local_fire_department,
        group: 'masala'),
    _InsightItem(
        en: 'Turmeric',
        bn: 'হলুদ',
        unit: 'gm',
        icon: Icons.tonality,
        group: 'masala'),
    _InsightItem(
        en: 'Coriander',
        bn: 'ধনে',
        unit: 'gm',
        icon: Icons.grass,
        group: 'masala'),
    _InsightItem(
        en: 'Cumin',
        bn: 'জিরা',
        unit: 'gm',
        icon: Icons.grain,
        group: 'masala'),
    _InsightItem(
        en: 'Cardamom',
        bn: 'এলাচ',
        unit: 'gm',
        icon: Icons.blur_circular,
        group: 'masala'),
    _InsightItem(
        en: 'Cinnamon',
        bn: 'দারচিনি',
        unit: 'gm',
        icon: Icons.stacked_line_chart,
        group: 'masala'),
    _InsightItem(
        en: 'Clove',
        bn: 'লবঙ্গ',
        unit: 'gm',
        icon: Icons.bubble_chart,
        group: 'masala'),
    _InsightItem(
        en: 'Bay leaf',
        bn: 'তেজপাতা',
        unit: 'piece',
        icon: Icons.energy_savings_leaf,
        group: 'masala'),
    _InsightItem(
        en: 'Soybean Oil',
        bn: 'সয়াবিন তেল',
        unit: 'litre',
        icon: Icons.opacity,
        group: 'mudi'),
    _InsightItem(
        en: 'Miniket Rice',
        bn: 'মিনিকেট চাল',
        unit: 'kg',
        icon: Icons.rice_bowl,
        group: 'mudi'),
    _InsightItem(
        en: 'Nazirshail Rice',
        bn: 'নাজিরশাইল চাল',
        unit: 'kg',
        icon: Icons.rice_bowl,
        group: 'mudi'),
    _InsightItem(
        en: 'Chinigura Rice',
        bn: 'চিনিগুঁড়া চাল',
        unit: 'kg',
        icon: Icons.rice_bowl,
        group: 'mudi'),
    _InsightItem(
        en: 'Atap Rice',
        bn: 'আতপ চাল',
        unit: 'kg',
        icon: Icons.rice_bowl,
        group: 'mudi'),
    _InsightItem(
        en: 'Basmati Rice',
        bn: 'বাসমতি চাল',
        unit: 'kg',
        icon: Icons.rice_bowl,
        group: 'mudi'),
    _InsightItem(
        en: 'Polao Rice',
        bn: 'পোলাও চাল',
        unit: 'kg',
        icon: Icons.rice_bowl,
        group: 'mudi'),
    _InsightItem(
        en: 'Sugar', bn: 'চিনি', unit: 'kg', icon: Icons.cookie, group: 'mudi'),
    _InsightItem(
        en: 'Salt', bn: 'লবণ', unit: 'kg', icon: Icons.science, group: 'mudi'),
    _InsightItem(
        en: 'Flour',
        bn: 'আটা',
        unit: 'kg',
        icon: Icons.bakery_dining,
        group: 'mudi'),
    _InsightItem(
        en: 'Masoor dal',
        bn: 'মসুর ডাল',
        unit: 'kg',
        icon: Icons.circle_outlined,
        group: 'mudi'),
    _InsightItem(
        en: 'Mung dal',
        bn: 'মুগ ডাল',
        unit: 'kg',
        icon: Icons.circle_outlined,
        group: 'mudi'),
    _InsightItem(
        en: 'Chola',
        bn: 'ছোলা',
        unit: 'kg',
        icon: Icons.circle_outlined,
        group: 'mudi'),
    _InsightItem(
        en: 'Motor dal',
        bn: 'মটর ডাল',
        unit: 'kg',
        icon: Icons.circle_outlined,
        group: 'mudi'),
    _InsightItem(
        en: 'Khesari dal',
        bn: 'খেসারি ডাল',
        unit: 'kg',
        icon: Icons.circle_outlined,
        group: 'mudi'),
    _InsightItem(
        en: 'Potato', bn: 'আলু', unit: 'kg', icon: Icons.circle, group: 'mudi'),
    _InsightItem(
        en: 'Farm Egg',
        bn: 'ফার্ম ডিম',
        unit: 'dozen',
        icon: Icons.egg,
        group: 'egg'),
    _InsightItem(
        en: 'Farm Egg',
        bn: 'ফার্ম ডিম',
        unit: 'hali',
        icon: Icons.egg,
        group: 'egg'),
    _InsightItem(
        en: 'Desi Egg',
        bn: 'দেশি ডিম',
        unit: 'dozen',
        icon: Icons.egg_outlined,
        group: 'egg'),
    _InsightItem(
        en: 'Desi Egg',
        bn: 'দেশি ডিম',
        unit: 'hali',
        icon: Icons.egg_outlined,
        group: 'egg'),
    _InsightItem(
        en: 'Beef',
        bn: 'গরুর মাংস',
        unit: 'kg',
        icon: Icons.set_meal,
        group: 'meat'),
    _InsightItem(
        en: 'Mutton',
        bn: 'খাসির মাংস',
        unit: 'kg',
        icon: Icons.set_meal,
        group: 'meat'),
    _InsightItem(
        en: 'Goat',
        bn: 'ছাগলের মাংস',
        unit: 'kg',
        icon: Icons.set_meal,
        group: 'meat'),
    _InsightItem(
        en: 'Buffalo',
        bn: 'মহিষের মাংস',
        unit: 'kg',
        icon: Icons.set_meal,
        group: 'meat'),
    _InsightItem(
        en: 'Broiler Chicken',
        bn: 'ব্রয়লার মুরগি',
        unit: 'kg',
        icon: Icons.pets,
        group: 'chicken'),
    _InsightItem(
        en: 'Sonali Chicken',
        bn: 'সোনালী মুরগি',
        unit: 'kg',
        icon: Icons.pets,
        group: 'chicken'),
    _InsightItem(
        en: 'Layer Chicken',
        bn: 'লেয়ার মুরগি',
        unit: 'kg',
        icon: Icons.pets,
        group: 'chicken'),
    _InsightItem(
        en: 'Deshi Chicken',
        bn: 'দেশি মুরগি',
        unit: 'kg',
        icon: Icons.pets,
        group: 'chicken'),
    _InsightItem(
        en: 'Duck',
        bn: 'হাঁস',
        unit: 'kg',
        icon: Icons.cruelty_free,
        group: 'chicken'),
    _InsightItem(
        en: 'Imported Onion',
        bn: 'আমদানি পেঁয়াজ',
        unit: 'kg',
        icon: Icons.circle,
        group: 'masala'),
    _InsightItem(
        en: 'Imported Garlic',
        bn: 'রসুন (আমদানি)',
        unit: 'kg',
        icon: Icons.eco,
        group: 'masala'),
    _InsightItem(
        en: 'Red Onion',
        bn: 'লাল পেঁয়াজ',
        unit: 'kg',
        icon: Icons.circle,
        group: 'masala'),
    _InsightItem(
        en: 'Palm Oil',
        bn: 'পাম ওয়েল',
        unit: 'litre',
        icon: Icons.opacity,
        group: 'mudi'),
    _InsightItem(
        en: 'Rice',
        bn: 'চাল',
        unit: 'kg',
        icon: Icons.rice_bowl,
        group: 'mudi'),
    _InsightItem(
        en: 'Fine Rice',
        bn: 'মোটা চাল',
        unit: 'kg',
        icon: Icons.rice_bowl,
        group: 'mudi'),
    _InsightItem(
        en: 'Medium Rice',
        bn: 'মাঝারি চাল',
        unit: 'kg',
        icon: Icons.rice_bowl,
        group: 'mudi'),
    _InsightItem(
        en: 'Lentil',
        bn: 'ডাল',
        unit: 'kg',
        icon: Icons.circle_outlined,
        group: 'mudi'),
    _InsightItem(
        en: 'Roasted Chola',
        bn: 'ভাজা ছোলা',
        unit: 'kg',
        icon: Icons.circle_outlined,
        group: 'mudi'),
    _InsightItem(
        en: 'Liquid Milk',
        bn: 'তরল দুধ',
        unit: 'litre',
        icon: Icons.local_drink,
        group: 'other'),
    _InsightItem(
        en: 'Pumpkin',
        bn: 'মিষ্টি কুমড়া',
        unit: 'kg',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Green Papaya',
        bn: 'কাঁচা পেঁপে',
        unit: 'kg',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Eggplant',
        bn: 'বেগুন',
        unit: 'kg',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Bottle Gourd',
        bn: 'লাউ',
        unit: 'kg',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Cucumber',
        bn: 'শসা',
        unit: 'kg',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Snake Gourd',
        bn: 'চিচিঙ্গা',
        unit: 'kg',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Bitter Gourd',
        bn: 'করলা',
        unit: 'kg',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Okra',
        bn: 'ঢেঁড়শ',
        unit: 'kg',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Green Banana',
        bn: 'কাঁচা কলা',
        unit: 'hali',
        icon: Icons.eco,
        group: 'fruits'),
    _InsightItem(
        en: 'Cabbage',
        bn: 'বাঁধাকপি',
        unit: 'piece',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Cauliflower',
        bn: 'ফুলকপি',
        unit: 'piece',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Tomato',
        bn: 'টমেটো',
        unit: 'kg',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Green Beans',
        bn: 'ফরাজি',
        unit: 'kg',
        icon: Icons.eco,
        group: 'vegetables'),
    _InsightItem(
        en: 'Rohu Fish',
        bn: 'রুই মাছ',
        unit: 'kg',
        icon: Icons.set_meal,
        group: 'fish'),
    _InsightItem(
        en: 'Catla Fish',
        bn: 'কাতলা মাছ',
        unit: 'kg',
        icon: Icons.set_meal,
        group: 'fish'),
    _InsightItem(
        en: 'Tilapia',
        bn: 'তেলাপিয়া মাছ',
        unit: 'kg',
        icon: Icons.set_meal,
        group: 'fish'),
    _InsightItem(
        en: 'Pangas',
        bn: 'পাঙ্গাস মাছ',
        unit: 'kg',
        icon: Icons.set_meal,
        group: 'fish'),
    _InsightItem(
        en: 'Hilsa Fish',
        bn: 'ইলিশ মাছ',
        unit: 'kg',
        icon: Icons.set_meal,
        group: 'fish'),
    _InsightItem(
        en: 'Prawn',
        bn: 'বড় চিংড়ি',
        unit: 'kg',
        icon: Icons.set_meal,
        group: 'fish'),
    _InsightItem(
        en: 'Shrimp',
        bn: 'ছোট চিংড়ি',
        unit: 'kg',
        icon: Icons.set_meal,
        group: 'fish'),
    _InsightItem(
        en: 'Lemon',
        bn: 'লেবু',
        unit: 'piece',
        icon: Icons.circle,
        group: 'fruits'),
    _InsightItem(
        en: 'Banana',
        bn: 'কলা',
        unit: 'hali',
        icon: Icons.circle,
        group: 'fruits'),
    _InsightItem(
        en: 'Green Coconut',
        bn: 'ডাব',
        unit: 'piece',
        icon: Icons.circle,
        group: 'fruits'),
    _InsightItem(
        en: 'Guava',
        bn: 'পেয়ারা',
        unit: 'kg',
        icon: Icons.circle,
        group: 'fruits'),
    _InsightItem(
        en: 'Apple',
        bn: 'আপেল',
        unit: 'kg',
        icon: Icons.circle,
        group: 'fruits'),
    _InsightItem(
        en: 'Mango', bn: 'আম', unit: 'kg', icon: Icons.circle, group: 'fruits'),
  ];

  @override
  void initState() {
    super.initState();
    _db.dataRevision.addListener(_handleChange);
    _notifications.init(context: context);
    _load();
    _dailyRefreshTimer = Timer.periodic(
      const Duration(hours: 1),
      (_) => _tryDailyRefresh(),
    );
    _tryDailyRefresh();
  }

  @override
  void dispose() {
    _dailyRefreshTimer?.cancel();
    _db.dataRevision.removeListener(_handleChange);
    super.dispose();
  }

  void _handleChange() {
    if (mounted) _load();
  }

  Future<void> _load() async {
    final language = await _db.getSetting('language');
    final watchJson = await _db.getSetting('insights_watchlist');
    final alertJson = await _db.getSetting('insights_alerts');
    final customJson = await _db.getSetting('insights_custom_items');
    final lastRefreshed =
        await _db.getSetting(TcbConfig.lastRefreshedSettingKey);
    final latestReportDate =
        await _db.getSetting(TcbConfig.latestReportSettingKey);
    final history = await _db.getPriceHistory('', limit: 10000);
    final market = await _db.getMarketPrices();

    Set<String> watchlist = {};
    Map<String, Map<String, dynamic>> alerts = {};
    List<_InsightItem> custom = [];
    try {
      if (watchJson.isNotEmpty) {
        watchlist = Set<String>.from(jsonDecode(watchJson) as List);
      }
    } catch (_) {}
    try {
      if (alertJson.isNotEmpty) {
        alerts = (jsonDecode(alertJson) as Map<String, dynamic>).map(
          (key, value) =>
              MapEntry(key, Map<String, dynamic>.from(value as Map)),
        );
      }
    } catch (_) {}
    try {
      if (customJson.isNotEmpty) {
        custom = (jsonDecode(customJson) as List).map((raw) {
          final value = Map<String, dynamic>.from(raw as Map);
          return _InsightItem(
            en: value['en'] as String,
            bn: (value['bn'] as String?)?.trim().isNotEmpty == true
                ? value['bn'] as String
                : value['en'] as String,
            unit: value['unit'] as String,
            icon: Icons.add_circle_outline,
            group: value['group'] as String,
          );
        }).toList();
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _language = language.isEmpty ? 'en' : language;
      _history = history;
      _market = market;
      _lastRefreshed = lastRefreshed;
      _latestReportDate = latestReportDate;
      _watchlist = watchlist;
      _alerts = alerts;
      _customItems = custom;
      _loading = false;
    });
  }

  Future<void> _tryDailyRefresh() async {
    final now = DateTime.now();
    if (now.hour < 13) return;
    final last = await _db.getSetting(TcbConfig.lastRefreshedSettingKey);
    final lastDate = _parseDate(last);
    if (lastDate.year > 2000 &&
        lastDate.year == now.year &&
        lastDate.month == now.month &&
        lastDate.day == now.day) {
      return;
    }
    await _refreshMarketPrices();
  }

  Future<void> _refreshMarketPrices() async {
    if (_refreshing) return;
    _errorDetail = null;
    setState(() {
      _refreshing = true;
      _error = null;
      _statusMessage = null;
    });

    // Step 1: Check internet connectivity
    try {
      final lookup = await InternetAddress.lookup('tcb.gov.bd')
          .timeout(const Duration(seconds: 10));
      if (lookup.isEmpty) throw const SocketException('No network route');
    } on SocketException catch (error) {
      debugPrint('TCB refresh offline: $error');
      _setErrorDetail(
        step: 1,
        stepLabelEn: 'Check internet connection',
        stepLabelBn: 'ইন্টারনেট সংযোগ পরীক্ষা',
        host: 'tcb.gov.bd',
        statusCode: null,
        exceptionType: 'SocketException',
        messageEn: 'No internet connection. Showing saved market prices.',
        messageBn: 'ইন্টারনেট সংযোগ নেই। সংরক্ষিত বাজারদর দেখানো হচ্ছে।',
      );
      return;
    } on TimeoutException catch (error) {
      debugPrint('TCB connectivity timeout: $error');
      _setErrorDetail(
        step: 1,
        stepLabelEn: 'Check internet connection',
        stepLabelBn: 'ইন্টারনেট সংযোগ পরীক্ষা',
        host: 'tcb.gov.bd',
        statusCode: null,
        exceptionType: 'TimeoutException',
        messageEn: 'The market server timed out. Showing saved data.',
        messageBn:
            'সার্ভারের উত্তর আসতে দেরি হয়েছে। সংরক্ষিত তথ্য দেখানো হচ্ছে।',
      );
      return;
    }

    Uri? feedUri;
    // Steps 2-7: Fetch the public report feed, validate its date, cache it, and save settings
    try {
      final feedSetting = await _db.getSetting(TcbConfig.feedSettingKey);
      final feedValue = feedSetting.trim().isEmpty
          ? TcbConfig.feedUrlFromBuild
          : feedSetting.trim();
      feedUri = feedValue.isEmpty ? null : Uri.tryParse(feedValue);
      if (feedUri == null || feedUri.scheme != 'https') {
        debugPrint(
            'TCB refresh: TCB_JSON_FEED_URL is not configured or is not HTTPS');
        throw TcbFeedNotConfiguredException();
      }
      List<MarketPriceModel> prices;
      try {
        prices = await _marketService.fetchTcbJsonFeed(feed: feedUri);
      } on HttpException catch (_) {
        if (await _refreshOfficialTcbPdf()) return;
        rethrow;
      } on FormatException catch (_) {
        if (await _refreshOfficialTcbPdf()) return;
        rethrow;
      }
      if (prices.isEmpty || prices.length < 10) {
        throw const FormatException('TCB report did not contain enough items.');
      }

      final feedReportDate = prices.first.reportDate;
      final savedLatest =
          await _db.getSetting(TcbConfig.latestReportSettingKey);
      if (savedLatest == feedReportDate) {
        await _db.setSetting(
          TcbConfig.lastRefreshedSettingKey,
          DateTime.now().toIso8601String(),
        );
        await _load();
        if (mounted) {
          setState(() {
            _statusMessage = _language == 'bn'
                ? 'সর্বশেষ রিপোর্ট পর্যন্ত আপডেট আছে: ${_formatReportDate(feedReportDate)}'
                : 'Already up to date, latest report: ${_formatReportDate(feedReportDate)}';
          });
        }
        return;
      }

      await _db.cacheTcbReport(prices);
      await _db.setSetting(TcbConfig.latestReportSettingKey, feedReportDate);
      await _db.setSetting(
        TcbConfig.lastRefreshedSettingKey,
        DateTime.now().toIso8601String(),
      );
      await _load();
      await _checkAlerts();
      if (mounted) {
        setState(() {
          _statusMessage = _language == 'bn'
              ? 'সর্বশেষ রিপোর্ট আপডেট হয়েছে: ${_formatReportDate(feedReportDate)}'
              : 'Market prices updated to the report of ${_formatReportDate(feedReportDate)}.';
        });
      }
    } on TimeoutException catch (error) {
      debugPrint('TCB refresh timeout: $error');
      _setErrorDetail(
        step: 2,
        stepLabelEn: 'Fetch TCB JSON feed',
        stepLabelBn: 'টিসিবি জেএসএন ফিড সংগ্রহ',
        host: feedUri?.host.isEmpty != false ? 'unknown' : feedUri!.host,
        statusCode: null,
        exceptionType: 'TimeoutException',
        messageEn: 'The market feed timed out. Showing saved data.',
        messageBn:
            'সার্ভারের উত্তর আসতে দেরি হয়েছে। সংরক্ষিত তথ্য দেখanao হচ্ছে।',
      );
    } on SocketException catch (error) {
      debugPrint('TCB refresh network error: $error');
      _setErrorDetail(
        step: 2,
        stepLabelEn: 'Fetch TCB JSON feed',
        stepLabelBn: 'টিসিবি জেএসএন ফিড সংগ্রহ',
        host: feedUri?.host.isEmpty != false ? 'unknown' : feedUri!.host,
        statusCode: null,
        exceptionType: 'SocketException',
        messageEn: 'No internet connection. Showing saved market prices.',
        messageBn: 'ইন্টারনেট সংযোগ নেই। সংরক্ষিত বাজারদর দেখanao হচ্ছে।',
      );
    } on TcbFeedNotConfiguredException {
      debugPrint(
          'TCB refresh: feed not configured; JSON feed or GitHub Pages URL required');
      _setErrorDetail(
        step: 4,
        stepLabelEn: 'Fetch TCB JSON feed',
        stepLabelBn: 'টিসিবি জেএসএন ফিড সংগ্রহ',
        host: 'GitHub Pages',
        statusCode: null,
        exceptionType: 'TcbFeedNotConfiguredException',
        messageEn: 'TCB JSON feed is not configured. Add it in Settings.',
        messageBn: 'টিসিবি জেএসএন ফিড কনফিগার করা নেই। সেটিংসে যোগ করুন।',
      );
    } on FormatException catch (error) {
      debugPrint('TCB refresh parse error: $error');
      _setErrorDetail(
        step: 3,
        stepLabelEn: 'Parse TCB report',
        stepLabelBn: 'টিসিবি রিপোর্ট পড়া',
        host: feedUri?.host.isEmpty != false ? 'unknown' : feedUri!.host,
        statusCode: null,
        exceptionType: 'FormatException',
        messageEn:
            'Could not read the latest TCB report. Your previous data is safe.',
        messageBn: 'নতুন টিসিবি প্রতিবেদন পড়া যায়নি। আগের তথ্য নিরাপদ আছে।',
      );
    } on HttpException catch (error) {
      debugPrint('TCB refresh HTTP error: $error');
      _setErrorDetail(
        step: 2,
        stepLabelEn: 'Fetch TCB JSON feed',
        stepLabelBn: 'টিসিবি জেএসএন ফিড সংগ্রহ',
        host: feedUri?.host.isEmpty != false ? 'unknown' : feedUri!.host,
        statusCode: _extractStatusCode(error.toString()),
        exceptionType: 'HttpException',
        messageEn: _extractStatusCode(error.toString()) == 404
            ? 'The published market feed does not exist yet (404). Add the Gemini API key and generate latest.json, or import the TCB PDF.'
            : 'Market feed server is temporarily unavailable. Showing saved data.',
        messageBn: _extractStatusCode(error.toString()) == 404
            ? 'প্রকাশিত বাজারদর ফিড এখনো তৈরি হয়নি (404)। Gemini API key যোগ করে latest.json তৈরি করুন অথবা টিসিবি পিডিএফ আমদানি করুন।'
            : 'বাজারদর ফিড সার্ভার সাময়িকভাবে কাজ করছে না। সংরক্ষিত তথ্য দেখানো হচ্ছে।',
      );
    } catch (error, stackTrace) {
      debugPrint('TCB refresh unexpected error: $error');
      debugPrint('$stackTrace');
      _setErrorDetail(
        step: 0,
        stepLabelEn: 'Unexpected error',
        stepLabelBn: 'অপ্রত্যাশিত ত্রুটি',
        host: 'unknown',
        statusCode: null,
        exceptionType: error.runtimeType.toString(),
        messageEn: 'An unexpected error occurred. Showing saved data.',
        messageBn:
            'একটি অপ্রত্যাশিত ত্রুটি হয়েছে। সংরক্ষিত তথ্য দেখanao হচ্ছে।',
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<bool> _refreshOfficialTcbPdf() async {
    final apiKey =
        (await _secureStorage.read(key: 'gemini_api_key'))?.trim() ?? '';
    if (apiKey.isEmpty) return false;

    try {
      final reports = await _marketService.fetchListing(pages: 1);
      if (reports.isEmpty) return false;
      final report = reports.first;
      final pdfResponse =
          await http.get(Uri.parse(report.pdfLink), headers: const {
        'User-Agent': 'BazarHisab/1.0',
      }).timeout(const Duration(seconds: 60));
      final pdfBytes = pdfResponse.bodyBytes;
      if (pdfResponse.statusCode != 200 ||
          pdfBytes.length < 5 ||
          pdfBytes[0] != 0x25 ||
          pdfBytes[1] != 0x50 ||
          pdfBytes[2] != 0x44 ||
          pdfBytes[3] != 0x46 ||
          pdfBytes[4] != 0x2D) {
        return false;
      }

      const prompt =
          'Extract every row from this official TCB Dhaka daily retail price PDF. '
          'Return a JSON object with report_date and items. '
          'Each item must contain name_bn, name_en, group, unit, price_low, '
          'price_high, price_avg, prev_week, prev_month, prev_year, and verified. '
          'Use null for missing values.';
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent',
      );
      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey,
            },
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': prompt},
                    {
                      'inlineData': {
                        'mimeType': 'application/pdf',
                        'data': base64Encode(pdfBytes),
                      },
                    },
                  ],
                },
              ],
              'generationConfig': {
                'temperature': 0,
                'maxOutputTokens': 131072,
                'responseMimeType': 'application/json',
              },
            }),
          )
          .timeout(const Duration(seconds: 120));
      if (response.statusCode != 200) return false;

      final payload = jsonDecode(response.body);
      if (payload is! Map ||
          payload['candidates'] is! List ||
          (payload['candidates'] as List).isEmpty) {
        return false;
      }
      final candidate = (payload['candidates'] as List).first;
      if (candidate is! Map ||
          candidate['content'] is! Map ||
          (candidate['content'] as Map)['parts'] is! List) {
        return false;
      }
      final parts = (candidate['content'] as Map)['parts'] as List;
      final textPart =
          parts.whereType<Map>().map((part) => part['text']).firstWhere(
                (text) => text is String && text.toString().trim().isNotEmpty,
                orElse: () => null,
              );
      if (textPart is! String) return false;

      final reportJson = jsonDecode(textPart);
      final prices = MarketPriceService.parseTcbJson(jsonEncode(reportJson));
      if (prices.isEmpty || prices.first.reportDate != report.reportDate) {
        return false;
      }

      await _db.cacheTcbReport(prices);
      await _db.setSetting(
        TcbConfig.latestReportSettingKey,
        report.reportDate,
      );
      await _db.setSetting(
        TcbConfig.lastRefreshedSettingKey,
        DateTime.now().toIso8601String(),
      );
      await _load();
      await _checkAlerts();
      if (mounted) {
        setState(() {
          _statusMessage = _language == 'bn'
              ? 'Official TCB report updated: ${_formatReportDate(report.reportDate)}'
              : 'Official TCB report updated: ${_formatReportDate(report.reportDate)}';
        });
      }
      return true;
    } catch (error, stackTrace) {
      debugPrint('Official TCB PDF fallback failed: $error');
      debugPrint('$stackTrace');
      return false;
    }
  }

  int? _extractStatusCode(String errorText) {
    final match = RegExp(r'returned (\d+)').firstMatch(errorText);
    if (match != null) return int.tryParse(match.group(1)!);
    return null;
  }

  void _setErrorDetail({
    required int step,
    required String stepLabelEn,
    required String stepLabelBn,
    required String host,
    int? statusCode,
    required String exceptionType,
    required String messageEn,
    required String messageBn,
  }) {
    if (!mounted) return;
    _errorDetail = _RefreshError(
      step: step,
      stepLabelEn: stepLabelEn,
      stepLabelBn: stepLabelBn,
      host: host,
      statusCode: statusCode,
      exceptionType: exceptionType,
      messageEn: messageEn,
      messageBn: messageBn,
      time: DateTime.now(),
      buildType: _buildType,
    );
    _setError(messageEn);
  }

  void _showErrorDetailsDialog() {
    if (_errorDetail == null) return;
    final detail = _errorDetail!;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _language == 'bn' ? 'ত্রুটির বিবরণ' : 'Error Details',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${detail.stepLabelEn} (${detail.stepLabelBn})',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text('Step: ${detail.step}'),
              Text('Host: ${detail.host}'),
              if (detail.statusCode != null)
                Text('HTTP status: ${detail.statusCode}'),
              Text('Exception: ${detail.exceptionType}'),
              Text(
                  'Time: ${DateFormat('y-MM-dd – kk:mm').format(detail.time)}'),
              Text('Build: ${detail.buildType}'),
              const SizedBox(height: 8),
              Text(
                _language == 'bn' ? detail.messageBn : detail.messageEn,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(_language == 'bn' ? 'বন্ধ' : 'Close'),
          ),
        ],
      ),
    );
  }

  void _setError([String? message]) {
    if (!mounted) return;
    setState(() {
      if (message != null) {
        _error = message;
      } else if (_language == 'bn') {
        _error =
            'বাজারদরের সার্ভার সাময়িকভাবে কাজ করছে না। সংরক্ষিত তথ্য দেখanao হচ্ছে।';
      } else {
        _error =
            'Market data server is temporarily unavailable. Showing saved data.';
      }
    });
  }

  String _amount(double value) =>
      AppTranslations.localizeDigits(value.toStringAsFixed(2), _language);

  String _formatReportDate(String value) {
    final date = _parseDate(value);
    if (date.year <= 2000) return value;
    return DateFormat('d MMM y').format(date);
  }

  String _key(String en, String bn) =>
      '${en.trim().toLowerCase()}|${bn.trim().toLowerCase()}';

  String _normalize(String value) {
    final lower = value.toLowerCase();
    return lower
        .replaceAll('local ', '')
        .replaceAll('deshi', 'desi')
        .replaceAll('deshi ', '')
        .replaceAll('লক্যাল ', '')
        .trim();
  }

  List<PriceHistoryModel> _purchaseHistory(_InsightItem item) {
    return _history
        .where((entry) {
          if (entry.source != 'user') return false;
          final en = _normalize(entry.itemNameEn);
          final bn = entry.itemNameBn;
          final itemEn = _normalize(item.en);
          return en.contains(itemEn) ||
              itemEn.contains(en) ||
              bn.contains(item.bn) ||
              item.bn.contains(bn);
        })
        .where((entry) =>
            entry.pricePerBaseUnit.isFinite && entry.pricePerBaseUnit > 0)
        .toList()
      ..sort((a, b) =>
          _parseDate(a.purchaseDate).compareTo(_parseDate(b.purchaseDate)));
  }

  MarketPriceModel? _marketPrice(_InsightItem item) {
    for (final price in _market) {
      final en = _normalize(price.itemNameEn);
      final itemEn = _normalize(item.en);
      final bn = price.itemNameBn;
      if (en.contains(itemEn) ||
          itemEn.contains(en) ||
          bn.contains(item.bn) ||
          item.bn.contains(bn)) {
        return price;
      }
    }
    return null;
  }

  List<PriceHistoryModel> _marketHistory(_InsightItem item) {
    return _history
        .where((entry) {
          if (entry.source != 'market') return false;
          final en = _normalize(entry.itemNameEn);
          final bn = entry.itemNameBn;
          final itemEn = _normalize(item.en);
          return en.contains(itemEn) ||
              itemEn.contains(en) ||
              bn.contains(item.bn) ||
              item.bn.contains(bn);
        })
        .where((entry) =>
            entry.pricePerBaseUnit.isFinite && entry.pricePerBaseUnit > 0)
        .toList()
      ..sort((a, b) =>
          _parseDate(a.purchaseDate).compareTo(_parseDate(b.purchaseDate)));
  }

  DateTime _parseDate(String value) =>
      DateTime.tryParse(value) ?? DateTime.fromMillisecondsSinceEpoch(0);

  ({
    double current,
    double previous,
    double change,
    double percent,
    String source,
    DateTime date
  }) _prices(_InsightItem item) {
    final purchases = _purchaseHistory(item);
    if (purchases.isNotEmpty) {
      final current = purchases.last;
      final previous =
          purchases.length >= 2 ? purchases[purchases.length - 2] : null;
      final currentBase = current.pricePerBaseUnit;
      final previousBase = previous?.pricePerBaseUnit ?? 0;
      final currentPrice = item.group == 'egg'
          ? currentBase *
              (item.unit == 'dozen'
                  ? 12
                  : item.unit == 'hali'
                      ? 4
                      : 1)
          : currentBase;
      final previousPrice = item.group == 'egg'
          ? previousBase *
              (item.unit == 'dozen'
                  ? 12
                  : item.unit == 'hali'
                      ? 4
                      : 1)
          : previousBase;
      final change =
          previous == null ? 0.0 : (currentPrice - previousPrice).toDouble();
      final percent = previous == null || previousPrice <= 0
          ? 0.0
          : (change / previousPrice * 100).toDouble();
      return (
        current: currentPrice,
        previous: previousPrice,
        change: change,
        percent: percent,
        source: 'My purchase',
        date: _parseDate(current.purchaseDate),
      );
    }
    final market = _marketPrice(item);
    if (market != null) {
      final currentPrice = market.marketPrice;
      final previousPrice = market.previousPrice;
      final change = (currentPrice - previousPrice).toDouble();
      final percent = previousPrice > 0 ? change / previousPrice * 100 : 0.0;
      return (
        current: currentPrice,
        previous: previousPrice,
        change: change,
        percent: percent,
        source: 'Market data',
        date: _parseDate(market.updatedAt),
      );
    }
    return (
      current: 0,
      previous: 0,
      change: 0,
      percent: 0,
      source: '',
      date: DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  ({
    String direction,
    String label,
    double low,
    double high,
    String reason,
    String confidence
  }) _forecast(_InsightItem item) {
    final points = _purchaseHistory(item);
    final market = _marketPrice(item);
    if (market != null) {
      points.add(PriceHistoryModel(
        itemNameEn: item.en,
        itemNameBn: item.bn,
        unit: item.unit,
        pricePerUnit: market.marketPrice,
        pricePerBaseUnit: market.marketPrice,
        purchaseDate: market.updatedAt,
        source: 'market',
      ));
    }
    points.sort((a, b) =>
        _parseDate(a.purchaseDate).compareTo(_parseDate(b.purchaseDate)));
    final unique = <String, PriceHistoryModel>{};
    for (final point in points) {
      unique[_parseDate(point.purchaseDate).toIso8601String()] = point;
    }
    final values =
        unique.values.map((entry) => entry.pricePerBaseUnit).toList();
    if (values.length < 2) {
      return (
        direction: 'none',
        label: 'Normal',
        low: 0.0,
        high: 0.0,
        reason: _language == 'bn'
            ? 'কমপক্ষে ১ বার কিনলে ট্রেন্ড দেখা যাবে'
            : 'Buy at least 2 times to see a trend',
        confidence: 'low',
      );
    }
    final last = values.takeLast(math.min(5, values.length)).toList();
    final average =
        last.fold<double>(0, (sum, value) => sum + value) / last.length;
    final slope =
        last.length >= 2 ? (last.last - last.first) / (last.length - 1) : 0.0;
    final direction = slope > average * 0.01
        ? 'up'
        : slope < -average * 0.01
            ? 'down'
            : 'normal';
    final low = math.max(0.0, average + slope * 7 - average * 0.08);
    final high = (average + slope * 7 + average * 0.08).toDouble();
    return (
      direction: direction,
      label: direction == 'up'
          ? 'Buy now'
          : direction == 'down'
              ? 'Wait'
              : 'Normal',
      low: low,
      high: high,
      reason: direction == 'up'
          ? (_language == 'bn'
              ? 'সাম্প্রতিক দাম ঊর্ধ্বমুখী'
              : 'Recent prices are rising')
          : direction == 'down'
              ? (_language == 'bn'
                  ? 'সাম্প্রতিক দাম নিম্নমুখী'
                  : 'Recent prices are falling')
              : (_language == 'bn'
                  ? 'দাম প্রায় স্থিতিশীল'
                  : 'Price is relatively stable'),
      confidence: values.length >= 5 ? 'high' : 'medium',
    );
  }

  Future<void> _saveWatchlist(_InsightItem item) async {
    final key = _key(item.en, item.bn);
    setState(() {
      if (_watchlist.contains(key)) {
        _watchlist.remove(key);
      } else {
        _watchlist.add(key);
      }
    });
    await _db.setSetting('insights_watchlist', jsonEncode(_watchlist.toList()));
  }

  Future<void> _saveAlert(_InsightItem item) async {
    final key = _key(item.en, item.bn);
    final existing = _alerts[key];
    final amountController =
        TextEditingController(text: existing?['amount']?.toString() ?? '');
    String direction = existing?['direction'] as String? ?? 'above';
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: Text(_language == 'bn' ? 'দামের সতর্কতা' : 'Price alert'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: _language == 'bn' ? 'মূল্য (৳)' : 'Amount (৳)',
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                      value: 'above',
                      label:
                          Text(_language == 'bn' ? 'উপরে গেলে' : 'When above')),
                  ButtonSegment(
                      value: 'below',
                      label:
                          Text(_language == 'bn' ? 'নিচে গেলে' : 'When below')),
                ],
                selected: {direction},
                onSelectionChanged: (values) =>
                    setDialogState(() => direction = values.first),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_language == 'bn' ? 'বাতিল' : 'Cancel'),
            ),
            if (existing != null)
              TextButton(
                onPressed: () async {
                  _alerts.remove(key);
                  await _db.setSetting('insights_alerts', jsonEncode(_alerts));
                  if (dialogContext.mounted)
                    Navigator.pop(dialogContext, false);
                },
                child: Text(_language == 'bn' ? 'মুছুন' : 'Delete'),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_language == 'bn' ? 'সংরক্ষণ' : 'Save'),
            ),
          ],
        ),
      ),
    );
    if (result != true) return;
    final amount = double.tryParse(amountController.text.trim()) ?? 0;
    amountController.dispose();
    if (amount <= 0) return;
    setState(() {
      _alerts[key] = {'amount': amount, 'direction': direction};
    });
    await _db.setSetting('insights_alerts', jsonEncode(_alerts));
  }

  Future<void> _checkAlerts() async {
    for (final item in [..._baseItems, ..._customItems]) {
      final key = _key(item.en, item.bn);
      final alert = _alerts[key];
      if (alert == null) continue;
      final price = _prices(item).current;
      final amount = (alert['amount'] as num?)?.toDouble() ?? 0;
      if (price <= 0 || amount <= 0) continue;
      if (alert['direction'] == 'above' && price > amount) {
        await _notifications.showPriceRiseAlert(
          context: context,
          itemName: item.getName(_language),
          currentPrice: price,
          previousPrice: amount,
        );
      } else if (alert['direction'] == 'below' && price < amount) {
        await _notifications.showPriceDropAlert(
          context: context,
          itemName: item.getName(_language),
          currentPrice: price,
          marketPrice: amount,
        );
      }
    }
  }

  Future<void> _addToToday(_InsightItem item) async {
    final record = await _db.ensureDailyRecord();
    final newItem = ListItemModel(
      itemNameEn: item.en,
      itemNameBn: item.bn,
      category: _groupLabel(item.group),
      iconName: 'shopping_bag',
      unit: item.unit,
      plannedQty: item.unit == 'dozen' ? 1 : 1,
      estimatedPrice: _prices(item).current,
    );
    await _db.insertListItem(newItem, record.id!);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content:
              Text('${item.getName(_language)} added to today\'s Bazar List')),
    );
  }

  String _groupLabel(String group) => switch (group) {
        'masala' => 'Masala',
        'mudi' => 'Mudi',
        'egg' => 'Egg',
        'meat' => 'Meat',
        'chicken' => 'Chicken',
        _ => 'Grocery',
      };

  Future<void> _addCustomItem() async {
    final enController = TextEditingController();
    final bnController = TextEditingController();
    String unit = 'kg';
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: Text(_language == 'bn' ? 'কাস্টম আইটেম' : 'Custom item'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: enController,
                  decoration: const InputDecoration(labelText: 'English name'),
                ),
                TextField(
                  controller: bnController,
                  decoration: const InputDecoration(labelText: 'বাংলা নাম'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: unit,
                  items: const [
                    'kg',
                    'gm',
                    'pao',
                    'litre',
                    'dozen',
                    'hali',
                    'piece'
                  ]
                      .map((value) =>
                          DropdownMenuItem(value: value, child: Text(value)))
                      .toList(),
                  onChanged: (value) =>
                      setDialogState(() => unit = value ?? 'kg'),
                  decoration: InputDecoration(
                    labelText: _language == 'bn' ? 'একক' : 'Unit',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_language == 'bn' ? 'বাতিল' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_language == 'bn' ? 'যুক্ত করুন' : 'Add'),
            ),
          ],
        ),
      ),
    );
    if (result != true) return;
    final en = enController.text.trim();
    final bn = bnController.text.trim();
    enController.dispose();
    bnController.dispose();
    if (en.isEmpty) return;

    final custom = [..._customItems];
    custom.add(_InsightItem(
      en: en,
      bn: bn.isEmpty ? en : bn,
      unit: unit,
      icon: Icons.add_circle_outline,
      group: _group,
    ));
    await _db.setSetting(
      'insights_custom_items',
      jsonEncode(custom
          .map((item) => {
                'en': item.en,
                'bn': item.bn,
                'unit': item.unit,
                'group': item.group,
              })
          .toList()),
    );
    if (!mounted) return;
    await _load();
  }

  Future<void> _importPdf() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (files.isEmpty) return;
    final path = files.single.path;
    if (path == null || path.isEmpty) {
      _setErrorDetail(
        step: 1,
        stepLabelEn: 'Read imported PDF',
        stepLabelBn: 'আমদানি করা পিডিএফ পড়া',
        host: 'device',
        statusCode: null,
        exceptionType: 'FileException',
        messageEn: 'Could not read the selected PDF. Showing saved prices.',
        messageBn: 'নির্বাচিত পিডিএফ পড়া যায়নি। সংরক্ষিত দাম দেখানো হচ্ছে।',
      );
      return;
    }
    final bytes = await File(path).readAsBytes();
    if (bytes.isEmpty) {
      _setErrorDetail(
        step: 1,
        stepLabelEn: 'Read imported PDF',
        stepLabelBn: 'আমদানি করা পিডিএফ পড়া',
        host: 'device',
        statusCode: null,
        exceptionType: 'FileException',
        messageEn: 'Could not read the selected PDF. Showing saved prices.',
        messageBn: 'নির্বাচিত পিডিএফ পড়া যায়নি। সংরক্ষিত দাম দেখানো হচ্ছে।',
      );
      return;
    }
    final apiKey = await _secureStorage.read(key: 'gemini_api_key');
    if (apiKey == null || apiKey.trim().isEmpty) {
      _setErrorDetail(
        step: 1,
        stepLabelEn: 'Check Gemini API key',
        stepLabelBn: 'Gemini API key পরীক্ষা',
        host: 'Google AI Studio',
        statusCode: null,
        exceptionType: 'MissingApiKey',
        messageEn: 'Gemini API key is missing. Add it in Settings.',
        messageBn: 'Gemini API key নেই। সেটিংসে যোগ করুন।',
      );
      return;
    }
    setState(() => _refreshing = true);
    try {
      if (bytes.length > 20 * 1024 * 1024) {
        throw const FormatException(
            'The PDF is larger than the 20 MB inline limit.');
      }
      const prompt =
          'Extract every row from this official TCB Dhaka daily retail price PDF. '
          'Do not guess or calculate. Return a JSON object with report_date and items. '
          'Each item must contain name_bn, name_en, group, unit, price_low, price_high, '
          'price_avg, prev_week, prev_month, prev_year, and verified. '
          'Use null for missing values and only set verified true when the value appears in the PDF.';
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent',
      );
      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey,
            },
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': prompt},
                    {
                      'inlineData': {
                        'mimeType': 'application/pdf',
                        'data': base64Encode(bytes),
                      },
                    },
                  ],
                },
              ],
              'generationConfig': {
                'temperature': 0,
                'maxOutputTokens': 131072,
                'responseMimeType': 'application/json',
              },
            }),
          )
          .timeout(const Duration(seconds: 120));
      if (response.statusCode != 200) {
        throw HttpException(
          'Gemini returned ${response.statusCode}: ${response.body}',
        );
      }
      final payload = jsonDecode(response.body);
      if (payload is! Map ||
          payload['candidates'] is! List ||
          (payload['candidates'] as List).isEmpty) {
        throw const FormatException('Gemini returned no usable response.');
      }
      final candidate = (payload['candidates'] as List).first;
      if (candidate is! Map ||
          candidate['content'] is! Map ||
          (candidate['content'] as Map)['parts'] is! List) {
        throw const FormatException('Gemini returned an invalid response.');
      }
      final parts = (candidate['content'] as Map)['parts'] as List;
      if (parts.isEmpty) {
        throw const FormatException('Gemini returned an empty response.');
      }
      final textPart =
          parts.whereType<Map>().map((part) => part['text']).firstWhere(
                (text) => text is String && text.toString().trim().isNotEmpty,
                orElse: () => null,
              );
      if (textPart is! String) {
        throw const FormatException('Gemini returned no JSON text.');
      }
      final report = jsonDecode(textPart);
      final prices = MarketPriceService.parseTcbJson(jsonEncode(report));
      if (prices.isEmpty) {
        throw const FormatException(
            'The PDF did not contain enough valid prices.');
      }
      await _db.cacheTcbReport(prices);
      await _db.setSetting(
        TcbConfig.latestReportSettingKey,
        prices.first.reportDate,
      );
      await _load();
      if (!mounted) return;
      setState(() {
        _statusMessage = _language == 'bn'
            ? 'পিডিএফ রিপোর্ট আমদানি হয়েছে: ${_formatReportDate(prices.first.reportDate)}'
            : 'Imported PDF report: ${_formatReportDate(prices.first.reportDate)}';
      });
    } on HttpException catch (error) {
      _setErrorDetail(
        step: 3,
        stepLabelEn: 'Send PDF to Gemini',
        stepLabelBn: 'Gemini-তে পিডিএফ পাঠান',
        host: 'generativelanguage.googleapis.com',
        statusCode: _extractStatusCode(error.toString()),
        exceptionType: 'HttpException',
        messageEn: 'Gemini PDF import failed. Showing saved prices.',
        messageBn:
            'Gemini পিডিএফ আমদানি ব্যর্থ হয়েছে। সংরক্ষিত দাম দেখানো হচ্ছে।',
      );
    } on TimeoutException {
      _setErrorDetail(
        step: 3,
        stepLabelEn: 'Send PDF to Gemini',
        stepLabelBn: 'Gemini-তে পিডিএফ পাঠান',
        host: 'generativelanguage.googleapis.com',
        statusCode: null,
        exceptionType: 'TimeoutException',
        messageEn: 'Gemini timed out. Showing saved prices.',
        messageBn: 'Gemini-এর সময় শেষ হয়েছে। সংরক্ষিত দাম দেখানো হচ্ছে।',
      );
    } on FormatException catch (error) {
      _setErrorDetail(
        step: 4,
        stepLabelEn: 'Validate imported PDF',
        stepLabelBn: 'আমদানিকৃত পিডিএফ যাচাই',
        host: 'device',
        statusCode: null,
        exceptionType: 'FormatException',
        messageEn: '${error.message} Showing saved prices.',
        messageBn: 'পিডিএফ যাচাই ব্যর্থ হয়েছে। সংরক্ষিত দাম দেখানো হচ্ছে।',
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _configureSource() async {
    final feedSaved = await _db.getSetting(TcbConfig.feedSettingKey);
    final apiKey = await _secureStorage.read(key: 'gemini_api_key') ?? '';
    if (!mounted) return;
    final feedController = TextEditingController(
      text: feedSaved.isEmpty ? TcbConfig.feedUrlFromBuild : feedSaved,
    );
    final keyController = TextEditingController(text: apiKey);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_language == 'bn' ? 'মার্কেট ডাটা সোর্স' : 'Market source'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: feedController,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: _language == 'bn'
                    ? 'Market data address'
                    : 'Market data address',
                hintText: 'https://example.github.io/bazar-hisab/latest.json',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: keyController,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Gemini API key (phone fallback only)',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'The key stays on this phone. Import PDF sends only the public price PDF, never personal shopping data.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_language == 'bn' ? 'বাতিল' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_language == 'bn' ? 'সংরক্ষণ' : 'Save'),
          ),
        ],
      ),
    );
    if (result != true) return;
    final feedText = feedController.text;
    final keyText = keyController.text.trim();
    feedController.dispose();
    keyController.dispose();
    final uri = Uri.tryParse(feedText.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      _setError();
      return;
    }
    await _db.setSetting(TcbConfig.feedSettingKey, uri.toString());
    await _secureStorage.write(key: 'gemini_api_key', value: keyText);
    await _refreshMarketPrices();
  }

  List<_InsightItem> get _visibleItems {
    var items = [
      ..._baseItems.where((item) => item.group == _group),
      ..._customItems.where((item) => item.group == _group),
    ];
    final search = _search.trim().toLowerCase();
    if (search.isNotEmpty) {
      items = items
          .where((item) =>
              item.en.toLowerCase().contains(search) ||
              item.bn.toLowerCase().contains(search))
          .toList();
    }
    if (_filter == 'up') {
      items = items.where((item) => _prices(item).change > 0).toList();
    } else if (_filter == 'down') {
      items = items.where((item) => _prices(item).change < 0).toList();
    } else if (_filter == 'watch') {
      items = items
          .where((item) => _watchlist.contains(_key(item.en, item.bn)))
          .toList();
    } else if (_filter == 'buy') {
      items =
          items.where((item) => _forecast(item).label == 'Buy now').toList();
    }
    if (_sort == 'rise') {
      items.sort((a, b) => _prices(b).percent.compareTo(_prices(a).percent));
    } else if (_sort == 'fall') {
      items.sort((a, b) => _prices(a).percent.compareTo(_prices(b).percent));
    } else if (_sort == 'bought') {
      items.sort((a, b) =>
          _purchaseHistory(b).length.compareTo(_purchaseHistory(a).length));
    } else {
      items.sort((a, b) => itemName(a).compareTo(itemName(b)));
    }
    return items;
  }

  String itemName(_InsightItem item) => _language == 'bn' ? item.bn : item.en;

  @override
  Widget build(BuildContext context) {
    _language = context.watch<ThemeProvider>().language;
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_language == 'bn' ? 'বাজার অন্তর্দৃষ্টি' : 'Insights'),
        actions: [
          IconButton(
            tooltip: _language == 'bn' ? 'পিডিএফ আমদানি' : 'Import PDF',
            onPressed: _importPdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
          IconButton(
            tooltip: _language == 'bn' ? 'সোর্স' : 'Source',
            onPressed: _configureSource,
            icon: const Icon(Icons.settings_outlined),
          ),
          IconButton(
            tooltip: _language == 'bn' ? 'রিফ্রেশ' : 'Refresh',
            onPressed: _refreshing ? null : _refreshMarketPrices,
            icon: _refreshing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshMarketPrices,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _summaryStrip(),
            const SizedBox(height: 10),
            _buildSourceNote(),
            const SizedBox(height: 10),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: _groups.entries.map((entry) {
                  final selected = _group == entry.key;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      selected: selected,
                      label: Text(entry.value),
                      onSelected: (_) => setState(() => _group = entry.key),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              decoration: InputDecoration(
                hintText: _language == 'bn' ? 'আইটেম খুঁজুন' : 'Search items',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _search = value),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                DropdownButton<String>(
                  value: _filter,
                  items: [
                    DropdownMenuItem(
                        value: 'all',
                        child: Text(_language == 'bn' ? 'সব' : 'All')),
                    DropdownMenuItem(
                        value: 'up',
                        child: Text(_language == 'bn' ? 'উর্ধ্বমুখী' : 'Up')),
                    DropdownMenuItem(
                        value: 'down',
                        child: Text(_language == 'bn' ? 'নিম্নমুখী' : 'Down')),
                    DropdownMenuItem(
                        value: 'watch',
                        child: Text(
                            _language == 'bn' ? 'Watchlist' : 'Watchlist')),
                    DropdownMenuItem(value: 'buy', child: Text('Buy now')),
                  ],
                  onChanged: (value) =>
                      setState(() => _filter = value ?? 'all'),
                ),
                DropdownButton<String>(
                  value: _sort,
                  items: [
                    DropdownMenuItem(
                        value: 'name',
                        child: Text(_language == 'bn' ? 'নাম' : 'Name')),
                    DropdownMenuItem(
                        value: 'rise',
                        child: Text(_language == 'bn'
                            ? 'সবচেয়ে বেড়েছে'
                            : 'Biggest rise')),
                    DropdownMenuItem(
                        value: 'fall',
                        child: Text(_language == 'bn'
                            ? 'সবচেয়ে কমেছে'
                            : 'Biggest fall')),
                    DropdownMenuItem(
                        value: 'bought',
                        child: Text(_language == 'bn'
                            ? 'সর্বাধিক কেনা'
                            : 'Most bought')),
                  ],
                  onChanged: (value) => setState(() => _sort = value ?? 'name'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_refreshing)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: LinearProgressIndicator(),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(_error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ),
                    if (_errorDetail != null)
                      IconButton(
                        icon: const Icon(Icons.info_outline),
                        tooltip: _language == 'bn' ? 'বিস্তারিত' : 'Details',
                        onPressed: _showErrorDetailsDialog,
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                  ],
                ),
              ),
            if (_statusMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            if (_refreshing)
              ...List.generate(3, (_) => const _InsightSkeletonCard())
            else if (_visibleItems.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(_language == 'bn'
                        ? 'কোনো আইটেম পাওয়া যায়নি'
                        : 'No items found'),
                  ),
                ),
              )
            else
              ..._visibleItems.map(_buildItemCard),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addCustomItem,
        tooltip: _language == 'bn' ? 'কাস্টম আইটেম' : 'Custom item',
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildSourceNote() {
    final label = _language == 'bn'
        ? 'সূত্র: Trading Corporation of Bangladesh'
        : 'Source: Trading Corporation of Bangladesh';
    final refreshed = _lastRefreshed.isEmpty
        ? (_language == 'bn' ? 'সংরক্ষিত ডাটা নেই' : 'No saved copy')
        : '${_language == 'bn' ? 'শেষ আপডেট' : 'Last updated'}: '
            '${DateFormat('d MMM y, h:mm a').format(_parseDate(_lastRefreshed))}';
    final report = _latestReportDate.isEmpty
        ? ''
        : '\n${_language == 'bn' ? 'টিসিবি মূল্য' : 'TCB price'}: '
            '${_formatReportDate(_latestReportDate)}, Dhaka retail';
    final staleDate = _parseDate(_latestReportDate);
    final stale = staleDate.year > 2000 &&
        DateTime.now().difference(staleDate).inHours > 48;
    final staleWarning = stale
        ? '\n${_language == 'bn' ? 'সতর্কতা: সেভ করা রিপোর্ট পুরোনো' : 'Warning: saved TCB report is stale'}'
        : '';
    return Card(
      child: ListTile(
        dense: true,
        leading: const Icon(Icons.public),
        title: Text(label),
        subtitle: Text('$refreshed$report$staleWarning'),
      ),
    );
  }

  Widget _summaryStrip() {
    final all = [
      ..._baseItems,
      ..._customItems,
    ];
    var up = 0;
    var down = 0;
    _InsightItem? biggestRise;
    _InsightItem? biggestFall;
    double riseValue = 0;
    double fallValue = 0;
    for (final item in all) {
      final price = _prices(item);
      if (price.change > 0) up++;
      if (price.change < 0) down++;
      if (price.percent > riseValue) {
        riseValue = price.percent;
        biggestRise = item;
      }
      if (price.percent < fallValue) {
        fallValue = price.percent;
        biggestFall = item;
      }
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_language == 'bn' ? 'উর্ধ্বমুখী' : 'Went up'}: $up'
              '  •  ${_language == 'bn' ? 'নিম্নমুখী' : 'Went down'}: $down',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (biggestRise != null)
              Text(
                  '${_language == 'bn' ? 'সবচেয়ে বেড়েছে' : 'Biggest rise'}: ${itemName(biggestRise)}'),
            if (biggestFall != null)
              Text(
                  '${_language == 'bn' ? 'সবচেয়ে কমেছে' : 'Biggest fall'}: ${itemName(biggestFall)}'),
          ],
        ),
      ),
    );
  }

  Widget _buildItemCard(_InsightItem item) {
    final price = _prices(item);
    final forecast = _forecast(item);
    final purchases = _purchaseHistory(item);
    final changeColor = price.change > 0
        ? Colors.red
        : price.change < 0
            ? Colors.green
            : Theme.of(context).colorScheme.onSurfaceVariant;
    final trend = price.change > 0
        ? '▲'
        : price.change < 0
            ? '▼'
            : '●';
    final key = _key(item.en, item.bn);
    final unitLabel = item.en.toLowerCase().contains('egg')
        ? (item.unit == 'hali' ? 'hali' : 'dozen')
        : item.unit;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => _InsightDetailScreen(
              item: item,
              db: _db,
              history: [...purchases, ..._marketHistory(item)],
              market: _marketPrice(item),
              language: _language,
              watchlist: _watchlist.contains(key),
              alert: _alerts[key],
              onWatchlist: () => _saveWatchlist(item),
              onAlert: () => _saveAlert(item),
              onAddToBazar: () => _addToToday(item),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(child: Icon(item.icon, size: 20)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                itemName(item),
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                            if (_marketPrice(item) != null) ...[
                              const SizedBox(width: 6),
                              Chip(
                                label: const Text('from TCB'),
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                              ),
                            ],
                          ],
                        ),
                        Text('${item.en} • $unitLabel',
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (_watchlist.contains(key))
                    const Icon(Icons.star, color: Colors.amber),
                ],
              ),
              const SizedBox(height: 8),
              if (price.current <= 0)
                Text(_language == 'bn'
                    ? 'কোনো মূল্য ডাটা নেই'
                    : 'No price data available')
              else ...[
                Text(
                  '${_language == 'bn' ? 'আগের' : 'Before'}: '
                  '৳${_amount(price.previous)}'
                  '${price.date.year > 2000 ? ' • ${DateFormat('d MMM').format(price.date)}' : ''}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  '${_language == 'bn' ? 'বর্তমান' : 'Current'}: ৳${_amount(price.current)} '
                  '• ${price.source}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                if (purchases.isNotEmpty && _marketPrice(item) != null)
                  Text(
                    '${_language == 'bn' ? 'টিসিবি বাজারদর' : 'TCB market price'}: '
                    '৳${_amount(_marketPrice(item)!.marketPrice)}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                if (_marketPrice(item) != null &&
                    (_marketPrice(item)!.lowPrice > 0 ||
                        _marketPrice(item)!.highPrice > 0))
                  Text(
                    '${_language == 'bn' ? 'নিম্ন–উচ্চ' : 'Low–High'}: '
                    '৳${_amount(_marketPrice(item)!.lowPrice)}'
                    '–৳${_amount(_marketPrice(item)!.highPrice)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (_marketPrice(item) != null)
                  Text(
                    '${_language == 'bn' ? 'টিসিবি রিপোর্ট' : 'TCB report'}: '
                    '${_formatReportDate(_marketPrice(item)!.reportDate.isEmpty ? _marketPrice(item)!.updatedAt : _marketPrice(item)!.reportDate)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (_marketPrice(item) != null && !_marketPrice(item)!.verified)
                  Text(
                    _language == 'bn' ? '⚠ যাচাই প্রয়োজন' : '⚠ check',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                if (_marketPrice(item)?.reportLink.isNotEmpty == true)
                  Text(
                    '${_language == 'bn' ? 'সূত্র লিংক' : 'Source'}: '
                    '${_marketPrice(item)!.reportLink}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (purchases.length >= 2 || price.previous > 0)
                  Text(
                    '$trend ৳${_amount(price.change.abs())}, '
                    '${_amount(price.percent.abs())}%',
                    style: TextStyle(
                        color: changeColor, fontWeight: FontWeight.bold),
                  )
                else
                  Text(
                    _language == 'bn'
                        ? 'কমপক্ষে ১ বার কিনলে ট্রেন্ড দেখা যাবে'
                        : 'Buy at least 2 times to see the trend',
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
              ],
              const SizedBox(height: 6),
              Text(
                forecast.low <= 0
                    ? '${forecast.label} • ${forecast.reason}'
                    : '${forecast.label} • ৳${_amount(forecast.low)}–৳${_amount(forecast.high)} '
                        '(${forecast.confidence})',
                style: TextStyle(
                  color: forecast.direction == 'up'
                      ? Colors.red
                      : forecast.direction == 'down'
                          ? Colors.green
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                _language == 'bn'
                    ? 'অনুমান মাত্র, নিশ্চিত নয়'
                    : 'Estimate only',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension on _InsightItem {
  String getName(String language) => language == 'bn' ? bn : en;
}

class _InsightSkeletonCard extends StatelessWidget {
  const _InsightSkeletonCard();

  @override
  Widget build(BuildContext context) {
    return const Card(
      margin: EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 180,
              height: 18,
              child: ColoredBox(color: Color(0x33808080)),
            ),
            SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 12,
              child: ColoredBox(color: Color(0x22808080)),
            ),
          ],
        ),
      ),
    );
  }
}

extension<T> on List<T> {
  List<T> takeLast(int count) {
    if (length <= count) return List<T>.from(this);
    return sublist(length - count);
  }
}

class _InsightDetailScreen extends StatefulWidget {
  final _InsightItem item;
  final DatabaseService db;
  final List<PriceHistoryModel> history;
  final MarketPriceModel? market;
  final String language;
  final bool watchlist;
  final Map<String, dynamic>? alert;
  final Future<void> Function() onWatchlist;
  final Future<void> Function() onAlert;
  final Future<void> Function() onAddToBazar;

  const _InsightDetailScreen({
    required this.item,
    required this.db,
    required this.history,
    required this.market,
    required this.language,
    required this.watchlist,
    required this.alert,
    required this.onWatchlist,
    required this.onAlert,
    required this.onAddToBazar,
  });

  @override
  State<_InsightDetailScreen> createState() => _InsightDetailScreenState();
}

class _InsightDetailScreenState extends State<_InsightDetailScreen> {
  int _days = 30;

  DateTime _date(String value) =>
      DateTime.tryParse(value) ?? DateTime.fromMillisecondsSinceEpoch(0);

  String _amount(double value) =>
      AppTranslations.localizeDigits(value.toStringAsFixed(2), widget.language);

  @override
  Widget build(BuildContext context) {
    final purchases = widget.history.where((entry) {
      final date = _date(entry.purchaseDate);
      return entry.source == 'user' &&
          date.isAfter(DateTime.now().subtract(Duration(days: _days)));
    }).toList();
    final market = widget.market;
    final all = [...purchases];
    if (market != null) {
      all.add(PriceHistoryModel(
        itemNameEn: widget.item.en,
        itemNameBn: widget.item.bn,
        unit: widget.item.unit,
        pricePerUnit: market.marketPrice,
        pricePerBaseUnit: market.marketPrice,
        purchaseDate: market.updatedAt,
        source: 'market',
      ));
    }
    final values = purchases
        .map((entry) => entry.pricePerBaseUnit)
        .where((value) => value > 0)
        .toList();
    final high = values.isEmpty ? 0.0 : values.reduce(math.max);
    final low = values.isEmpty ? 0.0 : values.reduce(math.min);
    final average = values.isEmpty
        ? 0.0
        : values.fold<double>(0, (sum, value) => sum + value) / values.length;
    final today = values.isEmpty ? 0.0 : values.last;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item.getName(widget.language)),
        actions: [
          IconButton(
            onPressed: widget.onWatchlist,
            tooltip: widget.watchlist ? 'Remove watchlist' : 'Add to watchlist',
            icon: Icon(widget.watchlist ? Icons.star : Icons.star_border),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(
            spacing: 8,
            children: [7, 30, 180, 365]
                .map((days) => ChoiceChip(
                      selected: _days == days,
                      label: Text(
                          '$days ${widget.language == 'bn' ? 'দিন' : 'days'}'),
                      onSelected: (_) => setState(() => _days = days),
                    ))
                .toList(),
          ),
          const SizedBox(height: 10),
          if (purchases.length < 2)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  widget.language == 'bn'
                      ? 'কমপক্ষে ১ বার কিনলে ট্রেন্ড দেখা যাবে'
                      : 'Buy at least 2 times to see the trend',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            Card(
              child: SizedBox(
                height: 240,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _detailChart(purchases, market),
                ),
              ),
            ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 16,
                runSpacing: 10,
                children: [
                  _stat('Highest', high),
                  _stat('Lowest', low),
                  _stat('Average', average),
                  _stat('Today vs average', today - average),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Forecast',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  if (purchases.length < 2)
                    Text(widget.language == 'bn'
                        ? 'Forecast: Not enough data • Low confidence'
                        : 'Not enough data for a forecast • Low confidence')
                  else
                    const Text(
                        'Estimate based on recent direction and moving average.'),
                  const Text('Estimate only, not a guarantee.'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Past prices',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                if (all.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('No saved prices'),
                  )
                else
                  ...all.reversed.take(30).map((entry) => ListTile(
                        dense: true,
                        title: Text('৳${_amount(entry.pricePerBaseUnit)}'),
                        subtitle: Text(
                          '${DateFormat('d MMM y').format(_date(entry.purchaseDate))}'
                          ' • ${entry.source == 'market' ? 'Market data' : 'My purchase'}',
                        ),
                      )),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: widget.onAlert,
                  icon: const Icon(Icons.notifications_active),
                  label: Text(widget.language == 'bn'
                      ? 'দামের সতর্কতা'
                      : 'Price alert'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: widget.onAddToBazar,
                  icon: const Icon(Icons.add_shopping_cart),
                  label: Text(widget.language == 'bn'
                      ? 'আজকের বাজারে'
                      : 'Add to Bazar'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, double value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12)),
          Text('৳${_amount(value)}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      );

  Widget _detailChart(
    List<PriceHistoryModel> purchases,
    MarketPriceModel? market,
  ) {
    final purchaseSpots = <FlSpot>[];
    final purchaseDates = <DateTime>[];
    purchases
        .sort((a, b) => _date(a.purchaseDate).compareTo(_date(b.purchaseDate)));
    for (var i = 0; i < purchases.length; i++) {
      final entry = purchases[i];
      purchaseSpots.add(FlSpot(i.toDouble(), entry.pricePerBaseUnit));
      purchaseDates.add(_date(entry.purchaseDate));
    }

    final marketSpots = <FlSpot>[];
    final marketHistory = widget.history
        .where((entry) => entry.source == 'market')
        .where((entry) {
      final date = _date(entry.purchaseDate);
      return date.isAfter(DateTime.now().subtract(Duration(days: _days)));
    }).toList()
      ..sort((a, b) => _date(a.purchaseDate).compareTo(_date(b.purchaseDate)));
    for (var i = 0; i < marketHistory.length; i++) {
      marketSpots.add(FlSpot(i.toDouble(), marketHistory[i].pricePerBaseUnit));
      purchaseDates.add(_date(marketHistory[i].purchaseDate));
    }
    if (purchaseSpots.length < 2 && marketSpots.isEmpty) {
      return const Center(child: Text('Not enough chart data'));
    }

    return LineChart(
      LineChartData(
        gridData: const FlGridData(show: true),
        titlesData: const FlTitlesData(
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: purchaseSpots,
            color: Colors.green,
            barWidth: 3,
            dotData: const FlDotData(show: true),
          ),
          if (marketSpots.isNotEmpty)
            LineChartBarData(
              spots: marketSpots,
              color: Colors.blue,
              barWidth: 3,
              dotData: const FlDotData(show: true),
            ),
        ],
      ),
    );
  }
}

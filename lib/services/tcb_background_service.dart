import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import 'database_service.dart';
import 'market_price_service.dart';
import 'tcb_config.dart';

const tcbBackgroundTask = 'tcb_daily_refresh';
const tcbBackgroundUniqueName = 'bazar_hisab_tcb_daily_refresh';

@pragma('vm:entry-point')
void tcbBackgroundDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    if (taskName != tcbBackgroundTask) return false;
    try {
      final lookup = await InternetAddress.lookup('tcb.gov.bd')
          .timeout(const Duration(seconds: 10));
      if (lookup.isEmpty) return false;

      final db = DatabaseService();
      final feedSetting = await db.getSetting(TcbConfig.feedSettingKey);
      final feedValue = feedSetting.trim().isEmpty
          ? TcbConfig.feedUrlFromBuild
          : feedSetting.trim();
      if (feedValue.isEmpty) return false;
      final feedUri = Uri.tryParse(feedValue);
      if (feedUri == null || feedUri.scheme != 'https') return false;

      final service = MarketPriceService();
      final reports = await service.fetchListing(pages: 3);
      if (reports.isEmpty) return false;
      final latest = reports.first;
      final saved = await db.getSetting(TcbConfig.latestReportSettingKey);
      if (saved == latest.reportDate) return true;

      final prices = await service.fetchTcbJsonFeed(feed: feedUri);
      if (prices.isEmpty || prices.first.reportDate != latest.reportDate) {
        return false;
      }
      await db.cacheTcbReport(prices);
      await db.setSetting(TcbConfig.latestReportSettingKey, latest.reportDate);
      await db.setSetting(
          TcbConfig.lastRefreshedSettingKey, DateTime.now().toIso8601String());
      return true;
    } catch (error, stackTrace) {
      debugPrint('TCB background refresh failed: $error');
      debugPrint('$stackTrace');
      return false;
    }
  });
}

Future<void> initializeTcbBackgroundRefresh() async {
  await Workmanager().initialize(tcbBackgroundDispatcher);
  await Workmanager().registerPeriodicTask(
    tcbBackgroundUniqueName,
    tcbBackgroundTask,
    frequency: const Duration(hours: 24),
    initialDelay: const Duration(hours: 1),
    constraints: Constraints(
      networkType: NetworkType.connected,
    ),
  );
}

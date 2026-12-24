import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import '../services/database_service.dart';
import '../utils/app_translations.dart';

/// Service for managing local notifications
class NotificationService {
  static final Set<String> _pendingBudgetAlerts = {};
  final FlutterLocalNotificationsPlugin _notifications;

  NotificationService({FlutterLocalNotificationsPlugin? notifications})
      : _notifications = notifications ?? FlutterLocalNotificationsPlugin();

  /// Initialize the notification plugin
  Future<void> init({
    required BuildContext context,
    bool requestPermission = false,
  }) async {
    final initializationSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        onDidReceiveLocalNotification:
            (int id, String? title, String? body, String? payload) async {
          // Handle foreground notification
        },
      ),
    );

    await _notifications.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        // Handle tap on notification
      },
    );
    if (requestPermission) {
      final android = _notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
    }
  }

  /// Show daily shopping list reminder
  Future<void> showDailyListReminder({
    required BuildContext context,
    required String chosenTime, // e.g., "09:00"
  }) async {
    final title = AppTranslations.getText('daily_shopping_reminder', 'en');
    final body = AppTranslations.getText('daily_shopping_reminder_body', 'en');

    await _showNotification(
      id: 1,
      title: title,
      body: body,
      payload: 'daily_list_reminder',
    );
  }

  /// Show budget alert at specified percentage
  Future<void> showBudgetAlert({
    required BuildContext context,
    required String period, // 'weekly' or 'monthly'
    required double percentage, // 0.5, 0.8, or 1.0
    required double spent,
    required double amount,
    String language = 'en',
    int notificationId = 2,
  }) async {
    final threshold = percentage >= 1
        ? 100
        : percentage >= 0.8
            ? 80
            : 50;
    final periodText = AppTranslations.getText(
      period == 'weekly' ? 'weekly_budget' : 'monthly_budget',
      language,
    );
    final title = AppTranslations.getText('budget_alert', language);
    final body =
        '${AppTranslations.getText('budget_alert_${threshold}_percent', language)} '
        '${AppTranslations.localizeDigits(spent.toStringAsFixed(2), language)}/'
        '${AppTranslations.localizeDigits(amount.toStringAsFixed(2), language)} ৳';

    await _showNotification(
      id: notificationId,
      title: '$title: $periodText',
      body: body,
      payload: 'budget_alert',
    );
  }

  Future<void> checkBudgetAlerts({
    required BuildContext context,
    required String language,
  }) async {
    final db = DatabaseService();
    final budgets = await db.getBudgets();
    final now = DateTime.now();
    final weekStartDay = int.tryParse(await db.getSetting('week_start_day')) ??
        DateTime.saturday;

    for (final budget in budgets.where((entry) => entry.isActive)) {
      final start = budget.period == 'weekly'
          ? DateTime(now.year, now.month, now.day).subtract(Duration(
              days: (now.weekday - weekStartDay + DateTime.daysPerWeek) %
                  DateTime.daysPerWeek,
            ))
          : DateTime(now.year, now.month);
      final endExclusive = budget.period == 'weekly'
          ? start.add(const Duration(days: 7))
          : DateTime(start.year, start.month + 1);
      final spent = await db.getSpendingBetween(
        start: start,
        endExclusive: endExclusive,
        category: budget.category,
      );
      if (budget.amount <= 0 || !spent.isFinite) continue;

      for (final threshold in [50, 80, 100]) {
        if (spent < budget.amount * threshold / 100) continue;
        final rangeKey =
            '${start.toIso8601String().substring(0, 10)}_${budget.id}_$threshold';
        final settingKey = 'budget_alert_sent_$rangeKey';
        if ((await db.getSetting(settingKey)).isNotEmpty) continue;
        if (!_pendingBudgetAlerts.add(settingKey)) continue;

        try {
          final android = _notifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
          final permitted = await android?.requestNotificationsPermission();
          if (permitted == false) continue;
          if (!context.mounted) return;
          await showBudgetAlert(
            context: context,
            period: budget.period,
            percentage: threshold / 100,
            spent: spent,
            amount: budget.amount,
            language: language,
            notificationId: (budget.id ?? 0) * 100 + threshold,
          );
          await db.setSetting(settingKey, 'true');
        } finally {
          _pendingBudgetAlerts.remove(settingKey);
        }
      }
    }
  }

  /// Show warning when today's list goes over estimate
  Future<void> showOverBudgetWarning({
    required BuildContext context,
    required double overAmount,
  }) async {
    final amountText = overAmount.toStringAsFixed(0);

    await _showNotification(
      id: 3,
      title: AppTranslations.getText('over_budget_warning_title', 'en'),
      body: AppTranslations.getText('over_budget_warning_body', 'en')
          .replaceAll('{{amount}}', amountText),
      payload: 'over_budget_warning',
    );
  }

  /// Show weekly summary notification
  Future<void> showWeeklySummary({
    required BuildContext context,
    required double spent,
    required double saved,
    required double overpaid,
  }) async {
    final totalSpent = spent.toStringAsFixed(0);
    final totalSaved = saved.toStringAsFixed(0);
    final totalOverpaid = overpaid.toStringAsFixed(0);
    final netResult = saved - overpaid;

    String netText;
    if (netResult >= 0) {
      netText =
          '${AppTranslations.getText('net_saved', 'en')} ${netResult.toStringAsFixed(0)} ৳';
    } else {
      netText =
          '${AppTranslations.getText('net_overpaid', 'en')} ${(-netResult).toStringAsFixed(0)} ৳';
    }

    await _showNotification(
      id: 4,
      title: AppTranslations.getText('weekly_summary', 'en'),
      body: '${AppTranslations.getText('total_spent', 'en')} $totalSpent ৳\n'
          '${AppTranslations.getText('total_saved', 'en')} $totalSaved ৳\n'
          '${AppTranslations.getText('total_overpaid', 'en')} $totalOverpaid ৳\n'
          '$netText',
      payload: 'weekly_summary',
    );
  }

  /// Show price-rise alert for items on user's usual list
  Future<void> showPriceRiseAlert({
    required BuildContext context,
    required String itemName,
    required double currentPrice,
    required double previousPrice,
  }) async {
    final priceIncrease = currentPrice - previousPrice;
    final percentIncrease =
        previousPrice > 0 ? (priceIncrease / previousPrice) * 100 : 0;
    final priceIncreaseText = priceIncrease.toStringAsFixed(0);
    final percentText = percentIncrease.toStringAsFixed(1);

    String title, body;
    if (percentIncrease > 15) {
      title = AppTranslations.getText('price_rise_alert_high', 'en');
      body = '${AppTranslations.getText('price_rise_alert_body_high', 'en')}'
          '@item: $itemName\n'
          '${AppTranslations.getText('price_increased', 'en')}: $priceIncreaseText ৳\n'
          '${AppTranslations.getText('percent_increase', 'en')}: $percentText%';
    } else if (percentIncrease > 5) {
      title = AppTranslations.getText('price_rise_alert_medium', 'en');
      body = '${AppTranslations.getText('price_rise_alert_body_medium', 'en')}'
          '@item: $itemName\n'
          '${AppTranslations.getText('price_increased', 'en')}: $priceIncreaseText ৳\n'
          '${AppTranslations.getText('percent_increase', 'en')}: $percentText%';
    } else {
      title = AppTranslations.getText('price_rise_alert_low', 'en');
      body = '${AppTranslations.getText('price_rise_alert_body_low', 'en')}'
          '@item: $itemName\n'
          '${AppTranslations.getText('price_increased', 'en')}: $priceIncreaseText ৳\n'
          '${AppTranslations.getText('percent_increase', 'en')}: $percentText%';
    }

    await _showNotification(
      id: 5,
      title: title,
      body: body,
      payload: 'price_rise_alert',
    );
  }

  /// Show price-drop alert
  Future<void> showPriceDropAlert({
    required BuildContext context,
    required String itemName,
    required double currentPrice,
    required double marketPrice,
  }) async {
    final priceDrop = marketPrice - currentPrice;
    final percentDrop = marketPrice > 0 ? (priceDrop / marketPrice) * 100 : 0;
    final priceDropText = priceDrop.toStringAsFixed(0);
    final percentDropText = percentDrop.toStringAsFixed(1);

    String title, body;
    if (percentDrop > 15) {
      title = AppTranslations.getText('price_drop_alert_high', 'en');
      body = '${AppTranslations.getText('price_drop_alert_body_high', 'en')}'
          '@item: $itemName\n'
          '${AppTranslations.getText('price_dropped', 'en')}: $priceDropText ৳\n'
          '${AppTranslations.getText('percent_drop', 'en')}: $percentDropText%';
    } else if (percentDrop > 5) {
      title = AppTranslations.getText('price_drop_alert_medium', 'en');
      body = '${AppTranslations.getText('price_drop_alert_body_medium', 'en')}'
          '@item: $itemName\n'
          '${AppTranslations.getText('price_dropped', 'en')}: $priceDropText ৳\n'
          '${AppTranslations.getText('percent_drop', 'en')}: $percentDropText%';
    } else {
      title = AppTranslations.getText('price_drop_alert_low', 'en');
      body = '${AppTranslations.getText('price_drop_alert_body_low', 'en')}'
          '@item: $itemName\n'
          '${AppTranslations.getText('price_dropped', 'en')}: $priceDropText ৳\n'
          '${AppTranslations.getText('percent_drop', 'en')}: $percentDropText%';
    }

    await _showNotification(
      id: 6,
      title: title,
      body: body,
      payload: 'price_drop_alert',
    );
  }

  /// Generic notification method
  Future<void> _showNotification({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {
    const AndroidNotificationDetails androidPlatformChannelSpecifics =
        AndroidNotificationDetails(
      'bazar_hisab_channel',
      'Bazar Hisab Notifications',
      importance: Importance.high,
      priority: Priority.high,
      ticker: 'ticker',
    );

    const NotificationDetails platformChannelSpecifics =
        NotificationDetails(android: androidPlatformChannelSpecifics);

    await _notifications.show(
      id,
      title,
      body,
      platformChannelSpecifics,
      payload: payload,
    );
  }

  /// Cancel all notifications
  Future<void> cancelAll() async {
    await _notifications.cancelAll();
  }

  /// Cancel specific notification
  Future<void> cancel(int id) async {
    await _notifications.cancel(id);
  }
}

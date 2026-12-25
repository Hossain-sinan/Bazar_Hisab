class TcbConfig {
  static const listingUrl = 'https://tcb.gov.bd/pages/daily-rmps';
  static const feedUrlFromBuild = String.fromEnvironment(
    'TCB_JSON_FEED_URL',
    defaultValue: 'https://hossain-sinan.github.io/Bazar_Hisab/latest.json',
  );
  static const sourceSettingKey = 'market_price_source_url';
  static const feedSettingKey = 'tcb_json_feed_url';
  static const latestReportSettingKey = 'tcb_latest_report_date';
  static const lastRefreshedSettingKey = 'tcb_last_refreshed';
}

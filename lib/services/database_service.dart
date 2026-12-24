import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:flutter/foundation.dart';
import '../models/item_model.dart';
import '../models/bazar_list_model.dart';
import '../models/list_item_model.dart';
import '../models/fare_model.dart';
import '../models/budget_model.dart';
import '../models/price_history_model.dart';
import '../models/market_price_model.dart';
import 'tcb_item_catalog.dart';

class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  static Database? _database;
  final ValueNotifier<int> dataRevision = ValueNotifier<int>(0);

  void _notifyDataChanged() => dataRevision.value++;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<void> closeDatabase() async {
    if (_database == null) return;
    await _database!.close();
    _database = null;
  }

  Future<Database> _initDatabase() async {
    String path = join(await getDatabasesPath(), 'bazar_hisab.db');
    return await openDatabase(
      path,
      version: 21,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name_en TEXT NOT NULL,
        name_bn TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'Grocery',
        default_unit TEXT NOT NULL DEFAULT 'kg',
        icon_name TEXT,
        default_price REAL DEFAULT 0.0,
        is_custom INTEGER DEFAULT 0,
        is_tcb INTEGER DEFAULT 0,
        created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE bazar_lists (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        date TEXT NOT NULL,
        is_template INTEGER DEFAULT 0,
        status TEXT DEFAULT 'draft',
        total_estimated REAL DEFAULT 0.0,
        total_actual REAL DEFAULT 0.0,
        notes TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE list_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        list_id INTEGER NOT NULL,
        item_id INTEGER,
        item_name_en TEXT NOT NULL,
        item_name_bn TEXT NOT NULL DEFAULT '',
        category TEXT NOT NULL DEFAULT 'Grocery',
        icon_name TEXT DEFAULT 'shopping_bag',
        unit TEXT NOT NULL DEFAULT 'kg',
        estimated_price_unit TEXT NOT NULL DEFAULT '',
        planned_qty REAL DEFAULT 1.0,
        estimated_price REAL DEFAULT 0.0,
        estimated_total REAL DEFAULT 0.0,
        actual_qty REAL DEFAULT 0.0,
        actual_unit TEXT NOT NULL DEFAULT '',
        actual_price REAL DEFAULT 0.0,
        actual_price_unit TEXT NOT NULL DEFAULT '',
        actual_total REAL DEFAULT 0.0,
        is_bought INTEGER DEFAULT 0,
        is_skipped INTEGER DEFAULT 0,
        note TEXT DEFAULT ''
      )
    ''');

    await db.execute('''
      CREATE TABLE fares (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        vehicle_type TEXT NOT NULL DEFAULT 'rickshaw',
        from_location TEXT NOT NULL DEFAULT '',
        to_location TEXT,
        amount REAL DEFAULT 0.0,
        note TEXT DEFAULT '',
        fare_date TEXT NOT NULL DEFAULT (date('now')),
        created_at TEXT DEFAULT (date('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE budgets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        period TEXT NOT NULL DEFAULT 'monthly',
        category TEXT DEFAULT NULL,
        amount REAL DEFAULT 0.0,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        is_active INTEGER DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE price_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        item_name_en TEXT NOT NULL,
        item_name_bn TEXT NOT NULL DEFAULT '',
        unit TEXT NOT NULL DEFAULT 'kg',
        price_per_unit REAL DEFAULT 0.0,
        price_per_base_unit REAL DEFAULT 0.0,
        purchase_date TEXT NOT NULL DEFAULT (date('now')),
        source TEXT DEFAULT 'user',
        list_item_id INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE market_prices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        item_id INTEGER,
        item_name_en TEXT NOT NULL,
        item_name_bn TEXT NOT NULL DEFAULT '',
        category TEXT NOT NULL DEFAULT 'Grocery',
        unit TEXT NOT NULL DEFAULT 'kg',
        market_price REAL DEFAULT 0.0,
        previous_price REAL DEFAULT 0.0,
        advice TEXT DEFAULT 'normal',
        reason_en TEXT DEFAULT '',
        reason_bn TEXT DEFAULT '',
        confidence TEXT DEFAULT 'medium',
        best_day_en TEXT DEFAULT 'Friday',
        best_day_bn TEXT DEFAULT 'শুক্রবার',
        updated_at TEXT DEFAULT (date('now')),
        low_price REAL DEFAULT 0.0,
        high_price REAL DEFAULT 0.0,
        report_date TEXT DEFAULT '',
        report_link TEXT DEFAULT '',
        source TEXT DEFAULT 'TCB Dhaka retail',
        refreshed_at TEXT DEFAULT '',
        verified INTEGER DEFAULT 1,
        previous_week_low REAL DEFAULT 0.0,
        previous_week_high REAL DEFAULT 0.0,
        previous_month_low REAL DEFAULT 0.0,
        previous_month_high REAL DEFAULT 0.0,
        previous_year_low REAL DEFAULT 0.0,
        previous_year_high REAL DEFAULT 0.0
      )
    ''');
    await db.execute(
      'CREATE UNIQUE INDEX uq_market_item_report '
      'ON market_prices(item_name_en, report_date)',
    );

    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    // Insert seed items - using SeedData class directly (not via DatabaseService)
    // Note: SeedData.getInitialItems() returns ListItemModel instances
    // We need to handle these appropriately - for now, skip seed data insertion on init
    // The seed data should be managed separately or through the SeedData class directly
    // final seedItems = SeedData().getInitialItems();
    // if (seedItems.isNotEmpty) {
    //   final batch = db.batch();
    //   for (var item in seedItems) {
    //     batch.insert('items', item.toMap());
    //   }
    //   await batch.commit();
    // }

    // Insert default settings
    await db.insert('settings', {
      'key': 'language',
      'value': 'en',
    });
    await db.insert('settings', {
      'key': 'dark_mode',
      'value': 'false',
    });
    await db.insert('settings', {
      'key': 'week_start_day',
      'value': '6',
    });

    await ensureTcbItems(db);
    await _repairLegacyHistoryData(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 16) {
      await db.execute(
        "ALTER TABLE list_items ADD COLUMN estimated_price_unit TEXT NOT NULL DEFAULT ''",
      );
      await db.execute(
        'ALTER TABLE list_items ADD COLUMN estimated_total REAL DEFAULT 0.0',
      );
      await db.execute(
        "ALTER TABLE list_items ADD COLUMN actual_unit TEXT NOT NULL DEFAULT ''",
      );
      await db.execute(
        "ALTER TABLE list_items ADD COLUMN actual_price_unit TEXT NOT NULL DEFAULT ''",
      );
      await db.execute(
        'ALTER TABLE list_items ADD COLUMN actual_total REAL DEFAULT 0.0',
      );
      await db.execute(
        'ALTER TABLE budgets ADD COLUMN is_active INTEGER DEFAULT 1',
      );
      await db.execute(
        'UPDATE list_items SET estimated_total = estimated_price * planned_qty, '
        'actual_total = actual_price * actual_qty',
      );
      await db.insert(
        'settings',
        {'key': 'week_start_day', 'value': '6'},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    if (oldVersion < 17) {
      await db
          .execute('ALTER TABLE price_history ADD COLUMN list_item_id INTEGER');
    }
    if (oldVersion < 18) {
      await _repairLegacyHistoryData(db);
    }
    if (oldVersion < 19) {
      await db.execute(
          'ALTER TABLE market_prices ADD COLUMN low_price REAL DEFAULT 0.0');
      await db.execute(
          'ALTER TABLE market_prices ADD COLUMN high_price REAL DEFAULT 0.0');
      await db.execute(
          "ALTER TABLE market_prices ADD COLUMN report_date TEXT DEFAULT ''");
      await db.execute(
          "ALTER TABLE market_prices ADD COLUMN report_link TEXT DEFAULT ''");
      await db.execute(
          "ALTER TABLE market_prices ADD COLUMN source TEXT DEFAULT 'TCB Dhaka retail'");
      await db.execute(
          "ALTER TABLE market_prices ADD COLUMN refreshed_at TEXT DEFAULT ''");
      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS uq_market_item_report '
        'ON market_prices(item_name_en, report_date)',
      );
      await db.delete(
        'market_prices',
        where: "report_date = '' AND item_name_en IN (?, ?, ?)",
        whereArgs: ['Miniket Rice', 'Soybean Oil', 'Local Onion'],
      );
    }
    if (oldVersion < 20) {
      await db.execute('ALTER TABLE items ADD COLUMN is_tcb INTEGER DEFAULT 0');
      await db.execute('ALTER TABLE market_prices ADD COLUMN item_id INTEGER');
      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS uq_market_item_report_id '
        'ON market_prices(item_id, report_date)',
      );
      await ensureTcbItems(db);
    }
    if (oldVersion < 21) {
      await db.execute('ALTER TABLE market_prices ADD COLUMN verified INTEGER DEFAULT 1');
      await db.execute('ALTER TABLE market_prices ADD COLUMN previous_week_low REAL DEFAULT 0.0');
      await db.execute('ALTER TABLE market_prices ADD COLUMN previous_week_high REAL DEFAULT 0.0');
      await db.execute('ALTER TABLE market_prices ADD COLUMN previous_month_low REAL DEFAULT 0.0');
      await db.execute('ALTER TABLE market_prices ADD COLUMN previous_month_high REAL DEFAULT 0.0');
      await db.execute('ALTER TABLE market_prices ADD COLUMN previous_year_low REAL DEFAULT 0.0');
      await db.execute('ALTER TABLE market_prices ADD COLUMN previous_year_high REAL DEFAULT 0.0');
    }
  }

  Future<void> _repairLegacyHistoryData(Database db) async {
    final historyRows = await db.query(
      'price_history',
      columns: ['list_item_id', 'purchase_date'],
      where: 'list_item_id IS NOT NULL',
    );

    for (final row in historyRows) {
      final listItemId = row['list_item_id'] as int?;
      final purchaseDate = row['purchase_date'] as String?;
      if (listItemId == null || purchaseDate == null) continue;
      final dateKey = purchaseDate.length >= 10
          ? purchaseDate.substring(0, 10)
          : purchaseDate;

      final listItems = await db.query(
        'list_items',
        where: 'id = ?',
        whereArgs: [listItemId],
        limit: 1,
      );
      if (listItems.isEmpty) continue;

      final existingList = await db.query(
        'bazar_lists',
        where: 'substr(date, 1, 10) = ? AND is_template = 0',
        whereArgs: [dateKey],
        orderBy: 'date DESC',
        limit: 1,
      );

      int listId;
      if (existingList.isNotEmpty) {
        listId = existingList.first['id'] as int;
      } else {
        listId = await db.insert('bazar_lists', {
          'title': 'Bazar',
          'date':
              '$dateKey${purchaseDate.length > 10 ? purchaseDate.substring(10) : 'T00:00:00'}',
          'is_template': 0,
          'status': 'draft',
          'total_estimated': 0.0,
          'total_actual': 0.0,
        });
      }

      await db.update(
        'list_items',
        {'list_id': listId},
        where: 'id = ?',
        whereArgs: [listItemId],
      );
    }
  }

  Future<void> ensureTcbItems(Database db) async {
    for (final item in TcbItemCatalog.items) {
      final en = item['en']!;
      final bn = item['bn']!;
      final unit = item['unit']!;
      final group = item['group']!;
      final existing = await db.query(
        'items',
        where: 'LOWER(name_en) = ? OR name_bn = ?',
        whereArgs: [en.toLowerCase(), bn],
        limit: 1,
      );
      if (existing.isNotEmpty) continue;
      await db.insert('items', {
        'name_en': en,
        'name_bn': bn,
        'category': 'Grocery',
        'default_unit': unit,
        'icon_name': group == 'egg'
            ? 'egg'
            : group == 'fish'
                ? 'set_meal'
                : group == 'vegetables'
                    ? 'eco'
                    : 'shopping_bag',
        'default_price': 0.0,
        'is_custom': 0,
        'is_tcb': 1,
        'created_at': DateTime.now().toIso8601String(),
      });
    }
  }

  // ========== ITEMS CRUD ==========

  Future<int> insertItem(ItemModel item) async {
    final db = await this.database;
    return await db.insert('items', item.toMap());
  }

  Future<List<ItemModel>> getItems({String? category}) async {
    final db = await this.database;
    final List<Map<String, dynamic>> maps;
    if (category != null) {
      maps = await db.query(
        'items',
        where: 'category = ?',
        whereArgs: [category],
      );
    } else {
      maps = await db.query('items');
    }
    return List.generate(maps.length, (i) => ItemModel.fromMap(maps[i]));
  }

  Future<int> updateItem(ItemModel item) async {
    final db = await this.database;
    return await db.update(
      'items',
      item.toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<int> deleteItem(int id) async {
    final db = await this.database;
    return await db.delete(
      'items',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ========== BAZAR LISTS CRUD ==========

  Future<int> insertBazarList(BazarListModel list) async {
    final db = await this.database;
    final id = await db.insert('bazar_lists', list.toMap());
    _notifyDataChanged();
    return id;
  }

  Future<BazarListModel> ensureDailyRecord({DateTime? date}) async {
    final now = date ?? DateTime.now();
    final dateKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final db = await database;
    final existing = await db.query(
      'bazar_lists',
      where: 'substr(date, 1, 10) = ? AND is_template = 0',
      whereArgs: [dateKey],
      orderBy: 'date DESC',
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return BazarListModel.fromMap(existing.first);
    }

    final record = BazarListModel(
      title: 'Bazar',
      date: now.toIso8601String(),
      isTemplate: false,
      status: 'draft',
    );
    final id = await insertBazarList(record);
    return record.copyWith(id: id);
  }

  Future<List<BazarListModel>> getBazarLists() async {
    final db = await this.database;
    final List<Map<String, dynamic>> maps =
        await db.query('bazar_lists', orderBy: 'date DESC');
    return List.generate(maps.length, (i) => BazarListModel.fromMap(maps[i]));
  }

  Future<BazarListModel?> getBazarList(int id) async {
    final db = await this.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'bazar_lists',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (maps.isEmpty) return null;
    return BazarListModel.fromMap(maps.first);
  }

  Future<int> updateBazarList(BazarListModel list) async {
    final db = await this.database;
    final changed = await db.update(
      'bazar_lists',
      list.toMap(),
      where: 'id = ?',
      whereArgs: [list.id],
    );
    if (changed > 0) _notifyDataChanged();
    return changed;
  }

  Future<int> deleteBazarList(int id) async {
    final db = await this.database;
    final changed = await db.delete(
      'bazar_lists',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed > 0) _notifyDataChanged();
    return changed;
  }

  // ========== LIST ITEMS CRUD ==========

  Future<int> insertListItem(ListItemModel item, int listId) async {
    final db = await this.database;
    final id = await db.insert('list_items', item.toMap(listId));
    _notifyDataChanged();
    return id;
  }

  Future<List<ListItemModel>> getListItems(int listId) async {
    final db = await this.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'list_items',
      where: 'list_id = ?',
      whereArgs: [listId],
    );
    return List.generate(maps.length, (i) => ListItemModel.fromMap(maps[i]));
  }

  Future<int> updateListItem(ListItemModel item) async {
    final db = await this.database;
    final changed = await db.update(
      'list_items',
      item.toMap(item.listId ?? 0),
      where: 'id = ?',
      whereArgs: [item.id],
    );
    if (changed > 0) _notifyDataChanged();
    return changed;
  }

  Future<int> deleteListItem(int id) async {
    final db = await this.database;
    await db.delete(
      'price_history',
      where: 'list_item_id = ?',
      whereArgs: [id],
    );
    final changed = await db.delete(
      'list_items',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed > 0) _notifyDataChanged();
    return changed;
  }

  Future<List<ListItemModel>> getUnboughtItems(int listId) async {
    final db = await this.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'list_items',
      where: 'list_id = ? AND is_bought = 0 AND is_skipped = 0',
      whereArgs: [listId],
    );
    return List.generate(maps.length, (i) => ListItemModel.fromMap(maps[i]));
  }

  Future<List<ListItemModel>> getBoughtItems(int listId) async {
    final db = await this.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'list_items',
      where: 'list_id = ? AND is_bought = 1',
      whereArgs: [listId],
    );
    return List.generate(maps.length, (i) => ListItemModel.fromMap(maps[i]));
  }

  // ========== FARES CRUD ==========

  Future<int> insertFare(FareModel fare) async {
    final db = await this.database;
    final id = await db.insert('fares', fare.toMap());
    _notifyDataChanged();
    return id;
  }

  Future<List<FareModel>> getFares({String? date}) async {
    final db = await this.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'fares',
      where: date == null ? null : 'substr(fare_date, 1, 10) = ?',
      whereArgs: date == null ? null : [date],
      orderBy: 'fare_date DESC',
    );
    return List.generate(maps.length, (i) => FareModel.fromMap(maps[i]));
  }

  Future<int> updateFare(FareModel fare) async {
    final db = await this.database;
    final changed = await db.update(
      'fares',
      fare.toMap(),
      where: 'id = ?',
      whereArgs: [fare.id],
    );
    if (changed > 0) _notifyDataChanged();
    return changed;
  }

  Future<int> deleteFare(int id) async {
    final db = await this.database;
    final changed = await db.delete(
      'fares',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed > 0) _notifyDataChanged();
    return changed;
  }

  // ========== BUDGETS CRUD ==========

  Future<int> insertBudget(BudgetModel budget) async {
    final db = await this.database;
    return await db.insert('budgets', budget.toMap());
  }

  Future<List<BudgetModel>> getBudgets() async {
    final db = await this.database;
    final List<Map<String, dynamic>> maps =
        await db.query('budgets', orderBy: 'start_date DESC');
    return List.generate(maps.length, (i) => BudgetModel.fromMap(maps[i]));
  }

  Future<int> saveBudget(BudgetModel budget) async {
    final db = await this.database;
    final existing = await db.query(
      'budgets',
      where:
          'period = ? AND (category = ? OR (category IS NULL AND ? IS NULL))',
      whereArgs: [budget.period, budget.category, budget.category],
      limit: 1,
    );

    if (existing.isEmpty) {
      final id = await db.insert('budgets', budget.toMap());
      _notifyDataChanged();
      return id;
    }

    final id = existing.first['id'] as int;
    await db.update(
      'budgets',
      budget.copyWith(id: id).toMap(),
      where: 'id = ?',
      whereArgs: [id],
    );
    _notifyDataChanged();
    return id;
  }

  Future<double> getDailyItemTotal(String date) async {
    final db = await this.database;
    final result = await db.rawQuery(
      'SELECT COALESCE(SUM(li.actual_total), 0) AS total '
      'FROM list_items li JOIN bazar_lists bl ON bl.id = li.list_id '
      'WHERE substr(bl.date, 1, 10) = ? '
      'AND bl.is_template = 0 AND li.is_bought = 1 AND li.is_skipped = 0',
      [date],
    );
    return (result.first['total'] as num?)?.toDouble() ?? 0;
  }

  Future<double> getSpendingBetween({
    required DateTime start,
    required DateTime endExclusive,
    String? category,
  }) async {
    final db = await this.database;
    final startDate = start.toIso8601String().substring(0, 10);
    final endDate = endExclusive.toIso8601String().substring(0, 10);
    var itemTotal = 0.0;
    var fareTotal = 0.0;

    if (category != 'Fare') {
      final categoryFilter = category == null || category == 'Overall'
          ? ''
          : ' AND li.category = ?';
      final args = <Object?>[startDate, endDate];
      if (categoryFilter.isNotEmpty) args.add(category);
      final result = await db.rawQuery(
        'SELECT COALESCE(SUM(li.actual_total), 0) AS total '
        'FROM list_items li JOIN bazar_lists bl ON bl.id = li.list_id '
        'WHERE bl.date >= ? AND bl.date < ? AND bl.is_template = 0 '
        'AND li.is_bought = 1$categoryFilter',
        args,
      );
      itemTotal = (result.first['total'] as num?)?.toDouble() ?? 0;
    }

    if (category == null || category == 'Overall' || category == 'Fare') {
      final result = await db.rawQuery(
        'SELECT COALESCE(SUM(amount), 0) AS total FROM fares '
        'WHERE substr(fare_date, 1, 10) >= ? '
        'AND substr(fare_date, 1, 10) < ?',
        [startDate, endDate],
      );
      fareTotal = (result.first['total'] as num?)?.toDouble() ?? 0;
    }

    return itemTotal + fareTotal;
  }

  Future<int> deleteBudget(int id) async {
    final db = await this.database;
    final changed = await db.delete(
      'budgets',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed > 0) _notifyDataChanged();
    return changed;
  }

  Future<int> updateBudget(BudgetModel budget) async {
    final db = await this.database;
    return await db.update(
      'budgets',
      budget.toMap(),
      where: 'id = ?',
      whereArgs: [budget.id],
    );
  }

  // ========== PRICE HISTORY CRUD ==========

  Future<int> insertPriceHistory(PriceHistoryModel history) async {
    final db = await this.database;
    final id = await db.insert('price_history', history.toMap());
    _notifyDataChanged();
    return id;
  }

  Future<void> savePriceHistoryForListItem(
    PriceHistoryModel history,
    int listItemId,
  ) async {
    final db = await database;
    final row = await db.query(
      'price_history',
      columns: ['id'],
      where: 'list_item_id = ?',
      whereArgs: [listItemId],
      limit: 1,
    );
    final values = history.toMap()..remove('id');
    values['list_item_id'] = listItemId;
    if (row.isEmpty) {
      await db.insert('price_history', values);
    } else {
      await db.update(
        'price_history',
        values,
        where: 'id = ?',
        whereArgs: [row.first['id']],
      );
    }
    _notifyDataChanged();
  }

  Future<void> deletePriceHistoryForListItem(int listItemId) async {
    final db = await database;
    final changed = await db.delete(
      'price_history',
      where: 'list_item_id = ?',
      whereArgs: [listItemId],
    );
    if (changed > 0) _notifyDataChanged();
  }

  Future<List<PriceHistoryModel>> getPriceHistory(String itemName,
      {int limit = 30}) async {
    final db = await this.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'price_history',
      where: 'item_name_en LIKE ? OR item_name_bn LIKE ?',
      whereArgs: ['%$itemName%', '%$itemName%'],
      orderBy: 'purchase_date DESC',
      limit: limit,
    );
    return List.generate(
        maps.length, (i) => PriceHistoryModel.fromMap(maps[i]));
  }

  Future<int> deletePriceHistory(int id) async {
    final db = await this.database;
    return await db.delete(
      'price_history',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ========== MARKET PRICES CRUD ==========

  Future<int> insertMarketPrice(MarketPriceModel price) async {
    final db = await this.database;
    final id = await db.insert('market_prices', price.toMap());
    _notifyDataChanged();
    return id;
  }

  Future<void> cacheMarketPrices(List<MarketPriceModel> prices) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final price in prices) {
        final existing = await txn.query(
          'market_prices',
          columns: ['id'],
          where: 'item_name_en = ? OR item_name_bn = ?',
          whereArgs: [price.itemNameEn, price.itemNameBn],
          limit: 1,
        );
        if (existing.isEmpty) {
          await txn.insert('market_prices', price.toMap());
        } else {
          await txn.update(
            'market_prices',
            price.toMap()..remove('id'),
            where: 'id = ?',
            whereArgs: [existing.first['id']],
          );
        }
      }
    });
    if (prices.isNotEmpty) _notifyDataChanged();
  }

  Future<int> cacheTcbReport(List<MarketPriceModel> prices) async {
    if (prices.isEmpty) return 0;
    final db = await database;
    var saved = 0;
    await db.transaction((txn) async {
      for (final price in prices) {
        if (price.marketPrice <= 0 ||
            price.reportDate.isEmpty ||
            price.itemNameEn.isEmpty) {
          continue;
        }
        final reportDateKey = price.reportDate.substring(0, 10);
        final itemRows = await txn.query(
          'items',
          columns: ['id'],
          where: 'LOWER(name_en) = ? OR name_bn = ?',
          whereArgs: [price.itemNameEn.toLowerCase(), price.itemNameBn],
          limit: 1,
        );
        final itemId = itemRows.isEmpty ? null : itemRows.first['id'] as int?;
        final data = price.toMap()
          ..['item_id'] = itemId
          ..['report_date'] = reportDateKey
          ..['updated_at'] = reportDateKey;
        final existing = await txn.query(
          'market_prices',
          columns: ['id'],
          where: '(item_id = ? OR item_name_en = ?) AND report_date = ?',
          whereArgs: [itemId, price.itemNameEn, reportDateKey],
          limit: 1,
        );
        if (existing.isEmpty) {
          await txn.insert('market_prices', data);
          saved++;
        } else {
          await txn.update(
            'market_prices',
            data..remove('id'),
            where: 'id = ?',
            whereArgs: [existing.first['id']],
          );
        }

        final history = await txn.query(
          'price_history',
          columns: ['id'],
          where: 'item_name_en = ? AND substr(purchase_date, 1, 10) = ? '
              'AND source = ?',
          whereArgs: [price.itemNameEn, reportDateKey, 'market'],
          limit: 1,
        );
        if (history.isEmpty) {
          await txn.insert('price_history', {
            'item_name_en': price.itemNameEn,
            'item_name_bn': price.itemNameBn,
            'unit': price.unit,
            'price_per_unit': price.marketPrice,
            'price_per_base_unit': price.marketPrice,
            'purchase_date': reportDateKey,
            'source': 'market',
            'list_item_id': null,
          });
        }
      }
    });
    if (saved > 0) _notifyDataChanged();
    return saved;
  }

  Future<List<MarketPriceModel>> getMarketPrices([String? category]) async {
    final db = await this.database;
    final List<Map<String, dynamic>> maps;
    if (category != null && category.isNotEmpty) {
      maps = await db.query(
        'market_prices',
        where: 'category = ?',
        whereArgs: [category],
        orderBy: 'updated_at DESC',
      );
    } else {
      maps = await db.query('market_prices', orderBy: 'updated_at DESC');
    }
    return List.generate(maps.length, (i) => MarketPriceModel.fromMap(maps[i]));
  }

  Future<int> deleteMarketPrice(int id) async {
    final db = await this.database;
    final changed = await db.delete(
      'market_prices',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed > 0) _notifyDataChanged();
    return changed;
  }

  Future<int> updateMarketPrice(MarketPriceModel price) async {
    final db = await this.database;
    final changed = await db.update(
      'market_prices',
      price.toMap(),
      where: 'id = ?',
      whereArgs: [price.id],
    );
    if (changed > 0) _notifyDataChanged();
    return changed;
  }

  // ========== SETTINGS CRUD ==========

  Future<String> getSetting(String key) async {
    final db = await this.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [key],
    );
    if (maps.isEmpty) return '';
    return maps.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await this.database;
    await db.insert(
      'settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clearAllData() async {
    final db = await this.database;
    await db.delete('list_items');
    await db.delete('bazar_lists');
    await db.delete('fares');
    await db.delete('budgets');
    await db.delete('price_history');
    await db.delete('market_prices');
    await db.delete('settings');
    // Do not delete items - they are the seed data
  }
}

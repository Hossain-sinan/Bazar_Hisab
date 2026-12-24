import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:bazar_hisab/models/bazar_list_model.dart';
import 'package:bazar_hisab/models/fare_model.dart';
import 'package:bazar_hisab/models/list_item_model.dart';
import 'package:bazar_hisab/models/price_history_model.dart';
import 'package:bazar_hisab/screens/fare_screen.dart';
import 'package:bazar_hisab/screens/home_screen.dart';
import 'package:bazar_hisab/services/database_service.dart';
import 'package:bazar_hisab/providers/theme_provider.dart';
import 'package:bazar_hisab/utils/app_translations.dart';
import 'package:bazar_hisab/services/unit_converter.dart';
import 'package:bazar_hisab/services/backup_service.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final DatabaseService _db = DatabaseService();
  final TextEditingController _searchController = TextEditingController();
  String _language = 'en';
  String _search = '';
  List<_HistoryRecord> _records = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _db.dataRevision.addListener(_handleDataChange);
    _load();
  }

  void _handleDataChange() {
    if (mounted) _load();
  }

  @override
  void dispose() {
    _db.dataRevision.removeListener(_handleDataChange);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final theme = ThemeProvider();
    final language = await theme.getSetting('language') ?? 'en';
    final lists =
        (await _db.getBazarLists()).where((list) => !list.isTemplate).toList();
    final groups = <String, List<BazarListModel>>{};
    for (final list in lists) {
      final date =
          list.date.length >= 10 ? list.date.substring(0, 10) : list.date;
      groups.putIfAbsent(date, () => []).add(list);
    }
    for (final fare in await _db.getFares()) {
      final date = fare.fareDate.length >= 10
          ? fare.fareDate.substring(0, 10)
          : fare.fareDate;
      groups.putIfAbsent(date, () => []);
    }
    final records = <_HistoryRecord>[];
    for (final entry in groups.entries) {
      final items = <ListItemModel>[];
      for (final list in entry.value) {
        if (list.id != null) {
          items.addAll(
            (await _db.getListItems(list.id!))
                .where((item) => item.isBought && !item.isSkipped),
          );
        }
      }
      records.add(_HistoryRecord(
        date: entry.key,
        items: items,
        fares: await _db.getFares(date: entry.key),
        isCompleted: entry.value.any((list) => list.status == 'completed'),
        dateTime: entry.value
            .map((list) => list.date)
            .followedBy(
              (await _db.getFares(date: entry.key))
                  .map((fare) => fare.createdAt ?? fare.fareDate),
            )
            .fold<String?>(null, (latest, value) {
          if (latest == null) return value;
          return value.compareTo(latest) > 0 ? value : latest;
        }),
      ));
    }
    records.sort((a, b) => b.date.compareTo(a.date));
    if (!mounted) return;
    setState(() {
      _language = language;
      _records = records;
      _loading = false;
    });
  }

  Future<void> _backupDatabase() async {
    try {
      await BackupService.backupDatabase();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup saved successfully')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  Future<void> _restoreDatabase() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(AppTranslations.getText('restore_data', _language)),
        content: const Text(
          'Restore this backup? Current app data will be replaced.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(AppTranslations.getText('restore_data', _language)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await BackupService.restoreDatabase();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup restored successfully')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  String _amount(double amount) => AppTranslations.localizeDigits(
        amount.toStringAsFixed(2),
        _language,
      );

  List<_HistoryRecord> get _filteredRecords {
    final query = _search.trim().toLowerCase();
    if (query.isEmpty) return _records;
    return _records.where((record) {
      return record.date.toLowerCase().contains(query) ||
          record.items.any((item) =>
              item.itemNameEn.toLowerCase().contains(query) ||
              item.itemNameBn.toLowerCase().contains(query)) ||
          record.fares.any((fare) =>
              fare.fromLocation.toLowerCase().contains(query) ||
              (fare.toLocation ?? '').toLowerCase().contains(query));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    _language = context.watch<ThemeProvider>().language;
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final records = _filteredRecords;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppTranslations.getText('history_records', _language)),
        actions: [
          PopupMenuButton<String>(
            tooltip: AppTranslations.getText('backup_restore', _language),
            onSelected: (value) =>
                value == 'backup' ? _backupDatabase() : _restoreDatabase(),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'backup',
                child: Text(AppTranslations.getText('backup_data', _language)),
              ),
              PopupMenuItem(
                value: 'restore',
                child: Text(AppTranslations.getText('restore_data', _language)),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: AppTranslations.getText('search', _language),
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _search = value),
            ),
          ),
          Expanded(
            child: records.isEmpty
                ? Center(
                    child: Text(
                      AppTranslations.getText('no_items_found', _language),
                    ),
                  )
                : ListView.builder(
                    itemCount: records.length,
                    itemBuilder: (context, index) =>
                        _buildRecordCard(records[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordCard(_HistoryRecord record) {
    final date = DateTime.tryParse(record.date);
    final dateLabel = date == null
        ? record.date
        : AppTranslations.localizeDigits(
            DateFormat('yMMMd').format(date),
            _language,
          );
    final timeLabel = record.dateTime == null
        ? ''
        : DateTime.tryParse(record.dateTime!) == null
            ? ''
            : ' • ${AppTranslations.localizeDigits(DateFormat('jm').format(DateTime.tryParse(record.dateTime!)!), _language)}';
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        leading: const Icon(Icons.history, color: Colors.green),
        title: Text('$dateLabel$timeLabel'),
        subtitle: Text(
          '${record.items.length} ${AppTranslations.getText('items', _language)}'
          ' • ${record.fares.length} ${AppTranslations.getText('fare', _language)}',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '৳${_amount(record.grandTotal)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              '${AppTranslations.getText('items_total', _language)} '
              '৳${_amount(record.itemTotal)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        onTap: () => _showRecordDetails(record),
      ),
    );
  }

  Future<void> _showRecordDetails(_HistoryRecord record) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(record.date),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${AppTranslations.getText('items_total', _language)}: '
              '৳${_amount(record.itemTotal)}',
            ),
            Text(
              '${AppTranslations.getText('fare_total', _language)}: '
              '৳${_amount(record.fareTotal)}',
            ),
            Text(
              '${AppTranslations.getText('grand_total', _language)}: '
              '৳${_amount(record.grandTotal)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const Divider(),
            ...record.items.map((item) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.getName(_language)),
                  subtitle: Text(_itemLine(item)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: AppTranslations.getText('edit', _language),
                        icon: const Icon(Icons.edit),
                        onPressed: () async {
                          Navigator.of(dialogContext).pop();
                          await _editItem(item);
                        },
                      ),
                      IconButton(
                        tooltip: AppTranslations.getText('delete', _language),
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () async {
                          Navigator.of(dialogContext).pop();
                          await _deleteHistoryItem(item);
                        },
                      ),
                    ],
                  ),
                )),
            ...record.fares.map((fare) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.directions_bus),
                  title: Text(AppTranslations.getText(
                    fare.vehicleType,
                    _language,
                  )),
                  subtitle: Text(
                    '${fare.fromLocation}'
                    '${fare.toLocation == null ? '' : ' → ${fare.toLocation}'}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: AppTranslations.getText('edit', _language),
                        icon: const Icon(Icons.edit),
                        onPressed: () async {
                          Navigator.of(dialogContext).pop();
                          await _editFare(fare);
                        },
                      ),
                      IconButton(
                        tooltip: AppTranslations.getText('delete', _language),
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () async {
                          Navigator.of(dialogContext).pop();
                          await _deleteHistoryFare(fare);
                        },
                      ),
                    ],
                  ),
                )),
          ],
        ),
        actions: [
          if (record.isCompleted)
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _showCompletionMessage(record);
              },
              child: Text(
                AppTranslations.getText('shopping_complete', _language),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppTranslations.getText('close', _language)),
          ),
        ],
      ),
    );
  }

  String _itemLine(ListItemModel item) {
    return item.getPriceLine(_language);
  }

  Future<void> _editItem(ListItemModel item) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => ItemPurchaseDialog(item: item, language: _language),
    );
    if (result == null || item.id == null) return;
    final updated = item.copyWith(
      actualPrice: result['price'] as double,
      actualPriceUnit: result['priceUnit'] as String,
      actualQty: result['quantity'] as double,
      actualUnit: result['quantityUnit'] as String,
      isBought: true,
    );
    await _db.updateListItem(updated);
    final list =
        item.listId == null ? null : await _db.getBazarList(item.listId!);
    final listDate = list?.date ?? '';
    final purchaseDate = listDate.length >= 10
        ? listDate.substring(0, 10)
        : DateFormat('yyyy-MM-dd').format(DateTime.now());
    await _db.savePriceHistoryForListItem(
      PriceHistoryModel(
        itemNameEn: updated.itemNameEn,
        itemNameBn: updated.itemNameBn,
        unit: updated.effectiveActualPriceUnit,
        pricePerUnit: updated.actualPrice,
        pricePerBaseUnit: UnitConverter.getPricePerBaseUnit(
          updated.actualPrice,
          updated.effectiveActualPriceUnit,
        ),
        purchaseDate: purchaseDate,
        listItemId: item.id,
      ),
      item.id!,
    );
    await _load();
  }

  void _showCompletionMessage(_HistoryRecord record) {
    final total = AppTranslations.localizeDigits(
      record.grandTotal.toStringAsFixed(2),
      _language,
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 3),
          dismissDirection: DismissDirection.horizontal,
          content: InkWell(
            onTap: () => ScaffoldMessenger.of(context).hideCurrentSnackBar(),
            child: Text(
              '${AppTranslations.getText('shopping_complete', _language)} '
              '${AppTranslations.getText('total_spent', _language)} ৳$total',
            ),
          ),
        ),
      );
  }

  Future<void> _editFare(FareModel fare) async {
    final updated = await showDialog<FareModel>(
      context: context,
      builder: (_) => FareEditorDialog(language: _language, fare: fare),
    );
    if (updated == null) return;
    await _db.updateFare(updated);
    await _load();
  }

  Future<void> _deleteHistoryItem(ListItemModel item) async {
    if (item.id == null) return;
    await _db.deleteListItem(item.id!);
    await _load();
  }

  Future<void> _deleteHistoryFare(FareModel fare) async {
    if (fare.id == null) return;
    await _db.deleteFare(fare.id!);
    await _load();
  }
}

class _HistoryRecord {
  final String date;
  final String? dateTime;
  final List<ListItemModel> items;
  final List<FareModel> fares;
  final bool isCompleted;

  const _HistoryRecord({
    required this.date,
    this.dateTime,
    required this.items,
    required this.fares,
    this.isCompleted = false,
  });

  double get itemTotal =>
      items.fold(0, (total, item) => total + item.displayTotal);
  double get fareTotal => fares.fold(0, (total, fare) => total + fare.amount);
  double get grandTotal => itemTotal + fareTotal;
}

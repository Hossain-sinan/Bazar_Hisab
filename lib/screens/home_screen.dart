import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bazar_hisab/models/item_model.dart';
import 'package:bazar_hisab/models/bazar_list_model.dart';
import 'package:bazar_hisab/models/list_item_model.dart';
import 'package:bazar_hisab/services/database_service.dart';
import 'package:bazar_hisab/providers/theme_provider.dart';
import 'package:bazar_hisab/utils/app_translations.dart';
import 'package:intl/intl.dart';
import 'package:bazar_hisab/services/notification_service.dart';
import 'package:bazar_hisab/models/price_history_model.dart';
import 'package:bazar_hisab/services/unit_converter.dart';

extension DoubleFormatting on double {
  String toStringAsPercentage(int decimalPlaces) {
    return '${(this * 100).toStringAsFixed(decimalPlaces)}%';
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late DatabaseService _db;
  late ThemeProvider _theme;
  String _language = 'en';

  // Current shopping list state
  BazarListModel? _currentList;
  List<ListItemModel> _listItems = [];
  int _boughtCount = 0;
  int _totalPlanned = 0;
  double _estimatedTotal = 0.0;
  double _actualTotal = 0.0;
  double _itemsTotal = 0.0;
  double _fareTotal = 0.0;
  bool _isLoading = true;
  bool _addDialogOpen = false;
  bool _completionShown = false;
  bool _completionSaving = false;
  bool _initializingList = true;
  final Set<int> _mutatingItemIds = {};
  final Set<int> _purchaseDialogs = {};

  // Search & filtering
  String _searchQuery = '';
  bool _showAll = true;

  late final NotificationService _notificationService;

  @override
  void initState() {
    super.initState();
    _db = DatabaseService();
    _db.dataRevision.addListener(_refreshShopData);
    _theme = Provider.of<ThemeProvider>(context, listen: false);
    _notificationService = NotificationService();
    _init();
  }

  @override
  void dispose() {
    _db.dataRevision.removeListener(_refreshShopData);
    super.dispose();
  }

  Future<void> _refreshShopData() async {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final fares = await _db.getFares(date: today);
    final record = await _db.ensureDailyRecord();
    final items = await _db.getListItems(record.id!);
    final estimated = items.fold<double>(
      0.0,
      (sum, item) => sum + item.estimatedTotal,
    );
    final actual = items.fold<double>(
      0.0,
      (sum, item) => sum + item.actualTotal,
    );
    final display = items.fold<double>(
      0.0,
      (sum, item) =>
          sum + (item.isBought && !item.isSkipped ? item.actualTotal : 0.0),
    );
    if (!mounted) return;
    setState(() {
      _currentList = record;
      _listItems = items;
      _estimatedTotal = estimated;
      _actualTotal = actual;
      _itemsTotal = display;
      _boughtCount = items.where((item) => item.isBought).length;
      _totalPlanned = items.length;
      _fareTotal = fares.fold(0.0, (sum, fare) => sum + fare.amount);
    });
  }

  Future<void> _init() async {
    _language = await _theme.getSetting('language') ?? 'en';
    if (!mounted) return;
    await _notificationService.init(context: context);

    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    _currentList = await _db.ensureDailyRecord();

    _listItems = await _db.getListItems(_currentList!.id!);
    final fares = await _db.getFares(date: today);
    _fareTotal = fares.fold(0.0, (sum, fare) => sum + fare.amount);
    if (!mounted) return;
    setState(() => _isLoading = false);
    await _recalculateTotals();
    _initializingList = false;
  }

  Future<void> _recalculateTotals() async {
    final estimated = _listItems.fold<double>(
      0,
      (sum, item) => sum + item.estimatedTotal,
    );
    final actual = _listItems.fold<double>(
      0,
      (sum, item) => sum + item.actualTotal,
    );
    final items = _listItems.fold<double>(
      0,
      (sum, item) =>
          sum + (item.isBought && !item.isSkipped ? item.actualTotal : 0.0),
    );
    final bought = _listItems.where((item) => item.isBought).length;

    if (!mounted) return;
    setState(() {
      _estimatedTotal = estimated;
      _actualTotal = actual;
      _itemsTotal = items;
      _boughtCount = bought;
      _totalPlanned = _listItems.length;
    });

    final complete = bought == _listItems.length && _listItems.isNotEmpty;
    if (complete && !_completionShown) {
      _completionShown = true;
      if (!_initializingList) {
        await _refreshShopData();
        _showCompletionMessage();
      }
    } else if (!complete) {
      _completionShown = false;
    }

    final currentList = _currentList;
    if (currentList?.id != null) {
      await _db.updateBazarList(currentList!.copyWith(
        totalEstimated: estimated,
        totalActual: actual,
      ));
    }
  }

  // ========== SEARCH & FILTER ==========

  List<ListItemModel> _filterItems() {
    if (_searchQuery.isEmpty && _showAll) {
      return _listItems;
    }
    return _listItems.where((item) {
      final nameMatch = item.itemNameEn
              .toLowerCase()
              .contains(_searchQuery.toLowerCase()) ||
          item.itemNameBn.toLowerCase().contains(_searchQuery.toLowerCase());
      final categoryMatch =
          _showAll || item.category == 'Grocery'; // simplified
      return nameMatch && categoryMatch;
    }).toList();
  }

  // ========== ACTIONS ==========

  Future<void> _addItemFromTemplate(ItemModel template) async {
    // Check if item already exists in list
    final exists = _listItems.any((item) => item.itemNameEn == template.nameEn);

    if (exists) {
      // Show a snackbar or just return
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${template.nameEn} is already in the list')),
      );
      return;
    }

    final newItem = ListItemModel(
      itemNameEn: template.nameEn,
      itemNameBn: template.nameBn,
      category: template.category,
      iconName: template.iconName,
      unit: template.defaultUnit,
      plannedQty: 1.0,
      estimatedPrice: template.defaultPrice,
    );

    final id = await _db.insertListItem(newItem, _currentList!.id!);
    final updatedItem = newItem.copyWith(id: id);

    setState(() => _listItems.add(updatedItem));
    await _recalculateTotals();
  }

  Future<void> _removeItem(int itemId) async {
    final itemIndex = _listItems.indexWhere((item) => item.id == itemId);
    if (itemIndex != -1 && _mutatingItemIds.add(itemId)) {
      try {
        final item = _listItems[itemIndex];
        await _db.deleteListItem(itemId);
        if (!mounted) return;
        setState(() => _listItems.removeWhere((entry) => entry.id == itemId));
        await _recalculateTotals();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '${item.getName(_language)} ${AppTranslations.getText('deleted', _language)}'),
            action: SnackBarAction(
              label: AppTranslations.getText('undo', _language),
              onPressed: () async {
                final id = await _db.insertListItem(
                  item.copyWith(id: null),
                  item.listId ?? _currentList!.id!,
                );
                final restored = item.copyWith(id: id);
                if (restored.isBought) {
                  await _db.savePriceHistoryForListItem(
                    PriceHistoryModel(
                      itemNameEn: restored.itemNameEn,
                      itemNameBn: restored.itemNameBn,
                      unit: restored.effectiveActualPriceUnit,
                      pricePerUnit: restored.actualPrice,
                      pricePerBaseUnit: UnitConverter.getPricePerBaseUnit(
                        restored.actualPrice,
                        restored.effectiveActualPriceUnit,
                      ),
                      purchaseDate:
                          DateFormat('yyyy-MM-dd').format(DateTime.now()),
                      listItemId: id,
                    ),
                    id,
                  );
                }
                if (!mounted) return;
                setState(() {
                  final restored = item.copyWith(id: id);
                  _listItems.insert(
                    itemIndex.clamp(0, _listItems.length).toInt(),
                    restored,
                  );
                });
                await _recalculateTotals();
              },
            ),
          ),
        );
      } finally {
        _mutatingItemIds.remove(itemId);
      }
    }
  }

  Future<void> _enterActualPrice(
    int itemId,
    double price,
    String priceUnit,
    double qty,
    String quantityUnit,
  ) async {
    final itemIndex = _listItems.indexWhere((item) => item.id == itemId);
    if (itemIndex == -1 || !_mutatingItemIds.add(itemId)) return;
    try {
      final item = _listItems[itemIndex].copyWith(
        actualPrice: price,
        actualPriceUnit: priceUnit,
        actualQty: qty,
        actualUnit: quantityUnit,
        isBought: true,
      );
      await _db.updateListItem(item);
      await _db.savePriceHistoryForListItem(
          PriceHistoryModel(
            itemNameEn: item.itemNameEn,
            itemNameBn: item.itemNameBn,
            unit: priceUnit,
            pricePerUnit: price,
            pricePerBaseUnit:
                UnitConverter.getPricePerBaseUnit(price, priceUnit),
            purchaseDate: DateFormat('yyyy-MM-dd').format(DateTime.now()),
            listItemId: itemId,
          ),
          itemId);
      if (!mounted) return;
      final currentIndex =
          _listItems.indexWhere((candidate) => candidate.id == itemId);
      if (currentIndex < 0) return;
      setState(() => _listItems[currentIndex] = item);
      await _recalculateTotals();
      if (!mounted) return;
      await _notificationService.checkBudgetAlerts(
        context: context,
        language: _language,
      );
    } finally {
      _mutatingItemIds.remove(itemId);
    }
  }

  Future<void> _addUnplannedItem() async {
    if (_addDialogOpen || _isLoading || _currentList?.id == null) return;
    _addDialogOpen = true;
    try {
      // Show a bottom sheet to add custom item
      final result = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => AddUnplannedItemDialog(
          language: _language,
        ),
      );

      if (result != null &&
          result['success'] == true &&
          _currentList?.id != null) {
        if (_currentList!.status == 'completed') {
          _currentList = _currentList!.copyWith(status: 'draft');
          await _db.updateBazarList(_currentList!);
        }
        final newItem = ListItemModel(
          itemNameEn: result['itemName'] as String,
          itemNameBn: result['itemNameBn'] as String,
          category: result['category'] as String,
          iconName: result['icon'] as String,
          unit: result['unit'] as String,
          estimatedPriceUnit: result['priceUnit'] as String,
          plannedQty: (result['qty'] as num?)?.toDouble() ?? 1.0,
          estimatedPrice: (result['price'] as num?)?.toDouble() ?? 0.0,
        );

        final id = await _db.insertListItem(newItem, _currentList!.id!);
        final updatedItem = newItem.copyWith(id: id);

        if (!mounted) return;
        setState(() => _listItems.add(updatedItem));
        await _recalculateTotals();

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${updatedItem.itemNameEn} added to list')),
        );
      }
    } finally {
      _addDialogOpen = false;
    }
  }

  void _saveAsDraft() async {
    await _db.updateBazarList(_currentList!.copyWith(status: 'draft'));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Saved as Draft')),
    );
  }

  Future<void> _completeShopping() async {
    final list = _currentList;
    if (list == null || _completionSaving) return;
    _completionSaving = true;
    try {
      await _refreshShopData();
      final completed = list.copyWith(
        status: 'completed',
        totalActual: _actualTotal,
        totalEstimated: _estimatedTotal,
      );
      await _db.updateBazarList(completed);
      if (!mounted) return;
      _currentList = completed;
      _completionShown = true;
      _showCompletionMessage();
    } finally {
      _completionSaving = false;
    }
  }

  void _showCompletionMessage() {
    if (!mounted) return;
    final total = AppTranslations.localizeDigits(
      (_itemsTotal + _fareTotal).toStringAsFixed(2),
      _language,
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 3),
          dismissDirection: DismissDirection.horizontal,
          behavior: SnackBarBehavior.floating,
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

  Future<void> _carryOverUnbought() async {
    // Create new list with unbought items carried over
    final unbought =
        _listItems.where((item) => !item.isBought && !item.isSkipped).toList();

    if (unbought.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No unbought items to carry over')),
      );
      return;
    }

    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final newList = BazarListModel(
      title: AppTranslations.getText('plan_bazar', _language),
      date: today,
      isTemplate: false,
      status: 'draft',
    );
    final id = await _db.insertBazarList(newList);

    for (var item in unbought) {
      final newItem = item.copyWith(
        id: null,
        listId: id,
        actualQty: 0.0,
        actualPrice: 0.0,
        isBought: false,
        isSkipped: false,
      );
      await _db.insertListItem(newItem, id);
    }

    setState(() {
      _currentList = newList.copyWith(id: id);
      _listItems = unbought.map((item) => item.copyWith(listId: id)).toList();
    });
    await _recalculateTotals();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text('${unbought.length} items carried over to new list')),
    );
  }

  // ========== UI BUILD ==========

  @override
  Widget build(BuildContext context) {
    _language = context.watch<ThemeProvider>().language;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          AppTranslations.getText('todays_bazar', _language),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon:
                Icon(_language == 'bn' ? Icons.label_outline : Icons.language),
            tooltip:
                _language == 'bn' ? 'Switch to English' : 'Switch to Bangla',
            onPressed: () async {
              final newLang = _language == 'bn' ? 'en' : 'bn';
              await _theme.setSetting('language', newLang);
              setState(() {
                _language = newLang;
              });
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildStickyTotalBar(),
                  const SizedBox(height: 16),
                  _buildEstimatedTotal(),
                  const SizedBox(height: 16),
                  _buildProgressInfo(),
                  const SizedBox(height: 24),
                  _buildSearchBar(),
                  const SizedBox(height: 16),
                  _buildCategoryTabs(),
                  const SizedBox(height: 16),
                  _buildListItems(),
                  const SizedBox(height: 24),
                ],
              ),
            ),
      floatingActionButton: _buildFab(),
    );
  }

  Widget _buildStickyTotalBar() {
    String amount(double value) =>
        '৳${AppTranslations.localizeDigits(value.toStringAsFixed(2), _language)}';

    return Card(
      elevation: 4,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            _totalRow(AppTranslations.getText('items_total', _language),
                amount(_itemsTotal)),
            _totalRow(AppTranslations.getText('fare_total', _language),
                amount(_fareTotal)),
            const Divider(height: 16),
            _totalRow(
              AppTranslations.getText('grand_total', _language),
              amount(_itemsTotal + _fareTotal),
              bold: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _totalRow(String label, String amount, {bool bold = false}) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      fontSize: bold ? 18 : 14,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label, style: style), Text(amount, style: style)],
      ),
    );
  }

  Widget _buildEstimatedTotal() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              AppTranslations.getText('progress', _language),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
            Text(
              '${AppTranslations.localizeDigits('$_boughtCount', _language)} '
              '${AppTranslations.getText('of', _language)} '
              '${AppTranslations.localizeDigits('$_totalPlanned', _language)} '
              '${AppTranslations.getText('bought', _language)}',
              style: TextStyle(
                color: Colors.green[700],
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressInfo() {
    final percentBought =
        _totalPlanned > 0 ? _boughtCount / _totalPlanned : 0.0;
    final complete = percentBought >= 1;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Row(
          children: [
            Expanded(
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: percentBought),
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeInOut,
                builder: (context, progress, _) {
                  final color = _progressColor(progress);
                  final percentage = AppTranslations.localizeDigits(
                    '${(progress * 100).round()}%',
                    _language,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 450),
                            transitionBuilder: (child, animation) =>
                                ScaleTransition(scale: animation, child: child),
                            child: Icon(
                              complete ? Icons.check_circle : Icons.trending_up,
                              key: ValueKey<bool>(complete),
                              size: 20,
                              color: color,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$percentage ${AppTranslations.getText('completed', _language)}',
                            style: TextStyle(
                              fontSize: 14,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 9,
                        borderRadius: BorderRadius.circular(8),
                        color: color,
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _progressColor(double progress) {
    const stops = <double>[0, .25, .26, .50, .51, .73, .75, .99, 1];
    const colors = <Color>[
      Color(0xFFD32F2F),
      Color(0xFFD32F2F),
      Color(0xFFEF6C00),
      Color(0xFFEF6C00),
      Color(0xFFFFB300),
      Color(0xFFFFB300),
      Color(0xFF8BC34A),
      Color(0xFF8BC34A),
      Color(0xFF1B5E20),
    ];
    for (var index = 0; index < stops.length - 1; index++) {
      if (progress <= stops[index + 1]) {
        final interval =
            (progress - stops[index]) / (stops[index + 1] - stops[index]);
        return Color.lerp(colors[index], colors[index + 1], interval)!;
      }
    }
    return colors.last;
  }

  Widget _buildSearchBar() {
    return TextField(
      decoration: InputDecoration(
        hintText: AppTranslations.getText('search_items', _language),
        prefixIcon: const Icon(Icons.search),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        filled: true,
        fillColor: Colors.grey[100],
      ),
      onChanged: (query) {
        setState(() {
          _searchQuery = query;
        });
      },
    );
  }

  Widget _buildCategoryTabs() {
    final categories = ['Grocery', 'Sanitary', 'Household', 'All'];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: categories.map((cat) => _buildCategoryTab(cat)).toList(),
      ),
    );
  }

  Widget _buildCategoryTab(String cat) {
    final isSelected = cat == 'All' ||
        (_showAll && cat != 'All') ||
        (!_showAll && cat == 'Grocery');

    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: FilterChip(
        label: Text(AppTranslations.getText(cat.toLowerCase(), _language),
            style: TextStyle(
              color: isSelected ? Colors.green : Colors.grey[700],
            )),
        selected: isSelected,
        onSelected: (selected) {
          setState(() {
            _showAll = cat == 'All' || cat == 'Grocery';
            _searchQuery = '';
          });
        },
        checkmarkColor: Colors.green,
        backgroundColor: isSelected ? Colors.green[100] : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
    );
  }

  Widget _buildListItems() {
    final filtered = _filterItems();

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          AppTranslations.getText('no_items_found', _language),
          style: TextStyle(color: Colors.grey[500]),
        ),
      );
    }

    return Column(
      children: filtered.map((item) => _buildListItem(item)).toList(),
    );
  }

  Widget _buildListItem(ListItemModel item) {
    final isBought = item.isBought;
    final price = isBought ? item.actualPrice : item.estimatedPrice;
    final quantity = isBought ? item.actualQty : item.plannedQty;
    final hasPrice = price > 0 && quantity > 0;
    final lineText = item.getPriceLine(_language);

    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: Colors.red,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (_) => _removeItem(item.id!),
      child: Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Row(
            children: [
              Checkbox(
                value: isBought,
                activeColor: Colors.green,
                onChanged: (value) {
                  if (value == true) {
                    _showPriceEntryDialog(item);
                  } else {
                    _markNotBought(item);
                  }
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.getName(_language),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            isBought ? FontWeight.normal : FontWeight.bold,
                        decoration:
                            isBought ? TextDecoration.lineThrough : null,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      lineText,
                      style: TextStyle(
                        fontSize: 12,
                        color: hasPrice ? Colors.grey[700] : Colors.orange[800],
                      ),
                    ),
                  ],
                ),
              ),
              if (!isBought)
                TextButton(
                  onPressed: () => _showPriceEntryDialog(item),
                  child:
                      Text(AppTranslations.getText('mark_bought', _language)),
                )
              else
                IconButton(
                  tooltip: AppTranslations.getText('edit', _language),
                  icon: Icon(Icons.edit, color: Colors.orange[300]),
                  onPressed: () => _editBoughtItem(item),
                ),
              IconButton(
                tooltip: AppTranslations.getText('delete', _language),
                icon: Icon(Icons.delete, color: Colors.red[300]),
                onPressed: () => _removeItem(item.id!),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _markNotBought(ListItemModel item) async {
    final id = item.id;
    if (id == null || !_mutatingItemIds.add(id)) return;
    try {
      final updated = item.copyWith(isBought: false);
      await _db.updateListItem(updated);
      await _db.deletePriceHistoryForListItem(id);
      if (!mounted) return;
      final index = _listItems.indexWhere((candidate) => candidate.id == id);
      if (index < 0) return;
      setState(() => _listItems[index] = updated);
      await _recalculateTotals();
    } finally {
      _mutatingItemIds.remove(id);
    }
  }

  Widget _buildFab() {
    // Determine FAB based on shopping state
    if (_boughtCount >= _totalPlanned && _totalPlanned > 0) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'add-item-after-completion',
            onPressed: _addUnplannedItem,
            tooltip: AppTranslations.getText('add_custom_item', _language),
            child: const Icon(Icons.add),
          ),
          const SizedBox(height: 8),
          FloatingActionButton.extended(
            heroTag: 'complete-shopping',
            onPressed: _completeShopping,
            label: Text(AppTranslations.getText('save_final', _language)),
            icon: const Icon(Icons.check_circle),
          ),
        ],
      );
    } else {
      // Shopping in progress - show add item or continue
      return FloatingActionButton(
        onPressed: _addUnplannedItem,
        tooltip: AppTranslations.getText('add_custom_item', _language),
        child: const Icon(Icons.add),
      );
    }
  }

  // ========== DIALOGS ==========

  Future<void> _showPriceEntryDialog(ListItemModel item) async {
    final itemId = item.id;
    if (itemId == null || !_purchaseDialogs.add(itemId)) return;
    try {
      final result = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => ItemPurchaseDialog(item: item, language: _language),
      );
      if (result == null || item.id == null) return;
      await _enterActualPrice(
        itemId,
        result['price'] as double,
        result['priceUnit'] as String,
        result['quantity'] as double,
        result['quantityUnit'] as String,
      );
    } finally {
      _purchaseDialogs.remove(itemId);
    }
  }

  Future<void> _editBoughtItem(ListItemModel item) async {
    await _showPriceEntryDialog(item);
  }
}

class ItemPurchaseDialog extends StatefulWidget {
  final ListItemModel item;
  final String language;

  const ItemPurchaseDialog({
    super.key,
    required this.item,
    required this.language,
  });

  @override
  State<ItemPurchaseDialog> createState() => _ItemPurchaseDialogState();
}

class _ItemPurchaseDialogState extends State<ItemPurchaseDialog> {
  static const double _maxInput = 1000000000000;

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _priceController;
  late final TextEditingController _quantityController;
  late String _priceUnit;
  late String _quantityUnit;

  List<String> get _units => UnitConverter.getUnitsForFamily(
      UnitConverter.getFamily(widget.item.unit));

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _priceController = TextEditingController(
      text: (item.actualPrice > 0 ? item.actualPrice : item.estimatedPrice)
          .toString(),
    );
    _quantityController = TextEditingController(
      text: (item.actualQty > 0 ? item.actualQty : item.plannedQty).toString(),
    );
    final defaultPriceUnit = item.isBought
        ? item.effectiveActualPriceUnit
        : item.effectiveEstimatedPriceUnit;
    _priceUnit =
        _units.contains(defaultPriceUnit) ? defaultPriceUnit : item.unit;
    _quantityUnit = item.isBought && _units.contains(item.effectiveActualUnit)
        ? item.effectiveActualUnit
        : item.unit;
  }

  @override
  void dispose() {
    _priceController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  double? _parse(String value) =>
      double.tryParse(AppTranslations.toEnglishDigits(value.trim()));

  String? _validateAmount(String? value, {required bool quantity}) {
    final amount = _parse(value ?? '');
    if (amount == null ||
        !amount.isFinite ||
        amount <= 0 ||
        amount > _maxInput) {
      return AppTranslations.getText(
        quantity ? 'invalid_quantity' : 'invalid_price',
        widget.language,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final units = _units.contains(_priceUnit) ? _units : [widget.item.unit];
    return AlertDialog(
      scrollable: true,
      title: Text(
        '${AppTranslations.getText('actual_price', widget.language)} '
        '${widget.item.getName(widget.language)}',
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('purchase-price'),
              controller: _priceController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText:
                    AppTranslations.getText('price_per_unit', widget.language),
                prefixText: '৳ ',
                border: const OutlineInputBorder(),
              ),
              validator: (value) => _validateAmount(value, quantity: false),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: const Key('purchase-price-unit'),
              initialValue: _priceUnit,
              decoration: InputDecoration(
                labelText:
                    AppTranslations.getText('price_unit', widget.language),
              ),
              items: units
                  .map((unit) =>
                      DropdownMenuItem(value: unit, child: Text(unit)))
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _priceUnit = value);
              },
            ),
            const SizedBox(height: 10),
            TextFormField(
              key: const Key('purchase-quantity'),
              controller: _quantityController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText:
                    AppTranslations.getText('quantity_bought', widget.language),
                border: const OutlineInputBorder(),
              ),
              validator: (value) => _validateAmount(value, quantity: true),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: const Key('purchase-quantity-unit'),
              initialValue: _quantityUnit,
              decoration: InputDecoration(
                labelText:
                    AppTranslations.getText('quantity_unit', widget.language),
              ),
              items: _units
                  .map((unit) =>
                      DropdownMenuItem(value: unit, child: Text(unit)))
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _quantityUnit = value);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppTranslations.getText('cancel', widget.language)),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop({
              'price': _parse(_priceController.text)!,
              'priceUnit': _priceUnit,
              'quantity': _parse(_quantityController.text)!,
              'quantityUnit': _quantityUnit,
            });
          },
          child: Text(AppTranslations.getText('save', widget.language)),
        ),
      ],
    );
  }
}

// Dialog for adding unplanned items
class AddUnplannedItemDialog extends StatefulWidget {
  final String language;

  const AddUnplannedItemDialog({super.key, required this.language});

  @override
  State<AddUnplannedItemDialog> createState() => _AddUnplannedItemDialogState();
}

class _AddUnplannedItemDialogState extends State<AddUnplannedItemDialog> {
  final _formKey = GlobalKey<FormState>();
  final _itemNameCtrl = TextEditingController();
  final _itemNameBnCtrl = TextEditingController();
  final _priceCtrl = TextEditingController(text: '0');
  final _qtyCtrl = TextEditingController(text: '1');
  String _selectedCategory = 'Grocery';
  String _selectedUnit = 'kg';
  String _selectedPriceUnit = 'kg';

  final List<String> _categories = ['Grocery', 'Sanitary', 'Household'];
  final List<String> _units = [
    'kg',
    'gm',
    'pao',
    'litre',
    'ml',
    'piece',
    'dozen',
    'hali'
  ];

  @override
  void dispose() {
    _itemNameCtrl.dispose();
    _itemNameBnCtrl.dispose();
    _priceCtrl.dispose();
    _qtyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(AppTranslations.getText('add_custom_item', widget.language)),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('custom-item-name-en'),
              controller: _itemNameCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Item Name (English)',
                border: OutlineInputBorder(),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter an item name'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('custom-item-name-bn'),
              controller: _itemNameBnCtrl,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Item Name (Bangla)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedCategory,
              decoration: const InputDecoration(
                labelText: 'Category',
                border: OutlineInputBorder(),
              ),
              items: _categories
                  .map((cat) => DropdownMenuItem(
                        value: cat,
                        child: Text(cat),
                      ))
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedCategory = val);
                }
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedUnit,
              decoration: const InputDecoration(
                labelText: 'Unit',
                border: OutlineInputBorder(),
              ),
              items: _units
                  .map((unit) => DropdownMenuItem(
                        value: unit,
                        child: Text(unit),
                      ))
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    final previousUnit = _selectedUnit;
                    _selectedUnit = val;
                    if (UnitConverter.getFamily(_selectedPriceUnit) !=
                        UnitConverter.getFamily(val)) {
                      _selectedPriceUnit = val;
                    } else if (_selectedPriceUnit == previousUnit) {
                      _selectedPriceUnit = val;
                    }
                  });
                }
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedPriceUnit,
              decoration: const InputDecoration(
                labelText: 'Price unit',
                border: OutlineInputBorder(),
              ),
              items: UnitConverter.getUnitsForFamily(
                UnitConverter.getFamily(_selectedUnit),
              )
                  .map((unit) =>
                      DropdownMenuItem(value: unit, child: Text(unit)))
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedPriceUnit = val);
                }
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('custom-item-price'),
              controller: _priceCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Expected Price per unit (৳)',
                prefixText: '৳ ',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final price = double.tryParse(value?.trim() ?? '');
                if (price == null || !price.isFinite || price < 0) {
                  return 'Enter a valid price';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('custom-item-quantity'),
              controller: _qtyCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Quantity',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final quantity = double.tryParse(value?.trim() ?? '');
                if (quantity == null || !quantity.isFinite || quantity <= 0) {
                  return 'Enter a quantity greater than zero';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppTranslations.getText('cancel', widget.language)),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;

            final itemName = _itemNameCtrl.text.trim();
            final itemNameBn = _itemNameBnCtrl.text.trim();
            Navigator.of(context).pop({
              'success': true,
              'itemName': itemName,
              'itemNameBn': itemNameBn.isEmpty ? itemName : itemNameBn,
              'category': _selectedCategory,
              'icon': 'shopping_bag',
              'unit': _selectedUnit,
              'priceUnit': _selectedPriceUnit,
              'qty': double.parse(_qtyCtrl.text.trim()),
              'price': double.parse(_priceCtrl.text.trim()),
            });
          },
          child: Text(AppTranslations.getText('save', widget.language)),
        ),
      ],
    );
  }
}

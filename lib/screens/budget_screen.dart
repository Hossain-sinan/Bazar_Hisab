import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bazar_hisab/models/budget_model.dart';
import 'package:bazar_hisab/services/database_service.dart';
import 'package:bazar_hisab/services/notification_service.dart';
import 'package:bazar_hisab/providers/theme_provider.dart';
import 'package:bazar_hisab/utils/app_translations.dart';

class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen>
    with WidgetsBindingObserver {
  final DatabaseService _db = DatabaseService();
  final NotificationService _notifications = NotificationService();
  String _language = 'en';
  int _weekStartDay = DateTime.saturday;
  List<BudgetModel> _budgets = [];
  Map<String, double> _spent = {};
  bool _loading = true;
  bool _notificationReady = false;
  bool _editorOpen = false;

  static const _weekdayKeys = {
    DateTime.saturday: 'saturday',
    DateTime.sunday: 'sunday',
    DateTime.monday: 'monday',
    DateTime.tuesday: 'tuesday',
    DateTime.wednesday: 'wednesday',
    DateTime.thursday: 'thursday',
    DateTime.friday: 'friday',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _db.dataRevision.addListener(_handleDataChange);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reloadBudgetData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _db.dataRevision.removeListener(_handleDataChange);
    super.dispose();
  }

  void _handleDataChange() {
    if (mounted) _reloadBudgetData();
  }

  Future<void> _reloadBudgetData() async {
    final budgets = await _db.getBudgets();
    if (!mounted) return;
    setState(() {
      _budgets = budgets.where((budget) => budget.isActive).toList();
    });
    await _refreshSpending();
    if (!mounted) return;
    await _notifications.checkBudgetAlerts(
      context: context,
      language: _language,
    );
  }

  DateTime _periodStart(String period, {DateTime? reference}) {
    final now = reference ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (period == 'monthly') return DateTime(now.year, now.month);
    final offset = (today.weekday - _weekStartDay + DateTime.daysPerWeek) %
        DateTime.daysPerWeek;
    return today.subtract(Duration(days: offset));
  }

  DateTime _periodEndExclusive(String period, DateTime start) =>
      period == 'weekly'
          ? start.add(const Duration(days: 7))
          : DateTime(start.year, start.month + 1);

  String _key(String period, String? category) => '$period|${category ?? ''}';

  Future<void> _load() async {
    final theme = ThemeProvider();
    final language = await theme.getSetting('language') ?? 'en';
    final savedWeekStart = await _db.getSetting('week_start_day');
    final weekStart = int.tryParse(savedWeekStart) ?? DateTime.saturday;
    final budgets = await _db.getBudgets();
    if (!mounted) return;
    if (!_notificationReady) {
      await _notifications.init(context: context, requestPermission: true);
      _notificationReady = true;
    }

    if (!mounted) return;
    setState(() {
      _language = language;
      _weekStartDay =
          _weekdayKeys.containsKey(weekStart) ? weekStart : DateTime.saturday;
      _budgets = budgets.where((budget) => budget.isActive).toList();
      _loading = false;
    });
    await _refreshSpending();
    if (!mounted) return;
    await _notifications.checkBudgetAlerts(
      context: context,
      language: _language,
    );
  }

  Future<void> _refreshSpending() async {
    final nextSpent = <String, double>{};
    for (final period in ['weekly', 'monthly']) {
      final start = _periodStart(period);
      nextSpent[_key(period, null)] = await _db.getSpendingBetween(
        start: start,
        endExclusive: _periodEndExclusive(period, start),
      );
    }
    for (final budget in _budgets.where((entry) => entry.category != null)) {
      final start = _periodStart(budget.period);
      nextSpent[_key(budget.period, budget.category)] =
          await _db.getSpendingBetween(
        start: start,
        endExclusive: _periodEndExclusive(budget.period, start),
        category: budget.category,
      );
    }
    if (!mounted) return;
    setState(() => _spent = nextSpent);
  }

  Future<void> _saveBudget({
    BudgetModel? existing,
    bool chooseCategory = false,
  }) async {
    if (_editorOpen) return;
    _editorOpen = true;
    try {
      final result = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => BudgetEditorDialog(
          language: _language,
          initialPeriod: existing?.period ?? 'weekly',
          initialCategory: existing?.category,
          initialAmount: existing?.amount ?? 0,
          allowPeriodChange: chooseCategory,
          allowCategoryChange: chooseCategory,
        ),
      );
      if (result == null) return;
      final period = result['period'] as String;
      final categoryValue = result['category'] as String;
      final category = categoryValue == 'Overall' ? null : categoryValue;
      final amount = result['amount'] as double;
      final start = _periodStart(period);
      final end =
          _periodEndExclusive(period, start).subtract(const Duration(days: 1));
      final budget = BudgetModel(
        id: existing?.id,
        period: period,
        category: category,
        amount: amount,
        startDate: start.toIso8601String(),
        endDate: end.toIso8601String(),
      );

      await _db.saveBudget(budget);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${AppTranslations.getText('budget_saved', _language)}: '
            '৳${_amount(amount)}',
          ),
        ),
      );
    } finally {
      _editorOpen = false;
    }
  }

  Future<void> _deleteBudget(BudgetModel budget) async {
    if (budget.id == null) return;
    await _db.deleteBudget(budget.id!);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(AppTranslations.getText('budget_cleared', _language))),
    );
  }

  Future<void> _changeWeekStart(int? day) async {
    if (day == null) return;
    await _db.setSetting('week_start_day', '$day');
    if (!mounted) return;
    setState(() => _weekStartDay = day);
    await _refreshSpending();
  }

  BudgetModel? _overallBudget(String period) {
    for (final budget in _budgets) {
      if (budget.period == period && budget.category == null) return budget;
    }
    return null;
  }

  String _amount(double amount) => AppTranslations.localizeDigits(
        amount.toStringAsFixed(2),
        _language,
      );

  @override
  Widget build(BuildContext context) {
    _language = context.watch<ThemeProvider>().language;
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final categoryBudgets =
        _budgets.where((budget) => budget.category != null).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(AppTranslations.getText('budget_management', _language)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: DropdownButtonFormField<int>(
                initialValue: _weekStartDay,
                decoration: InputDecoration(
                  labelText: AppTranslations.getText('week_starts', _language),
                  border: InputBorder.none,
                ),
                items: _weekdayKeys.entries
                    .map((entry) => DropdownMenuItem(
                          value: entry.key,
                          child: Text(
                            AppTranslations.getText(entry.value, _language),
                          ),
                        ))
                    .toList(),
                onChanged: _changeWeekStart,
              ),
            ),
          ),
          const SizedBox(height: 8),
          _buildOverallCard('weekly'),
          _buildOverallCard('monthly'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  AppTranslations.getText('category_budgets', _language),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                onPressed: () => _saveBudget(chooseCategory: true),
                icon: const Icon(Icons.add),
                label: Text(AppTranslations.getText('add', _language)),
              ),
            ],
          ),
          if (categoryBudgets.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(AppTranslations.getText('no_items_found', _language)),
            )
          else
            ...categoryBudgets.map(_buildCategoryBudgetCard),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _saveBudget(chooseCategory: true),
        icon: const Icon(Icons.add),
        label: Text(AppTranslations.getText('set_budget', _language)),
      ),
    );
  }

  Widget _buildOverallCard(String period) {
    final budget = _overallBudget(period);
    final amount = budget?.amount ?? 0;
    final spent = _spent[_key(period, null)] ?? 0;
    final rangeStart = _periodStart(period);
    final rangeEnd = _periodEndExclusive(period, rangeStart)
        .subtract(const Duration(days: 1));
    return _buildBudgetCard(
      period: period,
      category: null,
      budget: budget,
      amount: amount,
      spent: spent,
      subtitle: '${_date(rangeStart)} – ${_date(rangeEnd)}',
    );
  }

  Widget _buildCategoryBudgetCard(BudgetModel budget) {
    return _buildBudgetCard(
      period: budget.period,
      category: budget.category,
      budget: budget,
      amount: budget.amount,
      spent: _spent[_key(budget.period, budget.category)] ?? 0,
    );
  }

  String _date(DateTime date) =>
      AppTranslations.localizeDigits('${date.month}/${date.day}', _language);

  Widget _buildBudgetCard({
    required String period,
    required String? category,
    required BudgetModel? budget,
    required double amount,
    required double spent,
    String? subtitle,
  }) {
    final remaining = amount - spent;
    final fraction = amount > 0 ? (spent / amount).clamp(0.0, 1.0) : 0.0;
    final progressColor = fraction >= .8
        ? Colors.red
        : fraction >= .5
            ? Colors.amber
            : Colors.green;
    final now = DateTime.now();
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final averagePerDay = now.day > 0 ? spent / now.day : 0.0;
    final projectedMonthlySpend = averagePerDay * daysInMonth;
    final periodLabel = AppTranslations.getText(
      period == 'weekly' ? 'weekly_budget' : 'monthly_budget',
      _language,
    );
    final title = category == null
        ? periodLabel
        : '$periodLabel • ${AppTranslations.getText(category.toLowerCase(), _language)}';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: AppTranslations.getText(
                    budget == null ? 'set_budget' : 'edit',
                    _language,
                  ),
                  onPressed: () => _saveBudget(existing: budget),
                  icon: Icon(budget == null ? Icons.add : Icons.edit),
                ),
                if (budget != null)
                  IconButton(
                    tooltip: AppTranslations.getText('clear', _language),
                    onPressed: () => _deleteBudget(budget),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            if (subtitle != null) Text(subtitle),
            const SizedBox(height: 6),
            Text(
              '${AppTranslations.getText('budget_amount', _language)}: '
              '${amount > 0 ? '৳${_amount(amount)}' : '—'}',
            ),
            const SizedBox(height: 4),
            Text(
              '${AppTranslations.getText('spent', _language)}: ৳${_amount(spent)}',
            ),
            const SizedBox(height: 8),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: fraction),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeInOut,
              builder: (context, progress, _) => LinearProgressIndicator(
                value: progress,
                color: progress >= .8
                    ? Colors.red
                    : progress >= .5
                        ? Colors.amber
                        : Colors.green,
                minHeight: 8,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${AppTranslations.localizeDigits((fraction * 100).round().toString(), _language)}% '
              '${AppTranslations.getText('budget_used', _language)}',
            ),
            const SizedBox(height: 6),
            Text(
              amount <= 0
                  ? AppTranslations.getText('set_budget', _language)
                  : remaining >= 0
                      ? '${AppTranslations.getText('remaining', _language)}: '
                          '৳${_amount(remaining)}'
                      : '${AppTranslations.getText('over_budget', _language)}: '
                          '৳${_amount(-remaining)}',
              style: TextStyle(
                color: remaining < 0 ? Colors.red : progressColor,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (period == 'monthly' && amount > 0) ...[
              const SizedBox(height: 6),
              Text(
                AppTranslations.getText(
                  projectedMonthlySpend > amount
                      ? 'spending_pace_fast'
                      : 'spending_pace_ok',
                  _language,
                ),
                style: TextStyle(
                  color: projectedMonthlySpend > amount
                      ? Colors.orange[800]
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class BudgetEditorDialog extends StatefulWidget {
  final String language;
  final String initialPeriod;
  final String? initialCategory;
  final double initialAmount;
  final bool allowPeriodChange;
  final bool allowCategoryChange;

  const BudgetEditorDialog({
    super.key,
    required this.language,
    required this.initialPeriod,
    required this.initialCategory,
    required this.initialAmount,
    required this.allowPeriodChange,
    required this.allowCategoryChange,
  });

  @override
  State<BudgetEditorDialog> createState() => _BudgetEditorDialogState();
}

class _BudgetEditorDialogState extends State<BudgetEditorDialog> {
  static const double _maxAmount = 1000000000000;
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late String _period;
  late String _category;

  static const _categories = [
    'Overall',
    'Grocery',
    'Sanitary',
    'Household',
    'Fare',
  ];

  @override
  void initState() {
    super.initState();
    _period = widget.initialPeriod;
    _category = widget.initialCategory ?? 'Overall';
    _amountController = TextEditingController(
      text: widget.initialAmount > 0 ? widget.initialAmount.toString() : '',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  double? _parseAmount() => double.tryParse(
        AppTranslations.toEnglishDigits(_amountController.text.trim()),
      );

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    return AlertDialog(
      scrollable: true,
      title: Text(AppTranslations.getText(
        _period == 'weekly' ? 'weekly_budget' : 'monthly_budget',
        language,
      )),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.allowPeriodChange)
              DropdownButtonFormField<String>(
                initialValue: _period,
                decoration: InputDecoration(
                  labelText: AppTranslations.getText('period', language),
                ),
                items: ['weekly', 'monthly']
                    .map((period) => DropdownMenuItem(
                          value: period,
                          child: Text(AppTranslations.getText(
                            period == 'weekly'
                                ? 'weekly_budget'
                                : 'monthly_budget',
                            language,
                          )),
                        ))
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _period = value);
                },
              ),
            if (widget.allowCategoryChange)
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: InputDecoration(
                  labelText: AppTranslations.getText('category', language),
                ),
                items: _categories
                    .map((category) => DropdownMenuItem(
                          value: category,
                          child: Text(AppTranslations.getText(
                            category.toLowerCase(),
                            language,
                          )),
                        ))
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _category = value);
                },
              ),
            TextFormField(
              key: const Key('budget-amount'),
              controller: _amountController,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: false),
              decoration: InputDecoration(
                labelText: AppTranslations.getText('budget_amount', language),
                prefixText: '৳ ',
              ),
              validator: (value) {
                final amount = _parseAmount();
                if (amount == null ||
                    !amount.isFinite ||
                    amount <= 0 ||
                    amount > _maxAmount) {
                  return AppTranslations.getText('budget_invalid', language);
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
          child: Text(AppTranslations.getText('cancel', language)),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop({
              'amount': _parseAmount()!,
              'period': _period,
              'category': _category,
            });
          },
          child: Text(AppTranslations.getText('save', language)),
        ),
      ],
    );
  }
}

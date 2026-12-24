import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:bazar_hisab/models/fare_model.dart';
import 'package:bazar_hisab/services/database_service.dart';
import 'package:bazar_hisab/services/notification_service.dart';
import 'package:bazar_hisab/providers/theme_provider.dart';
import 'package:bazar_hisab/utils/app_translations.dart';

class FareScreen extends StatefulWidget {
  const FareScreen({super.key});

  @override
  State<FareScreen> createState() => _FareScreenState();
}

class _FareScreenState extends State<FareScreen> {
  final DatabaseService _db = DatabaseService();
  final NotificationService _notifications = NotificationService();
  String _language = 'en';
  List<FareModel> _fares = [];
  double _itemsTotal = 0;
  double _fareTotal = 0;
  bool _loading = true;
  bool _dialogOpen = false;
  final Set<int> _deletingFareIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final theme = ThemeProvider();
    final language = await theme.getSetting('language') ?? 'en';
    if (!mounted) return;
    await _notifications.init(context: context);
    final date = DateFormat('yyyy-MM-dd').format(DateTime.now());
    await _db.ensureDailyRecord();
    final fares = await _db.getFares(date: date);
    final itemsTotal = await _db.getDailyItemTotal(date);
    if (!mounted) return;
    setState(() {
      _language = language;
      _fares = fares;
      _itemsTotal = itemsTotal;
      _fareTotal = fares.fold(0, (sum, fare) => sum + fare.amount);
      _loading = false;
    });
    await _notifications.checkBudgetAlerts(
      context: context,
      language: _language,
    );
  }

  String _amount(double value) => AppTranslations.localizeDigits(
        value.toStringAsFixed(2),
        _language,
      );

  Future<void> _openFareEditor({FareModel? fare}) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    try {
      var result = await showDialog<FareModel>(
        context: context,
        builder: (_) => FareEditorDialog(
          language: _language,
          fare: fare,
        ),
      );
      if (result == null) return;

      if (fare == null) {
        final fareDate = DateTime.tryParse(result.fareDate);
        await _db.ensureDailyRecord(date: fareDate);
        final id = await _db.insertFare(result);
        result = result.copyWith(id: id);
      } else {
        await _db.updateFare(result);
      }

      if (!mounted) return;
      setState(() {
        final index = _fares.indexWhere((entry) => entry.id == result!.id);
        if (index == -1) {
          _fares.add(result!);
        } else {
          _fares[index] = result!;
        }
        _fares.sort((a, b) => b.fareDate.compareTo(a.fareDate));
        _fareTotal = _fares.fold(0, (sum, entry) => sum + entry.amount);
      });
      if (!mounted) return;
      await _notifications.checkBudgetAlerts(
        context: context,
        language: _language,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppTranslations.getText('fare_added', _language)),
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _deleteFare(FareModel fare) async {
    final fareId = fare.id;
    if (fareId == null || !_deletingFareIds.add(fareId)) return;
    final index = _fares.indexWhere((entry) => entry.id == fare.id);
    if (index < 0) {
      _deletingFareIds.remove(fareId);
      return;
    }
    try {
      await _db.deleteFare(fareId);
      if (!mounted) return;
      setState(() {
        _fares.removeWhere((entry) => entry.id == fareId);
        _fareTotal = _fares.fold(0, (sum, entry) => sum + entry.amount);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppTranslations.getText('fare_deleted', _language)),
          action: SnackBarAction(
            label: AppTranslations.getText('undo', _language),
            onPressed: () async {
              final id = await _db.insertFare(fare);
              if (!mounted) return;
              setState(() {
                _fares.insert(
                  index.clamp(0, _fares.length).toInt(),
                  fare.copyWith(id: id),
                );
                _fareTotal = _fares.fold(0, (sum, entry) => sum + entry.amount);
              });
            },
          ),
        ),
      );
    } finally {
      _deletingFareIds.remove(fareId);
    }
  }

  @override
  Widget build(BuildContext context) {
    _language = context.watch<ThemeProvider>().language;
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(AppTranslations.getText('vehicle_fare', _language)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _totalRow(
                    AppTranslations.getText('items_total', _language),
                    _amount(_itemsTotal),
                  ),
                  _totalRow(
                    AppTranslations.getText('fare_total', _language),
                    _amount(_fareTotal),
                  ),
                  const Divider(),
                  _totalRow(
                    AppTranslations.getText('grand_total', _language),
                    _amount(_itemsTotal + _fareTotal),
                    bold: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_fares.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  AppTranslations.getText('no_items_found', _language),
                ),
              ),
            )
          else
            ..._fares.map(_buildFareItem),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openFareEditor(),
        tooltip: AppTranslations.getText('add_fare', _language),
        icon: const Icon(Icons.add),
        label: Text(AppTranslations.getText('add_fare', _language)),
      ),
    );
  }

  Widget _totalRow(String label, String amount, {bool bold = false}) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      fontSize: bold ? 18 : 14,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text('৳$amount', style: style),
        ],
      ),
    );
  }

  Widget _buildFareItem(FareModel fare) {
    final time = DateTime.tryParse(fare.fareDate);
    final timeText = time == null
        ? ''
        : AppTranslations.localizeDigits(
            DateFormat('h:mm a').format(time),
            _language,
          );
    final location = fare.toLocation?.trim().isNotEmpty == true
        ? '${fare.fromLocation} → ${fare.toLocation}'
        : fare.fromLocation;

    return Dismissible(
      key: ValueKey(fare.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: Colors.red,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (_) => _deleteFare(fare),
      child: Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: Icon(_vehicleIcon(fare.vehicleType), color: Colors.green),
          title: Text(
            AppTranslations.getText(fare.vehicleType, _language),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text([
            location,
            if (fare.note?.trim().isNotEmpty == true) fare.note!,
            if (timeText.isNotEmpty) timeText,
          ].join(' • ')),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('৳${_amount(fare.amount)}'),
              IconButton(
                tooltip: AppTranslations.getText('edit', _language),
                icon: const Icon(Icons.edit),
                onPressed: () => _openFareEditor(fare: fare),
              ),
            ],
          ),
          onTap: () => _openFareEditor(fare: fare),
        ),
      ),
    );
  }

  IconData _vehicleIcon(String type) => switch (type) {
        'rickshaw' => Icons.pedal_bike,
        'cng' => Icons.electric_rickshaw,
        'bus' => Icons.directions_bus,
        'train' => Icons.train,
        'launch' => Icons.directions_boat,
        _ => Icons.directions_car,
      };
}

class FareEditorDialog extends StatefulWidget {
  final String language;
  final FareModel? fare;

  const FareEditorDialog({
    super.key,
    required this.language,
    this.fare,
  });

  @override
  State<FareEditorDialog> createState() => _FareEditorDialogState();
}

class _FareEditorDialogState extends State<FareEditorDialog> {
  static const double _maxAmount = 1000000000000;
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _fromController;
  late final TextEditingController _toController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late String _vehicleType;

  static const _vehicleTypes = [
    'rickshaw',
    'cng',
    'bus',
    'train',
    'launch',
    'other',
  ];

  @override
  void initState() {
    super.initState();
    final fare = widget.fare;
    _vehicleType = fare?.vehicleType ?? 'rickshaw';
    _fromController = TextEditingController(text: fare?.fromLocation ?? '');
    _toController = TextEditingController(text: fare?.toLocation ?? '');
    _amountController =
        TextEditingController(text: fare?.amount.toString() ?? '');
    _noteController = TextEditingController(text: fare?.note ?? '');
  }

  @override
  void dispose() {
    _fromController.dispose();
    _toController.dispose();
    _amountController.dispose();
    _noteController.dispose();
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
        widget.fare == null ? 'add_fare' : 'edit',
        language,
      )),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _vehicleType,
              decoration: InputDecoration(
                labelText: AppTranslations.getText('vehicle_type', language),
              ),
              items: _vehicleTypes
                  .map((type) => DropdownMenuItem(
                        value: type,
                        child: Text(AppTranslations.getText(type, language)),
                      ))
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _vehicleType = value);
              },
            ),
            const SizedBox(height: 10),
            TextFormField(
              key: const Key('fare-from'),
              controller: _fromController,
              decoration: InputDecoration(
                labelText: AppTranslations.getText('from_location', language),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? AppTranslations.getText('required_field', language)
                  : null,
            ),
            TextFormField(
              controller: _toController,
              decoration: InputDecoration(
                labelText:
                    '${AppTranslations.getText('to_location', language)} '
                    '(${AppTranslations.getText('optional', language)})',
              ),
            ),
            TextFormField(
              key: const Key('fare-amount'),
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: AppTranslations.getText('amount', language),
                prefixText: '৳ ',
              ),
              validator: (value) {
                final amount = _parseAmount();
                if (amount == null ||
                    !amount.isFinite ||
                    amount <= 0 ||
                    amount > _maxAmount) {
                  return AppTranslations.getText('fare_invalid', language);
                }
                return null;
              },
            ),
            TextFormField(
              controller: _noteController,
              decoration: InputDecoration(
                labelText: AppTranslations.getText('note', language),
              ),
              maxLines: 2,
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
            final now = DateTime.now().toIso8601String();
            final old = widget.fare;
            Navigator.of(context).pop(FareModel(
              id: old?.id,
              vehicleType: _vehicleType,
              fromLocation: _fromController.text.trim(),
              toLocation: _toController.text.trim().isEmpty
                  ? null
                  : _toController.text.trim(),
              amount: _parseAmount()!,
              note: _noteController.text.trim().isEmpty
                  ? null
                  : _noteController.text.trim(),
              fareDate: old?.fareDate ?? now,
              createdAt: old?.createdAt ?? now,
            ));
          },
          child: Text(AppTranslations.getText('save', language)),
        ),
      ],
    );
  }
}

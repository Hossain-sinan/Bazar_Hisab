import 'package:bazar_hisab/models/item_model.dart';
import 'package:bazar_hisab/models/bazar_list_model.dart';
import 'package:bazar_hisab/models/list_item_model.dart';
import 'package:bazar_hisab/models/price_history_model.dart';
import 'package:bazar_hisab/models/fare_model.dart';
import 'package:bazar_hisab/models/market_price_model.dart';

// Sample seed data for development and testing

// Sample items
final List<ListItemModel> sampleItems = List.of([
  ListItemModel(
    itemNameEn: 'Rice',
    itemNameBn: 'চাল',
    category: 'Grocery',
    unit: 'kg',
    iconName: 'food',
    plannedQty: 5.0,
    estimatedPrice: 80.0,
  ),
  ListItemModel(
    itemNameEn: 'Dal',
    itemNameBn: 'ডাল',
    category: 'Grocery',
    unit: 'kg',
    iconName: 'food',
    plannedQty: 2.0,
    estimatedPrice: 150.0,
  ),
  ListItemModel(
    itemNameEn: 'Onion',
    itemNameBn: 'পিয়া',
    category: 'Grocery',
    unit: 'kg',
    iconName: 'food',
    plannedQty: 3.0,
    estimatedPrice: 60.0,
  ),
]);

// Sample bazar lists
final List<BazarListModel> sampleLists = List.of([
  BazarListModel(
    title: 'Weekly Shopping',
    date: '2024-01-15',
    isTemplate: true,
    status: 'completed',
    items: [
      ListItemModel(
        itemNameEn: 'Rice',
        itemNameBn: 'চাল',
        category: 'Grocery',
        unit: 'kg',
        iconName: 'food',
        plannedQty: 5.0,
        estimatedPrice: 80.0,
        actualQty: 5.0,
        actualPrice: 78.0,
        isBought: true,
      ),
    ],
  ),
]);

// Sample price history
final List<PriceHistoryModel> samplePriceHistory = List.of([
  PriceHistoryModel(
    itemNameEn: 'Rice',
    itemNameBn: 'চাল',
    unit: 'kg',
    pricePerUnit: 80.0,
    pricePerBaseUnit: 80.0,
    purchaseDate: '2024-01-10',
  ),
  PriceHistoryModel(
    itemNameEn: 'Dal',
    itemNameBn: 'ডাল',
    unit: 'kg',
    pricePerUnit: 150.0,
    pricePerBaseUnit: 150.0,
    purchaseDate: '2024-01-08',
  ),
]);

// Sample fare data
final List<FareModel> sampleFares = List.of([
  FareModel(
    vehicleType: 'CNG',
    fromLocation: 'Dhaka',
    amount: 30.0,
    fareDate: '2024-01-12',
  ),
]);

// Sample market prices
final List<MarketPriceModel> sampleMarketPrices = List.of([
  MarketPriceModel(
    itemNameEn: 'Rice',
    itemNameBn: 'চাল',
    category: 'Grocery',
    unit: 'kg',
    marketPrice: 85.0,
    previousPrice: 90.0,
    advice: 'buy_now',
    reasonEn: 'Price is favorable',
    reasonBn: 'দাম সুষম',
    confidence: 'high',
    bestDayEn: 'Monday',
    bestDayBn: 'সোমবার',
    updatedAt: DateTime.now().toIso8601String(),
  ),
]);

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'alert_repository.dart';
import 'app_database.dart';
import 'receipt_repository.dart';
import 'shared_price_repository.dart';
import 'user_data_sync.dart';

/// One purchase price the user saved (manually or from a receipt).
class PriceEntry {
  final String id;
  final String item; // matches TrackedItem.name, e.g. "Milk 1L"
  final double price;
  final String store;
  final DateTime date;
  final String? receiptId; // the receipt it came from, if any

  const PriceEntry({
    required this.id,
    required this.item,
    required this.price,
    required this.store,
    required this.date,
    this.receiptId,
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'item': item,
    'price': price,
    'store': store,
    'date': date.toIso8601String(),
    'receipt_id': receiptId,
  };

  factory PriceEntry.fromMap(Map<String, Object?> map) => PriceEntry(
    id: map['id'] as String,
    item: map['item'] as String,
    price: (map['price'] as num).toDouble(),
    store: map['store'] as String,
    date: DateTime.parse(map['date'] as String),
    receiptId: map['receipt_id'] as String?,
  );
}

/// An item the user added themselves (not in the built-in list).
class CustomItem {
  final String id;
  final String name;
  final String? image;
  final DateTime createdAt;

  const CustomItem({
    required this.id,
    required this.name,
    this.image,
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'image': image,
    'created_at': createdAt.toIso8601String(),
  };

  factory CustomItem.fromMap(Map<String, Object?> map) => CustomItem(
    id: map['id'] as String,
    name: map['name'] as String,
    image: map['image'] as String?,
    createdAt: DateTime.parse(map['created_at'] as String),
  );
}

class PriceRepository extends ChangeNotifier {
  PriceRepository._() {
    UserDataSync.instance.addCollectionListener('entries', notifyListeners);
    UserDataSync.instance.addCollectionListener('items', notifyListeners);
  }
  static final PriceRepository instance = PriceRepository._();

  // Kept so older code (the Profile screen) keeps working.
  ValueNotifier<int> get receiptCount => ReceiptRepository.instance.count;
  Future<void> refreshReceiptCount() => ReceiptRepository.instance.load();

  /// Loads all entries (oldest first).
  Future<List<PriceEntry>> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('entries', orderBy: 'date ASC');
    return [for (final row in rows) PriceEntry.fromMap(row)];
  }

  /// Saves a price and returns any price alerts it triggered.
  Future<List<PriceAlert>> add(PriceEntry entry) async {
    final db = await AppDatabase.instance.database;
    await db.insert(
      'entries',
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    await UserDataSync.instance.upsert('entries', entry.toMap());
    _syncSharedPrices();
    notifyListeners();
    final triggered = await AlertRepository.instance.evaluate(
      item: entry.item,
      price: entry.price,
      store: entry.store,
      date: entry.date,
    );
    if (entry.receiptId != null) await ReceiptRepository.instance.load();
    return triggered;
  }

  Future<void> delete(String id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('entries', where: 'id = ?', whereArgs: [id]);
    await UserDataSync.instance.delete('entries', id);
    _syncSharedPrices();
    notifyListeners();
    await ReceiptRepository.instance.load();
  }

  void _syncSharedPrices() {
    unawaited(
      SharedPriceRepository.instance.syncAll().catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        debugPrint('Could not update shared purchase prices: $error');
      }),
    );
  }

  Future<List<CustomItem>> loadItems() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('items', orderBy: 'created_at ASC');
    return [for (final row in rows) CustomItem.fromMap(row)];
  }

  /// Adds an item, or returns the existing one with the same name.

  Future<CustomItem> addItem(String name, {String? image}) async {
    final clean = name.trim();

    if (clean.length < 2) {
      throw ArgumentError('Item name must contain at least 2 characters.');
    }

    try {
      debugPrint('ADD ITEM 1: Opening database');

      final db = await AppDatabase.instance.database;

      debugPrint('ADD ITEM 2: Database opened');
      await AppDatabase.instance.testItemsTable();
      final now = DateTime.now();

      final item = CustomItem(
        id: now.microsecondsSinceEpoch.toString(),
        name: clean,
        image: image,
        createdAt: now,
      );

      debugPrint('ADD ITEM 3: Inserting item');

      await db.insert(
        'items',
        item.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await UserDataSync.instance.upsert('items', item.toMap());
      notifyListeners();

      debugPrint('ADD ITEM 4: Insert completed');

      return item;
    } catch (e, stackTrace) {
      debugPrint('ADD ITEM ERROR: $e');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'app_database.dart';
import 'user_data_sync.dart';

class PriceAlert {
  final String id;
  final String item;
  final String? image;
  final double targetPrice;
  final DateTime createdAt;
  final DateTime? triggeredAt;
  final double? triggeredPrice;
  final String? triggeredStore;

  const PriceAlert({
    required this.id,
    required this.item,
    this.image,
    required this.targetPrice,
    required this.createdAt,
    this.triggeredAt,
    this.triggeredPrice,
    this.triggeredStore,
  });

  bool get isTriggered => triggeredAt != null;

  Map<String, Object?> toMap() => {
    'id': id,
    'item': item,
    'image': image,
    'target_price': targetPrice,
    'created_at': createdAt.toIso8601String(),
    'triggered_at': triggeredAt?.toIso8601String(),
    'triggered_price': triggeredPrice,
    'triggered_store': triggeredStore,
  };

  factory PriceAlert.fromMap(Map<String, Object?> m) => PriceAlert(
    id: m['id'] as String,
    item: m['item'] as String,
    image: m['image'] as String?,
    targetPrice: (m['target_price'] as num).toDouble(),
    createdAt: DateTime.parse(m['created_at'] as String),
    triggeredAt: m['triggered_at'] == null
        ? null
        : DateTime.parse(m['triggered_at'] as String),
    triggeredPrice: (m['triggered_price'] as num?)?.toDouble(),
    triggeredStore: m['triggered_store'] as String?,
  );
}

/// Price alerts. An alert triggers when a price you save for that item is at
/// or below your target. Screens listen to this object and update by themselves.
class AlertRepository extends ChangeNotifier {
  AlertRepository._() {
    UserDataSync.instance.addCollectionListener('alerts', () {
      unawaited(load());
    });
  }
  static final AlertRepository instance = AlertRepository._();

  List<PriceAlert> _alerts = const [];
  List<PriceAlert> get alerts => _alerts;

  /// Alerts that are still watching (not yet triggered).
  final ValueNotifier<int> activeCount = ValueNotifier<int>(0);

  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('alerts', orderBy: 'created_at DESC');
    _alerts = [for (final r in rows) PriceAlert.fromMap(r)];
    activeCount.value = _alerts.where((a) => !a.isTriggered).length;
    notifyListeners();
  }

  Future<void> create({
    required String item,
    String? image,
    required double target,
  }) async {
    final db = await AppDatabase.instance.database;
    final row = <String, Object?>{
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'item': item,
      'image': image,
      'target_price': target,
      'created_at': DateTime.now().toIso8601String(),
    };
    await db.insert('alerts', row);
    await UserDataSync.instance.upsert('alerts', row);
    await load();
  }

  Future<void> delete(String id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('alerts', where: 'id = ?', whereArgs: [id]);
    await UserDataSync.instance.delete('alerts', id);
    await load();
  }

  /// Starts watching again after an alert triggered.
  Future<void> rearm(String id) async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'alerts',
      {'triggered_at': null, 'triggered_price': null, 'triggered_store': null},
      where: 'id = ?',
      whereArgs: [id],
    );
    final rows = await db.query('alerts', where: 'id = ?', whereArgs: [id]);
    if (rows.isNotEmpty) {
      await UserDataSync.instance.upsert('alerts', rows.first);
    }
    await load();
  }

  /// Called for every saved price. Returns the alerts that just triggered.
  Future<List<PriceAlert>> evaluate({
    required String item,
    required double price,
    required String store,
    required DateTime date,
  }) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'alerts',
      where: 'triggered_at IS NULL AND LOWER(item) = LOWER(?) AND target_price >= ?',
      whereArgs: [item, price],
    );
    if (rows.isEmpty) return const [];

    final hit = [for (final r in rows) PriceAlert.fromMap(r)];
    final batch = db.batch();
    for (final a in hit) {
      batch.update(
        'alerts',
        {
          'triggered_at': date.toIso8601String(),
          'triggered_price': price,
          'triggered_store': store,
        },
        where: 'id = ?',
        whereArgs: [a.id],
      );
    }
    await batch.commit(noResult: true);
    for (final alert in hit) {
      await UserDataSync.instance.upsert(
        'alerts',
        PriceAlert(
          id: alert.id,
          item: alert.item,
          image: alert.image,
          targetPrice: alert.targetPrice,
          createdAt: alert.createdAt,
          triggeredAt: date,
          triggeredPrice: price,
          triggeredStore: store,
        ).toMap(),
      );
    }
    await load();

    return [
      for (final a in hit)
        PriceAlert(
          id: a.id,
          item: a.item,
          image: a.image,
          targetPrice: a.targetPrice,
          createdAt: a.createdAt,
          triggeredAt: date,
          triggeredPrice: price,
          triggeredStore: store,
        ),
    ];
  }
}

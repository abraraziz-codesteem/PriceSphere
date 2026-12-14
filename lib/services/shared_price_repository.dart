import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../data/market_data.dart';
import 'app_database.dart';
import 'user_data_sync.dart';

class SharedPrice {
  const SharedPrice({
    required this.id,
    required this.ownerUid,
    required this.productId,
    required this.productName,
    required this.price,
    required this.store,
    required this.purchasedAt,
  });

  final String id;
  final String ownerUid;
  final String productId;
  final String productName;
  final double price;
  final String store;
  final DateTime purchasedAt;

  factory SharedPrice.fromMap(String id, Map<String, dynamic> data) {
    final at = data['purchasedAt'];
    return SharedPrice(
      id: id,
      ownerUid: data['ownerUid'] as String,
      productId: data['productId'] as String,
      productName:
          data['productName'] as String? ?? data['productId'] as String? ?? '',
      price: (data['price'] as num).toDouble(),
      store: data['store'] as String,
      purchasedAt: at is Timestamp
          ? at.toDate()
          : at is String
          ? DateTime.parse(at)
          : DateTime.now(),
    );
  }
}

class SharedPriceRepository extends ChangeNotifier {
  SharedPriceRepository._() {
    UserDataSync.instance.addCollectionListener('entries', _onEntriesChanged);
  }
  static final SharedPriceRepository instance = SharedPriceRepository._();

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  String? _uid;
  bool _enabled = false;
  bool _configured = false;
  int _generation = 0;
  Future<void>? _configuration;
  Future<void> _syncQueue = Future<void>.value();
  String? syncError;

  void bindUser(String? uid) {
    if (_uid == uid) return;
    _uid = uid;
    _enabled = false;
    _configured = false;
    _generation++;
    _configuration = null;
    syncError = null;
    notifyListeners();
  }

  Future<void> configure({required String uid, required bool enabled}) async {
    if (_uid != uid) bindUser(uid);
    if (_configured && _enabled == enabled) {
      await _configuration;
      return;
    }

    _enabled = enabled;
    _configured = true;
    final operation = enabled ? syncAll() : _deleteAfterSync(uid);
    _configuration = operation;
    try {
      await operation;
    } finally {
      if (identical(_configuration, operation)) _configuration = null;
    }
    notifyListeners();
  }

  Stream<List<SharedPrice>> watchProduct(String productId) {
    if (FirebaseAuth.instance.currentUser == null) {
      return Stream.error(StateError('Sign in to view community prices.'));
    }
    return _firestore
        .collection('shared_prices')
        .where('productId', isEqualTo: productId)
        .where('ownerUid', isNotEqualTo: FirebaseAuth.instance.currentUser!.uid)
        .orderBy('ownerUid')
        .orderBy('price')
        .limit(500)
        .snapshots()
        .map(
          (snapshot) => ([
            for (final doc in snapshot.docs)
              SharedPrice.fromMap(doc.id, doc.data()),
          ]..sort((a, b) => a.price.compareTo(b.price))).take(500).toList(),
        );
  }

  /// Search catalog and custom item purchases, cheapest first.
  Future<List<SharedPrice>> searchShared(String query) async {
    final normalized = query.trim().toLowerCase();
    if (normalized.length < 2 || FirebaseAuth.instance.currentUser == null) {
      return const [];
    }
    try {
      final catalogMatches = kProducts
          .where((p) => p.name.trim().toLowerCase().contains(normalized))
          .toList();
      final product =
          kProducts
              .where((p) => p.name.trim().toLowerCase() == normalized)
              .firstOrNull ??
          (catalogMatches.length == 1 ? catalogMatches.single : null);
      final collection = _firestore.collection('shared_prices');
      final documents = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
      if (product != null) {
        final snapshot = await collection
            .where('productId', isEqualTo: product.id)
            .where(
              'ownerUid',
              isNotEqualTo: FirebaseAuth.instance.currentUser!.uid,
            )
            .orderBy('ownerUid')
            .orderBy('price')
            .limit(500)
            .get()
            .timeout(const Duration(seconds: 15));
        documents.addEntries(snapshot.docs.map((doc) => MapEntry(doc.id, doc)));
      }
      final prefixSnapshot = await collection
          .orderBy('productNameLower')
          .startAt([normalized])
          .endAt(['$normalized\uf8ff'])
          .limit(500)
          .get()
          .timeout(const Duration(seconds: 15));
      documents.addEntries(
        prefixSnapshot.docs.map((doc) => MapEntry(doc.id, doc)),
      );
      final results =
          [
                for (final doc in documents.values)
                  if (doc.get('ownerUid') !=
                      FirebaseAuth.instance.currentUser?.uid)
                    SharedPrice.fromMap(doc.id, doc.data()),
              ]
              .where((p) => p.productName.toLowerCase().contains(normalized))
              .toList()
            ..sort((a, b) => a.price.compareTo(b.price));
      return results.take(500).toList();
    } catch (e) {
      debugPrint('Shared price search failed: $e');
      return const [];
    }
  }

  Future<void> syncAll() {
    if (!_enabled || _uid == null) return Future<void>.value();
    final operation = _syncQueue.then((_) => _syncAllNow());
    _syncQueue = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return operation;
  }

  Future<void> _syncAllNow() async {
    final uid = _uid;
    if (uid == null || !_enabled) return;
    final generation = _generation;

    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.query('entries');
      final desired = <String, Map<String, Object?>>{};
      for (final row in rows) {
        final itemName = (row['item'] as String).trim();
        if (itemName.isEmpty) continue;
        final product = productForName(itemName);
        final productName = product?.name ?? itemName;
        final price = (row['price'] as num).toDouble();
        final store = row['store'] as String;
        if (productName.length > 120 ||
            store.trim().isEmpty ||
            store.length > 80 ||
            price <= 0 ||
            price > 10000000) {
          continue;
        }

        final entryId = row['id'] as String;
        final date = DateTime.parse(row['date'] as String);
        final id = _sharedId(uid, entryId);
        desired[id] = {
          'ownerUid': uid,
          'productId': product?.id ?? _customProductId(productName),
          'productName': productName,
          'productNameLower': productName.toLowerCase(),
          'price': price,
          'store': store,
          'purchasedAt': Timestamp.fromDate(date),
        };
      }

      final existing = await _firestore
          .collection('shared_prices')
          .where('ownerUid', isEqualTo: uid)
          .get();
      if (_uid != uid || !_enabled || _generation != generation) return;
      final operations = <({String id, Map<String, Object?>? data})>[
        for (final entry in desired.entries) (id: entry.key, data: entry.value),
        for (final doc in existing.docs)
          if (!desired.containsKey(doc.id)) (id: doc.id, data: null),
      ];

      for (var start = 0; start < operations.length; start += 450) {
        final batch = _firestore.batch();
        final end = (start + 450).clamp(0, operations.length);
        for (final operation in operations.sublist(start, end)) {
          final reference = _firestore
              .collection('shared_prices')
              .doc(operation.id);
          if (operation.data == null) {
            batch.delete(reference);
          } else {
            batch.set(reference, operation.data!, SetOptions(merge: true));
          }
        }
        await batch.commit();
      }
      syncError = null;
      notifyListeners();
    } catch (error) {
      syncError = 'Could not sync shared purchase prices: $error';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> deleteOwnedPrices(String uid) async {
    await _syncQueue;
    final snapshot = await _firestore
        .collection('shared_prices')
        .where('ownerUid', isEqualTo: uid)
        .get();
    for (var start = 0; start < snapshot.docs.length; start += 450) {
      final batch = _firestore.batch();
      final end = (start + 450).clamp(0, snapshot.docs.length);
      for (final doc in snapshot.docs.sublist(start, end)) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  Future<void> _deleteAfterSync(String uid) async {
    await _syncQueue;
    await deleteOwnedPrices(uid);
  }

  void _onEntriesChanged() {
    if (!_enabled) return;
    unawaited(
      syncAll().catchError((Object error, StackTrace stackTrace) {
        debugPrint('Shared price sync failed: $error');
      }),
    );
  }

  static CatalogProduct? productForName(String name) {
    final normalized = name.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    for (final product in kProducts) {
      if (product.name.trim().toLowerCase() == normalized) return product;
    }
    return null;
  }

  static String _sharedId(String uid, String entryId) =>
      base64Url.encode(utf8.encode('$uid\u0000$entryId')).replaceAll('=', '');

  static String _customProductId(String name) {
    final normalized = name
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final slug = normalized.length > 80
        ? normalized.substring(0, 80)
        : normalized;
    return 'custom-$slug';
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app_database.dart';

class _CollectionSchema {
  const _CollectionSchema(
    this.name,
    this.table,
    this.idColumn,
    this.columns, {
    this.localOnlyColumns = const {},
  });

  final String name;
  final String table;
  final String idColumn;
  final List<String> columns;
  final Set<String> localOnlyColumns;

  String? idFrom(Map<String, Object?> row) => row[idColumn]?.toString();

  String documentId(String id) =>
      idColumn == 'user_name' ? Uri.encodeComponent(id) : id;

  String localId(String documentId, Map<String, dynamic> data) =>
      idColumn == 'user_name'
      ? data['user_name'] as String? ?? documentId
      : documentId;

  Map<String, Object?> cloudData(Map<String, Object?> row) => {
    for (final column in columns)
      if (!localOnlyColumns.contains(column)) column: row[column],
  };

  Map<String, Object?> localData(
    String id,
    Map<String, dynamic> data, {
    String? localPath,
  }) => {
    for (final column in columns)
      if (column == idColumn)
        column: id
      else if (column == 'local_path')
        column: localPath ?? ''
      else if (data.containsKey(column))
        column: data[column]
      else if (column == 'following' ||
          column == 'mine' ||
          column == 'likes' ||
          column == 'comments' ||
          column == 'liked' ||
          column == 'saved' ||
          column == 'quantity' ||
          column == 'checked')
        column: 0
      else if (column == 'page_index' ||
          column == 'price' && data[column] == null)
        column: null,
  };
}

class UserDataSync extends ChangeNotifier {
  UserDataSync._();
  static final UserDataSync instance = UserDataSync._();

  static const _ownerKey = 'local_data_owner_uid_v1';
  static const _schemas = <_CollectionSchema>[
    _CollectionSchema('items', 'items', 'id', [
      'id',
      'name',
      'image',
      'created_at',
    ]),
    _CollectionSchema('entries', 'entries', 'id', [
      'id',
      'item',
      'price',
      'store',
      'date',
      'receipt_id',
    ]),
    _CollectionSchema('receipts', 'receipts', 'id', [
      'id',
      'store',
      'receipt_date',
      'created_at',
    ]),
    _CollectionSchema(
      'receipt_pages',
      'receipt_pages',
      'id',
      ['id', 'receipt_id', 'page_index', 'local_path', 'drive_file_id'],
      localOnlyColumns: {'local_path'},
    ),
    _CollectionSchema('alerts', 'alerts', 'id', [
      'id',
      'item',
      'image',
      'target_price',
      'created_at',
      'triggered_at',
      'triggered_price',
      'triggered_store',
    ]),
    _CollectionSchema('product_prices', 'product_prices', 'id', [
      'id',
      'product_id',
      'mall',
      'price',
      'created_at',
    ]),
    _CollectionSchema('shopping_items', 'shopping_items', 'id', [
      'id',
      'product_id',
      'name',
      'quantity',
      'checked',
      'created_at',
    ]),
    _CollectionSchema('posts', 'posts', 'id', [
      'id',
      'kind',
      'category_id',
      'message',
      'product_id',
      'mall',
      'price',
      'created_at',
      'likes',
      'liked',
    ]),
    _CollectionSchema('community_posts', 'community_posts', 'id', [
      'id',
      'author',
      'avatar',
      'text',
      'category',
      'following',
      'mine',
      'created_at',
      'deal_product',
      'deal_image',
      'deal_price',
      'deal_discount',
      'deal_store',
      'deal_store_logo',
      'likes',
      'comments',
      'liked',
      'saved',
    ]),
    _CollectionSchema('community_follows', 'community_follows', 'user_name', [
      'user_name',
    ]),
    _CollectionSchema('community_comments', 'community_comments', 'id', [
      'id',
      'post_id',
      'author',
      'text',
      'created_at',
    ]),
  ];

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  final Map<String, Set<VoidCallback>> _listeners = {};
  final Map<String, Set<String>> _knownIds = {};
  final List<StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
  _subscriptions = [];

  String? _uid;
  int _generation = 0;
  Future<void> _localQueue = Future<void>.value();
  bool isMigrating = false;
  String? syncError;

  String? get activeUid => _uid;

  void addCollectionListener(String collection, VoidCallback listener) {
    _listeners.putIfAbsent(collection, () => {}).add(listener);
  }

  void removeCollectionListener(String collection, VoidCallback listener) {
    _listeners[collection]?.remove(listener);
  }

  Future<void> bindUser(User? user) async {
    final uid = user?.uid;
    if (_uid == uid) return;

    final generation = ++_generation;
    _uid = null;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _localQueue;
    _knownIds.clear();

    if (uid == null) {
      isMigrating = false;
      syncError = null;
      notifyListeners();
      return;
    }

    _uid = uid;
    try {
      final prefs = await SharedPreferences.getInstance();
      final oldOwner = prefs.getString(_ownerKey);
      if (oldOwner != null && oldOwner != uid) {
        await clearLocalUserData();
      }
      if (generation != _generation) return;

      await _migrateLocalData(uid);
      await _retryPendingWrites(uid);
      await prefs.setString(_ownerKey, uid);
      if (generation != _generation) return;
      _listenToCollections(uid, generation);
    } catch (error) {
      if (_uid == uid && generation == _generation) {
        _uid = null;
        isMigrating = false;
        _reportError('Could not start Firebase data sync: $error');
      }
    }
  }

  Future<void> upsert(String collection, Map<String, Object?> row) async {
    final uid = _uid;
    final schema = _schema(collection);
    final id = schema.idFrom(row);
    if (uid == null || id == null) return;
    final payload = jsonEncode(row);

    await AppDatabase.instance.savePendingUserData(
      uid: uid,
      collection: collection,
      documentId: id,
      operation: 'upsert',
      payloadJson: payload,
    );
    _trackWrite(
      _firestore
          .collection('users')
          .doc(uid)
          .collection(collection)
          .doc(schema.documentId(id))
          .set(schema.cloudData(row)),
      'save $collection/$id',
      uid: uid,
      schema: schema,
      id: id,
      pendingOperation: 'upsert',
      payloadJson: payload,
    );
  }

  Future<void> delete(String collection, String id) async {
    final uid = _uid;
    if (uid == null) return;
    final schema = _schema(collection);
    await AppDatabase.instance.savePendingUserData(
      uid: uid,
      collection: collection,
      documentId: id,
      operation: 'delete',
    );
    _trackWrite(
      _firestore
          .collection('users')
          .doc(uid)
          .collection(collection)
          .doc(schema.documentId(id))
          .delete(),
      'delete $collection/$id',
      uid: uid,
      schema: schema,
      id: id,
      pendingOperation: 'delete',
    );
  }

  Future<void> deleteAll() async {
    final uid = _uid;
    if (uid == null) return;
    final db = await AppDatabase.instance.database;
    for (final schema in _schemas) {
      final localRows = await db.query(schema.table);
      final ids = {
        ...?_knownIds[schema.name],
        ...localRows.map(schema.idFrom).whereType<String>(),
      };
      for (final id in ids) {
        await delete(schema.name, id);
      }
      unawaited(
        _firestore
            .collection('users')
            .doc(uid)
            .collection(schema.name)
            .get()
            .then<void>((snapshot) async {
              for (final doc in snapshot.docs) {
                final id = schema.localId(doc.id, doc.data());
                if (!ids.contains(id)) await delete(schema.name, id);
              }
            })
            .catchError((Object error, StackTrace stackTrace) {
              _reportError('Could not clear ${schema.name}: $error');
            }),
      );
    }
  }

  Future<void> deleteAccountData(String uid) async {
    final user = _firestore.collection('users').doc(uid);
    final authoredComments = await _accountDeletionStep(
      'Loading your community comments',
      () => _firestore
          .collectionGroup('comments')
          .where('author_uid', isEqualTo: uid)
          .get(),
    );
    for (var start = 0; start < authoredComments.docs.length; start += 450) {
      final batch = _firestore.batch();
      final end = (start + 450).clamp(0, authoredComments.docs.length);
      for (final doc in authoredComments.docs.sublist(start, end)) {
        batch.delete(doc.reference);
      }
      await _accountDeletionStep(
        'Removing your community comments',
        batch.commit,
      );
    }

    for (final schema in _schemas) {
      final snapshot = await _accountDeletionStep(
        'Loading your ${schema.name} data',
        () => user.collection(schema.name).get(),
      );
      for (var start = 0; start < snapshot.docs.length; start += 450) {
        final batch = _firestore.batch();
        final end = (start + 450).clamp(0, snapshot.docs.length);
        for (final doc in snapshot.docs.sublist(start, end)) {
          batch.delete(doc.reference);
        }
        await _accountDeletionStep(
          'Removing your ${schema.name} data',
          batch.commit,
        );
      }
    }

    await _accountDeletionStep(
      'Removing your migration record',
      () => user.collection('system').doc('localDataMigration').delete(),
    );
    await _accountDeletionStep(
      'Removing your Firestore profile document',
      user.delete,
    );
    await AppDatabase.instance.clearPendingUserDataForUid(uid);
  }

  Future<T> _accountDeletionStep<T>(
    String description,
    Future<T> Function() operation,
  ) async {
    try {
      return await operation().timeout(
        const Duration(seconds: 30),
        onTimeout: () => throw TimeoutException(
          '$description timed out. Check your connection and try again.',
        ),
      );
    } on FirebaseException catch (error) {
      throw StateError('$description failed: $error');
    }
  }

  Future<void> clearLocalUserData() async {
    await AppDatabase.instance.clearUserData();
    for (final listener in _listeners.values.expand((items) => items)) {
      listener();
    }
  }

  Future<void> _migrateLocalData(String uid) async {
    isMigrating = true;
    syncError = null;
    notifyListeners();

    final marker = _firestore
        .collection('users')
        .doc(uid)
        .collection('system')
        .doc('localDataMigration');

    try {
      final cachedMarker = await marker.get(
        const GetOptions(source: Source.cache),
      );
      if (cachedMarker.data()?['complete'] == true) {
        isMigrating = false;
        notifyListeners();
        return;
      }
    } on FirebaseException {
      // The marker may not be cached yet; stable document IDs make retry safe.
    }

    final db = await AppDatabase.instance.database;
    final writes = <Future<void>>[];
    for (final schema in _schemas) {
      final rows = await db.query(schema.table);
      for (final row in rows) {
        final id = schema.idFrom(row);
        if (id == null) continue;
        if (schema.name == 'receipt_pages' &&
            row['local_path'] is String &&
            (row['local_path'] as String).isNotEmpty) {
          await AppDatabase.instance.saveReceiptPagePath(
            uid: uid,
            pageId: id,
            path: row['local_path'] as String,
          );
        }
        final payload = jsonEncode(row);
        await AppDatabase.instance.savePendingUserData(
          uid: uid,
          collection: schema.name,
          documentId: id,
          operation: 'upsert',
          payloadJson: payload,
        );
        writes.add(
          _firestore
              .collection('users')
              .doc(uid)
              .collection(schema.name)
              .doc(schema.documentId(id))
              .set(schema.cloudData(row))
              .then((_) {
                return AppDatabase.instance.clearPendingUserData(
                  uid: uid,
                  collection: schema.name,
                  documentId: id,
                  operation: 'upsert',
                  payloadJson: payload,
                );
              }),
        );
      }
    }

    unawaited(
      Future.wait(writes)
          .then<void>((_) {
            return marker
                .set({
                  'complete': true,
                  'completedAt': FieldValue.serverTimestamp(),
                })
                .then((_) {
                  isMigrating = false;
                  if (_uid == uid) notifyListeners();
                });
          })
          .catchError((Object error, StackTrace stackTrace) {
            _reportError('Local data migration failed: $error');
            isMigrating = false;
            if (_uid == uid) notifyListeners();
          }),
    );
  }

  Future<void> _retryPendingWrites(String uid) async {
    for (final schema in _schemas) {
      final pending = await AppDatabase.instance.pendingUserData(
        uid: uid,
        collection: schema.name,
      );
      for (final row in pending) {
        final id = row['document_id'] as String;
        final reference = _firestore
            .collection('users')
            .doc(uid)
            .collection(schema.name)
            .doc(schema.documentId(id));
        if (row['operation'] == 'delete') {
          _trackWrite(
            reference.delete(),
            'delete ${schema.name}/$id',
            uid: uid,
            schema: schema,
            id: id,
            pendingOperation: 'delete',
          );
          continue;
        }

        final payload = row['payload_json'] as String?;
        if (payload == null) continue;
        final data = Map<String, Object?>.from(jsonDecode(payload) as Map);
        _trackWrite(
          reference.set(schema.cloudData(data)),
          'save ${schema.name}/$id',
          uid: uid,
          schema: schema,
          id: id,
          pendingOperation: 'upsert',
          payloadJson: payload,
        );
      }
    }
  }

  void _listenToCollections(String uid, int generation) {
    for (final schema in _schemas) {
      final subscription = _firestore
          .collection('users')
          .doc(uid)
          .collection(schema.name)
          .snapshots()
          .listen(
            (snapshot) {
              _localQueue = _localQueue
                  .then((_) {
                    if (_uid != uid || generation != _generation) {
                      return Future<void>.value();
                    }
                    return _applySnapshot(schema, snapshot, uid, generation);
                  })
                  .catchError((Object error, StackTrace stackTrace) {
                    _reportError('Could not cache ${schema.name}: $error');
                  });
            },
            onError: (Object error, StackTrace stackTrace) {
              if (_uid == uid && generation == _generation) {
                _reportError('Could not sync ${schema.name}: $error');
              }
            },
          );
      _subscriptions.add(subscription);
    }
  }

  Future<void> _applySnapshot(
    _CollectionSchema schema,
    QuerySnapshot<Map<String, dynamic>> snapshot,
    String uid,
    int generation,
  ) async {
    if (_uid != uid || generation != _generation) return;
    final db = await AppDatabase.instance.database;
    final oldRows = await db.query(schema.table);
    final oldById = <String, Map<String, Object?>>{};
    for (final row in oldRows) {
      final id = schema.idFrom(row);
      if (id != null) oldById[id] = row;
    }
    final oldPaths = <String, String>{};
    if (schema.table == 'receipt_pages') {
      oldPaths.addEntries(
        oldRows.map(
          (row) => MapEntry(row['id'] as String, row['local_path'] as String),
        ),
      );
      final savedPaths = await db.query(
        'local_receipt_pages',
        columns: ['page_id', 'local_path'],
        where: 'uid = ?',
        whereArgs: [uid],
      );
      oldPaths.addEntries(
        savedPaths.map(
          (row) =>
              MapEntry(row['page_id'] as String, row['local_path'] as String),
        ),
      );
    }
    final pendingRows = await AppDatabase.instance.pendingUserData(
      uid: uid,
      collection: schema.name,
    );
    final pendingById = {
      for (final row in pendingRows) row['document_id'] as String: row,
    };
    final syncedRows = <String, Map<String, Object?>>{};

    await db.transaction((txn) async {
      await txn.delete(schema.table);
      for (final doc in snapshot.docs) {
        final id = schema.localId(doc.id, doc.data());
        final pending = pendingById[id];
        if (pending?['operation'] == 'delete') continue;
        if (pending?['operation'] == 'upsert') {
          final payload = pending?['payload_json'] as String?;
          final local = payload == null
              ? oldById[id]
              : Map<String, Object?>.from(jsonDecode(payload) as Map);
          if (local != null) syncedRows[id] = local;
          continue;
        }
        syncedRows[id] = schema.localData(
          id,
          doc.data(),
          localPath: oldPaths[id],
        );
      }

      for (final entry in pendingById.entries) {
        if (entry.value['operation'] != 'upsert' ||
            syncedRows.containsKey(entry.key)) {
          continue;
        }
        final payload = entry.value['payload_json'] as String?;
        final local = payload == null
            ? oldById[entry.key]
            : Map<String, Object?>.from(jsonDecode(payload) as Map);
        if (local != null) syncedRows[entry.key] = local;
      }

      for (final entry in syncedRows.entries) {
        await txn.insert(
          schema.table,
          entry.value,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    if (_uid != uid || generation != _generation) return;
    _knownIds[schema.name] = syncedRows.keys.toSet();
    for (final listener in _listeners[schema.name] ?? const <VoidCallback>{}) {
      listener();
    }
  }

  _CollectionSchema _schema(String collection) => _schemas.firstWhere(
    (schema) => schema.name == collection,
    orElse: () => throw ArgumentError.value(collection, 'collection'),
  );

  void _trackWrite(
    Future<void> write,
    String operation, {
    required String uid,
    required _CollectionSchema schema,
    required String id,
    required String pendingOperation,
    String? payloadJson,
  }) {
    unawaited(
      write
          .then<void>((_) async {
            await AppDatabase.instance.clearPendingUserData(
              uid: uid,
              collection: schema.name,
              documentId: id,
              operation: pendingOperation,
              payloadJson: payloadJson,
            );
            if (syncError != null) {
              syncError = null;
              notifyListeners();
            }
            if (_uid == uid) {
              final snapshot = await _firestore
                  .collection('users')
                  .doc(uid)
                  .collection(schema.name)
                  .get();
              await _applySnapshot(schema, snapshot, uid, _generation);
            }
          })
          .catchError((Object error, StackTrace stackTrace) {
            _reportError('Could not $operation: $error');
          }),
    );
  }

  void _reportError(String message) {
    debugPrint('Firebase data sync failed: $message');
    syncError = message;
    notifyListeners();
  }
}

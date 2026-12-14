import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Local SQLite cache and one-time migration source for user data.
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  Database? _db;
  Future<Database>? _opening;
  bool _ffiInitialized = false;

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) {
      return _db!;
    }

    if (_opening != null) {
      return _opening!;
    }

    final future = _open();
    _opening = future;

    try {
      final db = await future;
      _db = db;
      return db;
    } finally {
      _opening = null;
    }
  }

  Future<void> testItemsTable() async {
    final db = await database;

    try {
      debugPrint('DB TEST 1: Checking table');

      final columns = await db.rawQuery('PRAGMA table_info(items)');

      debugPrint('DB TEST 2: Columns: $columns');

      final count = await db.rawQuery('SELECT COUNT(*) AS total FROM items');

      debugPrint('DB TEST 3: Item count: $count');
    } catch (e, stackTrace) {
      debugPrint('DB TEST ERROR: $e');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<Database> _open() async {
    _initializeDesktopDatabaseFactory();

    final dir = await getDatabasesPath();

    final db = await openDatabase(
      '$dir/pricesphere.db',
      version: 5,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );

    try {
      await _importOldPrefs(db);
      await _createCommunityTables(db);
      await _createLocalCacheTables(db);
      return db;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  void _initializeDesktopDatabaseFactory() {
    if (_ffiInitialized || kIsWeb) return;

    final isDesktop = switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => true,
      _ => false,
    };
    if (!isDesktop) return;

    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    _ffiInitialized = true;
  }

  // ---------------------------------------------------------
  // CREATE DATABASE
  // ---------------------------------------------------------

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE items (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        image TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE entries (
        id TEXT PRIMARY KEY,
        item TEXT NOT NULL,
        price REAL NOT NULL,
        store TEXT NOT NULL,
        date TEXT NOT NULL,
        receipt_id TEXT
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_entries_item_date
      ON entries(item, date)
    ''');

    await _createReceiptAndAlertTables(db);
  }

  // ---------------------------------------------------------
  // RECEIPT AND ALERT TABLES
  // ---------------------------------------------------------

  static Future<void> _createReceiptAndAlertTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS receipts (
        id TEXT PRIMARY KEY,
        store TEXT NOT NULL,
        receipt_date TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS receipt_pages (
        id TEXT PRIMARY KEY,
        receipt_id TEXT NOT NULL,
        page_index INTEGER NOT NULL,
        local_path TEXT NOT NULL,
        drive_file_id TEXT
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_pages_receipt
      ON receipt_pages(receipt_id, page_index)
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS alerts (
        id TEXT PRIMARY KEY,
        item TEXT NOT NULL,
        image TEXT,
        target_price REAL NOT NULL,
        created_at TEXT NOT NULL,
        triggered_at TEXT,
        triggered_price REAL,
        triggered_store TEXT
      )
    ''');
    await _createMarketTables(db);
  }

  // ---------------------------------------------------------
  // DATABASE UPGRADES
  // ---------------------------------------------------------

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    await _createMarketTables(db);
    if (oldVersion < 5) {
      final columns = await db.rawQuery('PRAGMA table_info(posts)');
      final names = columns.map((column) => column['name'] as String).toSet();
      if (!names.contains('author_uid')) {
        await db.execute(
          "ALTER TABLE posts ADD COLUMN author_uid TEXT NOT NULL DEFAULT ''",
        );
      }
      if (!names.contains('author_name')) {
        await db.execute(
          "ALTER TABLE posts ADD COLUMN author_name TEXT NOT NULL DEFAULT ''",
        );
      }
      if (!names.contains('image_id')) {
        await db.execute('ALTER TABLE posts ADD COLUMN image_id TEXT');
      }
      if (!names.contains('image_url')) {
        await db.execute('ALTER TABLE posts ADD COLUMN image_url TEXT');
      }
    }
    if (oldVersion < 2) {
      await _createReceiptAndAlertTables(db);

      final columns = await db.rawQuery('PRAGMA table_info(entries)');

      final columnNames = columns
          .map((column) => column['name'] as String)
          .toSet();

      if (!columnNames.contains('receipt_id')) {
        await db.execute('ALTER TABLE entries ADD COLUMN receipt_id TEXT');
      }

      // Migrate old Drive receipt IDs if that column exists.
      if (columnNames.contains('receipt_file_id')) {
        final oldRows = await db.query(
          'entries',
          where: 'receipt_file_id IS NOT NULL',
        );

        for (final row in oldRows) {
          final receiptId = 'legacy_${row['id']}';

          await db.insert('receipts', {
            'id': receiptId,
            'store': row['store'],
            'receipt_date': row['date'],
            'created_at': row['date'],
          }, conflictAlgorithm: ConflictAlgorithm.ignore);

          await db.insert('receipt_pages', {
            'id': '${receiptId}_p1',
            'receipt_id': receiptId,
            'page_index': 0,
            'local_path': '',
            'drive_file_id': row['receipt_file_id'],
          }, conflictAlgorithm: ConflictAlgorithm.ignore);

          await db.update(
            'entries',
            {'receipt_id': receiptId},
            where: 'id = ?',
            whereArgs: [row['id']],
          );
        }
      }
    }
  }

  // ---------------------------------------------------------
  // IMPORT OLD SHAREDPREFERENCES DATA
  // ---------------------------------------------------------

  static Future<void> _createMarketTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS product_prices (
        id TEXT PRIMARY KEY,
        product_id TEXT NOT NULL,
        mall TEXT NOT NULL,
        price REAL NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS shopping_items (
        id TEXT PRIMARY KEY,
        product_id TEXT,
        name TEXT NOT NULL,
        quantity INTEGER NOT NULL DEFAULT 1,
        checked INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS posts (
        id TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        category_id TEXT NOT NULL,
        message TEXT NOT NULL,
        product_id TEXT,
        mall TEXT,
        price REAL,
        created_at TEXT NOT NULL,
        likes INTEGER NOT NULL DEFAULT 0,
        liked INTEGER NOT NULL DEFAULT 0,
        author_uid TEXT NOT NULL DEFAULT '',
        author_name TEXT NOT NULL DEFAULT '',
        image_id TEXT,
        image_url TEXT
      )
    ''');
    await _createCommunityTables(db);
  }

  static Future<void> _createCommunityTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS community_posts (
        id TEXT PRIMARY KEY,
        author TEXT NOT NULL,
        avatar TEXT,
        text TEXT NOT NULL,
        category TEXT NOT NULL,
        following INTEGER NOT NULL DEFAULT 0,
        mine INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        deal_product TEXT,
        deal_image TEXT,
        deal_price REAL,
        deal_discount INTEGER,
        deal_store TEXT,
        deal_store_logo TEXT,
        likes INTEGER NOT NULL DEFAULT 0,
        comments INTEGER NOT NULL DEFAULT 0,
        liked INTEGER NOT NULL DEFAULT 0,
        saved INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS community_follows (
        user_name TEXT PRIMARY KEY
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS community_comments (
        id TEXT PRIMARY KEY,
        post_id TEXT NOT NULL,
        author TEXT NOT NULL,
        text TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_community_comments_post '
      'ON community_comments(post_id)',
    );
  }

  static Future<void> _createLocalCacheTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS local_receipt_pages (
        uid TEXT NOT NULL,
        page_id TEXT NOT NULL,
        local_path TEXT NOT NULL,
        PRIMARY KEY (uid, page_id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pending_user_data (
        uid TEXT NOT NULL,
        collection TEXT NOT NULL,
        document_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload_json TEXT,
        PRIMARY KEY (uid, collection, document_id)
      )
    ''');
  }

  Future<void> saveReceiptPagePath({
    required String uid,
    required String pageId,
    required String path,
  }) async {
    final db = await database;
    await db.insert('local_receipt_pages', {
      'uid': uid,
      'page_id': pageId,
      'local_path': path,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteReceiptPagePath({
    required String uid,
    required String pageId,
  }) async {
    final db = await database;
    await db.delete(
      'local_receipt_pages',
      where: 'uid = ? AND page_id = ?',
      whereArgs: [uid, pageId],
    );
  }

  Future<void> savePendingUserData({
    required String uid,
    required String collection,
    required String documentId,
    required String operation,
    String? payloadJson,
  }) async {
    final db = await database;
    await db.insert('pending_user_data', {
      'uid': uid,
      'collection': collection,
      'document_id': documentId,
      'operation': operation,
      'payload_json': payloadJson,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, Object?>>> pendingUserData({
    required String uid,
    required String collection,
  }) async {
    final db = await database;
    return db.query(
      'pending_user_data',
      where: 'uid = ? AND collection = ?',
      whereArgs: [uid, collection],
    );
  }

  Future<void> clearPendingUserData({
    required String uid,
    required String collection,
    required String documentId,
    required String operation,
    String? payloadJson,
  }) async {
    final db = await database;
    final payloadCondition = payloadJson == null
        ? 'payload_json IS NULL'
        : 'payload_json = ?';
    final whereArgs = <Object?>[uid, collection, documentId, operation];
    if (payloadJson != null) whereArgs.add(payloadJson);
    await db.delete(
      'pending_user_data',
      where:
          'uid = ? AND collection = ? AND document_id = ? '
          'AND operation = ? AND $payloadCondition',
      whereArgs: whereArgs,
    );
  }

  Future<void> clearPendingUserDataForUid(String uid) async {
    final db = await database;
    await db.delete('pending_user_data', where: 'uid = ?', whereArgs: [uid]);
  }

  Future<void> clearUserData() async {
    final db = await database;
    await db.transaction((txn) async {
      for (final table in [
        'entries',
        'items',
        'receipts',
        'receipt_pages',
        'alerts',
        'product_prices',
        'shopping_items',
        'posts',
        'community_posts',
        'community_follows',
        'community_comments',
      ]) {
        await txn.delete(table);
      }
    });
  }

  static Future<void> _importOldPrefs(Database db) async {}
}

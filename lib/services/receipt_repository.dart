import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app_database.dart';
import 'drive_service.dart';
import 'user_data_sync.dart';

class ReceiptPage {
  final String id;
  final int index;
  final String localPath; // empty when only the Drive copy exists
  final String? driveFileId;

  const ReceiptPage({
    required this.id,
    required this.index,
    required this.localPath,
    this.driveFileId,
  });

  bool get hasLocal => localPath.isNotEmpty;
}

class ReceiptItem {
  final String name;
  final double price;
  const ReceiptItem(this.name, this.price);
}

class Receipt {
  final String id;
  final String store;
  final DateTime date;
  final List<ReceiptPage> pages;
  final int itemCount;
  final double total;

  const Receipt({
    required this.id,
    required this.store,
    required this.date,
    required this.pages,
    required this.itemCount,
    required this.total,
  });

  bool get allUploaded =>
      pages.isNotEmpty && pages.every((p) => p.driveFileId != null);
}

/// Receipt records sync to Firestore. Photos stay on the phone and can also
/// be backed up to Google Drive when connected.
class ReceiptRepository extends ChangeNotifier {
  ReceiptRepository._() {
    for (final collection in ['receipts', 'receipt_pages', 'entries']) {
      UserDataSync.instance.addCollectionListener(collection, () {
        unawaited(load());
      });
    }
  }
  static final ReceiptRepository instance = ReceiptRepository._();

  List<Receipt> _receipts = const [];
  List<Receipt> get receipts => _receipts;

  final ValueNotifier<int> count = ValueNotifier<int>(0);
  bool _uploading = false;

  static String driveLink(String fileId) =>
      'https://drive.google.com/file/d/$fileId/view';

  static bool _isPng(Uint8List b) =>
      b.length > 4 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E;

  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final receiptRows = await db.query(
      'receipts',
      orderBy: 'receipt_date DESC, created_at DESC',
    );
    final pageRows = await db.query('receipt_pages', orderBy: 'page_index ASC');
    final totalRows = await db.rawQuery(
      'SELECT receipt_id, COUNT(*) AS c, SUM(price) AS s '
      'FROM entries WHERE receipt_id IS NOT NULL GROUP BY receipt_id',
    );

    final pagesBy = <String, List<ReceiptPage>>{};
    for (final r in pageRows) {
      pagesBy
          .putIfAbsent(r['receipt_id'] as String, () => [])
          .add(
            ReceiptPage(
              id: r['id'] as String,
              index: r['page_index'] as int,
              localPath: r['local_path'] as String,
              driveFileId: r['drive_file_id'] as String?,
            ),
          );
    }
    final totalsBy = {for (final t in totalRows) t['receipt_id'] as String: t};

    _receipts = [
      for (final r in receiptRows)
        Receipt(
          id: r['id'] as String,
          store: r['store'] as String,
          date: DateTime.parse(r['receipt_date'] as String),
          pages: pagesBy[r['id'] as String] ?? const [],
          itemCount: (totalsBy[r['id']]?['c'] as int?) ?? 0,
          total: ((totalsBy[r['id']]?['s'] as num?) ?? 0).toDouble(),
        ),
    ];
    count.value = _receipts.length;
    notifyListeners();
  }

  /// Saves the photos on the phone and starts the optional Google Drive
  /// upload. Receipt metadata is synchronized separately to Firestore.
  Future<String> create({
    required String store,
    required DateTime date,
    required List<Uint8List> pages,
  }) async {
    final db = await AppDatabase.instance.database;
    final id = DateTime.now().microsecondsSinceEpoch.toString();

    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/receipts');
    if (!await dir.exists()) await dir.create(recursive: true);

    final batch = db.batch();
    final receiptRow = <String, Object?>{
      'id': id,
      'store': store,
      'receipt_date': date.toIso8601String(),
      'created_at': DateTime.now().toIso8601String(),
    };
    batch.insert('receipts', receiptRow);
    final pageRows = <Map<String, Object?>>[];
    for (var i = 0; i < pages.length; i++) {
      final ext = _isPng(pages[i]) ? 'png' : 'jpg';
      final path = '${dir.path}/${id}_p${i + 1}.$ext';
      await File(path).writeAsBytes(pages[i], flush: true);
      final pageRow = <String, Object?>{
        'id': '${id}_p${i + 1}',
        'receipt_id': id,
        'page_index': i,
        'local_path': path,
        'drive_file_id': null,
      };
      batch.insert('receipt_pages', pageRow);
      pageRows.add(pageRow);
      final uid = UserDataSync.instance.activeUid;
      if (uid != null) {
        batch.insert('local_receipt_pages', {
          'uid': uid,
          'page_id': pageRow['id'],
          'local_path': path,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }
    await batch.commit(noResult: true);
    await UserDataSync.instance.upsert('receipts', receiptRow);
    for (final pageRow in pageRows) {
      await UserDataSync.instance.upsert('receipt_pages', pageRow);
    }
    await load();
    unawaited(uploadPending());
    return id;
  }

  Future<List<ReceiptItem>> itemsFor(String receiptId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'entries',
      where: 'receipt_id = ?',
      whereArgs: [receiptId],
      orderBy: 'item ASC',
    );
    return [
      for (final r in rows)
        ReceiptItem(r['item'] as String, (r['price'] as num).toDouble()),
    ];
  }

  /// Uploads every page that is not in Google Drive yet.
  Future<void> uploadPending() async {
    final drive = DriveService.instance;
    if (kIsWeb || !drive.isConnected || _uploading) return;
    _uploading = true;
    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.rawQuery(
        'SELECT p.id, p.local_path, r.receipt_date FROM receipt_pages p '
        'JOIN receipts r ON r.id = p.receipt_id '
        "WHERE p.drive_file_id IS NULL AND p.local_path <> ''",
      );
      for (final row in rows) {
        final file = File(row['local_path'] as String);
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();
        final png = _isPng(bytes);
        final day = (row['receipt_date'] as String).substring(0, 10);
        final fileId = await drive.uploadReceipt(
          bytes,
          'receipt_${day}_${row['id']}.${png ? 'png' : 'jpg'}',
          mimeType: png ? 'image/png' : 'image/jpeg',
        );
        if (fileId == null) break; // Drive was disconnected meanwhile
        await db.update(
          'receipt_pages',
          {'drive_file_id': fileId},
          where: 'id = ?',
          whereArgs: [row['id']],
        );
        final updatedPages = await db.query(
          'receipt_pages',
          where: 'id = ?',
          whereArgs: [row['id']],
        );
        if (updatedPages.isNotEmpty) {
          await UserDataSync.instance.upsert(
            'receipt_pages',
            updatedPages.first,
          );
        }
        await load(); // the list shows each page as it uploads
      }
    } catch (e) {
      debugPrint('Receipt upload failed: $e'); // retried next time
    } finally {
      _uploading = false;
    }
  }

  /// Deletes the receipt and its photos on this phone. The prices saved from
  /// it stay in the history, and copies already in Drive are not touched.
  Future<void> delete(Receipt receipt) async {
    final db = await AppDatabase.instance.database;
    final entries = await db.query(
      'entries',
      where: 'receipt_id = ?',
      whereArgs: [receipt.id],
    );
    await db.update(
      'entries',
      {'receipt_id': null},
      where: 'receipt_id = ?',
      whereArgs: [receipt.id],
    );
    await db.delete(
      'receipt_pages',
      where: 'receipt_id = ?',
      whereArgs: [receipt.id],
    );
    await db.delete('receipts', where: 'id = ?', whereArgs: [receipt.id]);
    await UserDataSync.instance.delete('receipts', receipt.id);
    for (final page in receipt.pages) {
      await UserDataSync.instance.delete('receipt_pages', page.id);
      final uid = UserDataSync.instance.activeUid;
      if (uid != null) {
        await AppDatabase.instance.deleteReceiptPagePath(
          uid: uid,
          pageId: page.id,
        );
      }
    }
    for (final entry in entries) {
      await UserDataSync.instance.upsert('entries', {
        ...entry,
        'receipt_id': null,
      });
    }
    for (final p in receipt.pages) {
      if (!p.hasLocal) continue;
      try {
        await File(p.localPath).delete();
      } catch (_) {}
    }
    await load();
  }
}

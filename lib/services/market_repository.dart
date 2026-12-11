import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/market_data.dart';
import 'app_database.dart';
import 'user_data_sync.dart';

String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

// ============================================================ prices
class UserPrice {
  const UserPrice({
    required this.id,
    required this.productId,
    required this.mall,
    required this.price,
    required this.date,
  });

  final String id;
  final String productId;
  final String mall;
  final double price;
  final DateTime date;
}

class MallPrice {
  const MallPrice(this.mall, this.price, {this.byUser = false, this.date});

  final String mall;
  final double? price; // null = not sold here
  final bool byUser;
  final DateTime? date;
}

class Comparison {
  const Comparison(this.product, this.prices);

  final CatalogProduct product;

  /// Cheapest first; malls that do not sell it come last.
  final List<MallPrice> prices;

  List<MallPrice> get available =>
      prices.where((p) => p.price != null).toList();
  MallPrice? get best => available.isEmpty ? null : available.first;
  MallPrice? get worst => available.isEmpty ? null : available.last;

  double get saving =>
      (best == null || worst == null) ? 0 : worst!.price! - best!.price!;
  double get savingPercent =>
      (worst == null || worst!.price == 0) ? 0 : saving / worst!.price! * 100;
}

class MarketRepository extends ChangeNotifier {
  MarketRepository._() {
    UserDataSync.instance.addCollectionListener('product_prices', () {
      unawaited(load());
    });
  }
  static final MarketRepository instance = MarketRepository._();

  final Map<String, List<UserPrice>> _byProduct = {};

  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('product_prices', orderBy: 'created_at ASC');
    _byProduct.clear();
    for (final r in rows) {
      final p = UserPrice(
        id: r['id'] as String,
        productId: r['product_id'] as String,
        mall: r['mall'] as String,
        price: (r['price'] as num).toDouble(),
        date: DateTime.parse(r['created_at'] as String),
      );
      _byProduct.putIfAbsent(p.productId, () => []).add(p);
    }
    notifyListeners();
  }

  /// Prices the user added for a product, newest first.
  List<UserPrice> userPrices(String productId) =>
      (_byProduct[productId] ?? const <UserPrice>[]).reversed.toList();

  List<UserPrice> get allUserPrices =>
      [for (final prices in _byProduct.values) ...prices]
        ..sort((a, b) => a.date.compareTo(b.date));

  /// Sample prices, with the newest price you added replacing a mall's price.
  Comparison compare(CatalogProduct p) {
    final latest = <String, UserPrice>{};
    for (final u in _byProduct[p.id] ?? const <UserPrice>[]) {
      latest[u.mall] = u; // oldest to newest, so the newest wins
    }
    final list = <MallPrice>[
      for (var i = 0; i < kMalls.length; i++)
        if (latest[kMalls[i]] != null)
          MallPrice(
            kMalls[i],
            latest[kMalls[i]]!.price,
            byUser: true,
            date: latest[kMalls[i]]!.date,
          )
        else
          MallPrice(kMalls[i], p.seed[i]),
    ];
    list.sort((a, b) {
      if (a.price == null && b.price == null) return 0;
      if (a.price == null) return 1;
      if (b.price == null) return -1;
      return a.price!.compareTo(b.price!);
    });
    return Comparison(p, list);
  }

  Future<void> addPrice(String productId, String mall, double price) async {
    final db = await AppDatabase.instance.database;
    final now = DateTime.now();
    final id = _newId();
    final row = <String, Object?>{
      'id': id,
      'product_id': productId,
      'mall': mall,
      'price': price,
      'created_at': now.toIso8601String(),
    };
    await db.insert('product_prices', row);
    await UserDataSync.instance.upsert('product_prices', row);
    _byProduct
        .putIfAbsent(productId, () => [])
        .add(
          UserPrice(
            id: id,
            productId: productId,
            mall: mall,
            price: price,
            date: now,
          ),
        );
    notifyListeners();
  }

  Future<void> deletePrice(UserPrice p) async {
    final db = await AppDatabase.instance.database;
    await db.delete('product_prices', where: 'id = ?', whereArgs: [p.id]);
    await UserDataSync.instance.delete('product_prices', p.id);
    _byProduct[p.productId]?.removeWhere((u) => u.id == p.id);
    notifyListeners();
  }
}

// ====================================================== shopping list
class ShoppingItem {
  const ShoppingItem({
    required this.id,
    this.productId,
    required this.name,
    required this.quantity,
    required this.checked,
  });

  final String id;
  final String? productId; // null for a custom item
  final String name;
  final int quantity;
  final bool checked;
}

class ShoppingRepository extends ChangeNotifier {
  ShoppingRepository._() {
    UserDataSync.instance.addCollectionListener('shopping_items', () {
      unawaited(load());
    });
  }
  static final ShoppingRepository instance = ShoppingRepository._();

  List<ShoppingItem> _items = const [];
  List<ShoppingItem> get items => _items;
  int get openCount => _items.where((i) => !i.checked).length;

  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'shopping_items',
      orderBy: 'checked ASC, created_at DESC',
    );
    _items = [
      for (final r in rows)
        ShoppingItem(
          id: r['id'] as String,
          productId: r['product_id'] as String?,
          name: r['name'] as String,
          quantity: r['quantity'] as int,
          checked: (r['checked'] as int) == 1,
        ),
    ];
    notifyListeners();
  }

  Future<void> _insert({String? productId, required String name}) async {
    final db = await AppDatabase.instance.database;
    final existing = _items
        .where(
          (i) =>
              !i.checked &&
              (productId != null
                  ? i.productId == productId
                  : i.name.toLowerCase() == name.toLowerCase()),
        )
        .firstOrNull;
    if (existing != null) {
      await db.update(
        'shopping_items',
        {'quantity': existing.quantity + 1},
        where: 'id = ?',
        whereArgs: [existing.id],
      );
      final rows = await db.query(
        'shopping_items',
        where: 'id = ?',
        whereArgs: [existing.id],
      );
      if (rows.isNotEmpty) {
        await UserDataSync.instance.upsert('shopping_items', rows.first);
      }
    } else {
      final row = <String, Object?>{
        'id': _newId(),
        'product_id': productId,
        'name': name,
        'quantity': 1,
        'checked': 0,
        'created_at': DateTime.now().toIso8601String(),
      };
      await db.insert('shopping_items', row);
      await UserDataSync.instance.upsert('shopping_items', row);
    }
    await load();
  }

  Future<void> addProduct(CatalogProduct p) =>
      _insert(productId: p.id, name: p.name);
  Future<void> addCustom(String name) => _insert(name: name.trim());

  Future<void> setQuantity(String id, int quantity) async {
    final db = await AppDatabase.instance.database;
    if (quantity <= 0) {
      await db.delete('shopping_items', where: 'id = ?', whereArgs: [id]);
      await UserDataSync.instance.delete('shopping_items', id);
    } else {
      await db.update(
        'shopping_items',
        {'quantity': quantity},
        where: 'id = ?',
        whereArgs: [id],
      );
      final rows = await db.query(
        'shopping_items',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (rows.isNotEmpty) {
        await UserDataSync.instance.upsert('shopping_items', rows.first);
      }
    }
    await load();
  }

  Future<void> toggle(String id) async {
    final item = _items.where((i) => i.id == id).firstOrNull;
    if (item == null) return;
    final db = await AppDatabase.instance.database;
    await db.update(
      'shopping_items',
      {'checked': item.checked ? 0 : 1},
      where: 'id = ?',
      whereArgs: [id],
    );
    final rows = await db.query(
      'shopping_items',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isNotEmpty) {
      await UserDataSync.instance.upsert('shopping_items', rows.first);
    }
    await load();
  }

  Future<void> remove(String id) => setQuantity(id, 0);

  Future<void> clearChecked() async {
    final db = await AppDatabase.instance.database;
    final checked = await db.query(
      'shopping_items',
      columns: ['id'],
      where: 'checked = 1',
    );
    await db.delete('shopping_items', where: 'checked = 1');
    for (final row in checked) {
      await UserDataSync.instance.delete('shopping_items', row['id'] as String);
    }
    await load();
  }
}

// ============================================================ posts
class UserPost {
  const UserPost({
    required this.id,
    required this.kind,
    required this.categoryId,
    required this.message,
    this.productId,
    this.mall,
    this.price,
    required this.createdAt,
    required this.likes,
    required this.liked,
  });

  final String id;
  final String kind; // 'deal' or 'discussion'
  final String categoryId; // electronics, groceries, fashion or more
  final String message;
  final String? productId;
  final String? mall;
  final double? price;
  final DateTime createdAt;
  final int likes;
  final bool liked;
}

class PostRepository extends ChangeNotifier {
  PostRepository._() {
    UserDataSync.instance.addCollectionListener('posts', () {
      unawaited(load());
    });
  }
  static final PostRepository instance = PostRepository._();

  List<UserPost> _posts = const [];

  /// Newest first.
  List<UserPost> get posts => _posts;

  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('posts', orderBy: 'created_at DESC');
    _posts = [
      for (final r in rows)
        UserPost(
          id: r['id'] as String,
          kind: r['kind'] as String,
          categoryId: r['category_id'] as String,
          message: r['message'] as String,
          productId: r['product_id'] as String?,
          mall: r['mall'] as String?,
          price: (r['price'] as num?)?.toDouble(),
          createdAt: DateTime.parse(r['created_at'] as String),
          likes: r['likes'] as int,
          liked: (r['liked'] as int) == 1,
        ),
    ];
    notifyListeners();
  }

  Future<void> create({
    required String kind,
    required String categoryId,
    required String message,
    String? productId,
    String? mall,
    double? price,
  }) async {
    final db = await AppDatabase.instance.database;
    final row = <String, Object?>{
      'id': _newId(),
      'kind': kind,
      'category_id': categoryId,
      'message': message,
      'product_id': productId,
      'mall': mall,
      'price': price,
      'created_at': DateTime.now().toIso8601String(),
      'likes': 0,
      'liked': 0,
    };
    await db.insert('posts', row);
    await UserDataSync.instance.upsert('posts', row);
    await load();
  }

  Future<void> toggleLike(UserPost p) async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'posts',
      {'liked': p.liked ? 0 : 1, 'likes': p.likes + (p.liked ? -1 : 1)},
      where: 'id = ?',
      whereArgs: [p.id],
    );
    final rows = await db.query('posts', where: 'id = ?', whereArgs: [p.id]);
    if (rows.isNotEmpty) {
      await UserDataSync.instance.upsert('posts', rows.first);
    }
    await load();
  }

  Future<void> delete(String id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('posts', where: 'id = ?', whereArgs: [id]);
    await UserDataSync.instance.delete('posts', id);
    await load();
  }
}

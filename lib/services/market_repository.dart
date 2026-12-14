import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/market_data.dart';
import 'app_database.dart';
import 'live_price_service.dart';
import 'user_data_sync.dart';
import 'settings_store.dart';
import 'drive_service.dart';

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
  const MallPrice(
    this.mall,
    this.price, {
    this.byUser = false,
    this.isCommunity = false,
    this.date,
    this.isLive = false,
    this.url,
    this.title,
  });

  final String mall;
  final double? price; // null = not sold here
  final bool byUser;
  final bool isCommunity;
  final DateTime? date;

  /// True when the price came from a store check (community price or a store
  /// price the user saved), rather than a catalog estimate.
  final bool isLive;

  /// The store page for this price, when known.
  final String? url;

  /// The store's own title for the product, when known.
  final String? title;

  String get sourceLabel => isLive
      ? (isCommunity ? 'community purchase' : 'saved price')
      : byUser
      ? 'your price'
      : 'sample estimate';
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

  /// True when at least one mall's price came from a live lookup.
  bool get hasLive => prices.any((p) => p.isLive);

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
    // Community and saved prices change the comparison, so refresh listeners.
    LivePriceService.instance.addListener(notifyListeners);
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

  /// Catalog matches ordered by their cheapest currently available offer.
  List<Comparison> searchProducts(String query) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) return [];

    final results = [
      for (final product in kProducts)
        if (product.name.toLowerCase().contains(normalizedQuery))
          compare(product),
    ];
    results.sort((a, b) {
      final aPrice = a.best?.price ?? double.infinity;
      final bPrice = b.best?.price ?? double.infinity;
      final priceOrder = aPrice.compareTo(bPrice);
      return priceOrder != 0
          ? priceOrder
          : a.product.name.compareTo(b.product.name);
    });
    return results;
  }

  /// The comparison for a product.
  ///
  /// Each mall uses, in order of preference: a live price from the store, the
  /// newest price you added, or the bundled sample estimate. Cheapest first.
  Comparison compare(CatalogProduct p) {
    final latest = <String, UserPrice>{};
    for (final u in _byProduct[p.id] ?? const <UserPrice>[]) {
      latest[u.mall] = u; // oldest to newest, so the newest wins
    }
    final live = <String, LivePrice>{};
    for (final l in LivePriceService.instance.pricesFor(p.id)) {
      final current = live[l.mall];
      if (current == null || l.price < current.price) live[l.mall] = l;
    }
    final list = <MallPrice>[
      for (var i = 0; i < kMalls.length; i++)
        if (live[kMalls[i]] != null)
          MallPrice(
            kMalls[i],
            live[kMalls[i]]!.price,
            isLive: true,
            isCommunity: live[kMalls[i]]!.fromUser,
            date: live[kMalls[i]]!.checkedAt,
            url: live[kMalls[i]]!.url,
            title: live[kMalls[i]]!.title,
          )
        else if (latest[kMalls[i]] != null)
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

  /// Shows community and saved prices right away, then re-reads them from
  /// Firestore when the cached copy is older than the cache age.
  Future<void> refreshLivePrices(
    CatalogProduct product, {
    bool force = false,
  }) async {
    final live = LivePriceService.instance;
    if (force || !live.isFresh(product.id)) {
      await live.loadCached(product.id);
    }
  }

  /// Free-text search of other users' shared purchases (Spark-friendly: one
  /// Firestore read, no server work). Returns the cheapest first.
  Future<List<StoreResult>> searchLiveProducts(
    String query, {
    List<String> malls = kMalls,
    bool force = false,
  }) => LivePriceService.instance.searchProducts(
    query,
    malls: malls,
    force: force,
  );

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
    this.authorUid = '',
    this.authorName = '',
    this.imageId,
    this.imageUrl,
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
  final String authorUid;
  final String authorName;
  final String? imageId;
  final String? imageUrl;
}

class PostRepository extends ChangeNotifier {
  PostRepository._() {
    UserDataSync.instance.addCollectionListener('posts', () {
      unawaited(load());
    });
    _publicSubscription = FirebaseAuth.instance.authStateChanges().listen((
      user,
    ) {
      _publicFeedSubscription?.cancel();
      _publicPosts = const [];
      if (user == null) {
        notifyListeners();
        return;
      }
      _publicFeedSubscription = FirebaseFirestore.instance
          .collection('community_posts')
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots()
          .listen(
            (snapshot) {
              _publicPosts = [
                for (final doc in snapshot.docs)
                  UserPost(
                    id: doc.id,
                    kind: doc.data()['kind'] as String? ?? 'discussion',
                    categoryId: doc.data()['categoryId'] as String? ?? 'more',
                    message: doc.data()['message'] as String? ?? '',
                    productId: doc.data()['productId'] as String?,
                    mall: doc.data()['mall'] as String?,
                    price: (doc.data()['price'] as num?)?.toDouble(),
                    createdAt: (doc.data()['createdAt'] as Timestamp).toDate(),
                    likes: (doc.data()['likes'] as num?)?.toInt() ?? 0,
                    liked: false,
                    authorUid: doc.data()['authorUid'] as String? ?? '',
                    authorName: doc.data()['authorName'] as String? ?? 'Member',
                    imageId: doc.data()['imageId'] as String?,
                    imageUrl: doc.data()['imageUrl'] as String?,
                  ),
              ];
              notifyListeners();
            },
            onError: (Object error) {
              debugPrint('Community feed listener failed: $error');
            },
          );
    });
  }
  static final PostRepository instance = PostRepository._();

  List<UserPost> _posts = const [];
  List<UserPost> _publicPosts = const [];
  late final StreamSubscription<User?> _publicSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _publicFeedSubscription;

  /// Newest first.
  List<UserPost> get posts => _posts;
  List<UserPost> get communityPosts => _publicPosts;

  @override
  void dispose() {
    _publicSubscription.cancel();
    _publicFeedSubscription?.cancel();
    super.dispose();
  }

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
          authorUid: r['author_uid'] as String? ?? '',
          authorName: r['author_name'] as String? ?? '',
          imageId: r['image_id'] as String?,
          imageUrl: r['image_url'] as String?,
        ),
    ];
    notifyListeners();
  }

  Future<bool> create({
    required String kind,
    required String categoryId,
    required String message,
    String? productId,
    String? mall,
    double? price,
    String? imageId,
    String? imageUrl,
  }) async {
    final db = await AppDatabase.instance.database;
    final createdAt = DateTime.now();
    final user = FirebaseAuth.instance.currentUser;
    final authorName = user == null
        ? ''
        : (SettingsStore.instance.name.trim().isEmpty
              ? (user.displayName ?? 'PriceSphere member')
              : SettingsStore.instance.name.trim());
    final row = <String, Object?>{
      'id': _newId(),
      'kind': kind,
      'category_id': categoryId,
      'message': message,
      'product_id': productId,
      'mall': mall,
      'price': price,
      'created_at': createdAt.toIso8601String(),
      'likes': 0,
      'liked': 0,
      'author_uid': user?.uid ?? '',
      'author_name': authorName,
      'image_id': imageId,
      'image_url': imageUrl,
    };
    await db.insert('posts', row);
    await UserDataSync.instance.upsert('posts', row);
    if (user != null) {
      final publicPost = FirebaseFirestore.instance
          .collection('community_posts')
          .doc(row['id'] as String);
      final userPost = UserPost(
        id: row['id'] as String,
        kind: kind,
        categoryId: categoryId,
        message: message,
        productId: productId,
        mall: mall,
        price: price,
        createdAt: createdAt,
        likes: 0,
        liked: false,
        authorUid: user.uid,
        authorName: authorName,
        imageId: imageId,
        imageUrl: imageUrl,
      );
      _publicPosts = [
        userPost,
        for (final post in _publicPosts)
          if (post.id != row['id']) post,
      ];
      notifyListeners();
      try {
        await publicPost.set({
          'authorUid': user.uid,
          'authorName': authorName,
          'kind': kind,
          'categoryId': categoryId,
          'message': message,
          'productId': productId,
          'mall': mall,
          'price': price,
          'likes': 0,
          'createdAt': Timestamp.fromDate(createdAt),
          if (imageId != null) 'imageId': imageId,
          if (imageUrl != null) 'imageUrl': imageUrl,
        });
      } catch (error) {
        debugPrint('Community post saved locally; publishing failed: $error');
        await load();
        return false;
      }
    }
    await load();
    return user != null;
  }

  Future<void> toggleLike(String postId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final post = FirebaseFirestore.instance
        .collection('community_posts')
        .doc(postId);
    final like = post.collection('likes').doc(uid);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final postSnapshot = await transaction.get(post);
      final likeSnapshot = await transaction.get(like);
      if (!postSnapshot.exists) {
        throw StateError('This post is no longer available.');
      }
      final count = (postSnapshot.data()?['likes'] as num?)?.toInt() ?? 0;
      if (likeSnapshot.exists) {
        transaction.delete(like);
        transaction.update(post, {'likes': count > 0 ? count - 1 : 0});
      } else {
        transaction.set(like, {
          'userUid': uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
        transaction.update(post, {'likes': count + 1});
      }
    });
  }

  Stream<bool> watchLiked(String postId) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(false);
    return FirebaseFirestore.instance
        .collection('community_posts')
        .doc(postId)
        .collection('likes')
        .doc(uid)
        .snapshots()
        .map((snapshot) => snapshot.exists);
  }

  Future<void> delete(String id) async {
    final publicPost = FirebaseFirestore.instance
        .collection('community_posts')
        .doc(id);
    final snapshot = await publicPost.get();
    final imageId = snapshot.data()?['imageId'] as String?;
    final db = await AppDatabase.instance.database;
    await db.delete('posts', where: 'id = ?', whereArgs: [id]);
    await UserDataSync.instance.delete('posts', id);
    await publicPost.delete();
    if (imageId != null) {
      await DriveService.instance.deleteSharedImage(imageId);
    }
    await load();
  }
}

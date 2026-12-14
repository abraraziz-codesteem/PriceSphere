import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/market_data.dart';
import 'shared_price_repository.dart';

/// One price a store is known to show for a product.
///
/// On the free **Spark** plan there is no server-side scraper (Cloud Functions
/// and Cloud Run need the paid Blaze plan), so prices come from two free
/// sources instead:
///
/// * [fromUser] - the cheapest price another user shared for the product id
///   (`shared_prices`), and
/// * [fromLink] - a store page the user opened once and saved as a reference
///   (kept locally in SharedPreferences).
class LivePrice {
  const LivePrice({
    required this.productId,
    required this.mall,
    required this.price,
    this.title = '',
    this.url = '',
    this.fromUser = false,
    this.fromLink = false,
    this.checkedAt,
  });

  final String productId;
  final String mall;

  /// The store's own title (can differ from the catalog name).
  final String title;
  final double price;
  final String url;
  final bool fromUser;
  final bool fromLink;
  final DateTime? checkedAt;

  ({String id, Map<String, dynamic> data}) toStored() => (
    id: _linkId(productId, mall),
    data: {
      'productId': productId,
      'mall': mall,
      'title': title,
      'price': price,
      'url': url,
      'savedAt': DateTime.now().toIso8601String(),
    },
  );

  static String _linkId(String productId, String mall) =>
      '${productId}__${mall.replaceAll(' ', '_')}';
}

/// A store search result shown on the "Find in stores" screen.
///
/// There is no scraping on Spark, so each row is the user's own purchase
/// (from My Prices / a receipt) or another user's shared purchase for the
/// searched text, plus the store's search page to check the current price.
class StoreResult {
  const StoreResult({
    required this.mall,
    required this.title,
    required this.price,
    required this.url,
    this.fromUser = false,
    this.note,
    this.date,
  });

  final String mall;
  final String title;
  final double price;
  final String url;

  /// By you (your saved price / receipt) vs. by another user.
  final bool fromUser;

  /// e.g. "Your price" or "Shared by another user".
  final String? note;
  final DateTime? date;
}

/// Spark-friendly "live prices": no Cloud Functions, no scraping.
///
/// It merges community-shared prices (Firestore, read for free) with store
/// links the user saved while browsing, and gives the UI a uniform
/// [LivePrice] list. Every call fails soft so estimates always remain.
class LivePriceService extends ChangeNotifier {
  LivePriceService._();
  static final LivePriceService instance = LivePriceService._();

  /// How long a saved store link is trusted before it is shown as stale.
  static const cacheMaxAge = Duration(hours: 6);

  static const _prefsKey = 'store_price_links_v1';

  final Map<String, List<LivePrice>> _links = {};
  final Map<String, List<StoreResult>> _shared = {};
  final Map<String, DateTime> _loadedAt = {};
  final Set<String> _loading = {};
  final Map<String, String> _errors = {};

  /// All known prices for a product (shared by other users + saved links).
  List<LivePrice> pricesFor(String productId) {
    final merged = <String, LivePrice>{};
    final shared = _shared[productId] ?? const <StoreResult>[];
    for (final store in kMalls) {
      final offers = shared.where((s) => s.mall == store).toList();
      if (offers.isEmpty) continue;
      // Keep the purchase date belonging to the cheapest community record.
      final cheapest = offers.reduce((a, b) => a.price <= b.price ? a : b);
      merged[store] = LivePrice(
        productId: productId,
        mall: store,
        price: cheapest.price,
        fromUser: true,
        checkedAt: cheapest.date,
      );
    }
    for (final link in _links[productId] ?? const <LivePrice>[]) {
      final existing = merged[link.mall];
      if (existing == null || link.price < existing.price) {
        merged[link.mall] = link;
      }
    }
    return merged.values.toList();
  }

  /// Store search results for a free-text query (cheapest first).
  List<StoreResult> resultsFor(String query) {
    final key = _queryKey(query);
    return _shared[key] ?? const <StoreResult>[];
  }

  String? errorFor(String key) => _errors[key];

  bool isFetching(String key) => _loading.contains(key);

  DateTime? loadedAt(String key) => _loadedAt[key];

  bool isFresh(String key, {Duration maxAge = cacheMaxAge}) {
    final at = _loadedAt[key];
    return at != null && DateTime.now().difference(at) < maxAge;
  }

  /// Loads the store links saved on this phone.
  Future<void> loadSavedLinks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      for (final line in raw.split('\n')) {
        final parts = line.split('\t');
        if (parts.length < 6) continue;
        final price = double.tryParse(parts[5]);
        if (price == null) continue;
        final link = LivePrice(
          productId: parts[0],
          mall: parts[1],
          title: parts[2],
          url: parts[3],
          fromLink: true,
          price: price,
          checkedAt: DateTime.tryParse(parts[4]),
        );
        _links.putIfAbsent(link.productId, () => []).add(link);
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Could not load saved store links: $e');
    }
  }

  Future<void> saveLink({
    required String productId,
    required String mall,
    required double price,
    String title = '',
    String url = '',
  }) async {
    final link = LivePrice(
      productId: productId,
      mall: mall,
      price: price,
      title: title,
      url: url,
      fromLink: true,
      checkedAt: DateTime.now(),
    );
    _links.putIfAbsent(productId, () => []);
    final list = _links[productId]!;
    list.removeWhere((l) => l.mall == mall);
    list.add(link);
    await _persistLinks();
    notifyListeners();
  }

  Future<void> _persistLinks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lines = <String>[
        for (final list in _links.values)
          for (final l in list)
            [
              l.productId,
              l.mall,
              l.title.replaceAll('\t', ' ').replaceAll('\n', ' '),
              l.url,
              l.checkedAt?.toIso8601String() ?? '',
              l.price.toStringAsFixed(2),
            ].join('\t'),
      ];
      await prefs.setString(_prefsKey, lines.join('\n'));
    } catch (e) {
      debugPrint('Could not save store links: $e');
    }
  }

  // ---------------------------------------------------- community prices

  /// Reads other users' shared prices for a catalog product (Firestore read -
  /// free on Spark). Also fills the free-text cache for its name.
  /// Notifies listeners, but never during the build phase: a widget that
  /// triggers a load from its `build` method would otherwise call
  /// `markNeedsBuild` while the framework is building.
  void _notifyAfterBuild() {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => notifyListeners());
    } else {
      notifyListeners();
    }
  }

  Future<void> loadCached(String productId) async {
    if (Firebase.apps.isEmpty) return;
    if (_loading.contains(productId)) return;
    _loading.add(productId);
    _errors.remove(productId);
    _notifyAfterBuild();
    try {
      final offers = await SharedPriceRepository.instance
          .watchProduct(productId)
          .first
          .timeout(const Duration(seconds: 15));
      _shared[productId] = _toStoreResults(offers);
      _loadedAt[productId] = DateTime.now();
    } catch (e) {
      debugPrint('Community price load failed: $e');
      _errors[productId] = 'Could not load community prices.';
    } finally {
      _loading.remove(productId);
      notifyListeners();
    }
  }

  /// Same as [loadCached]; kept for the API the screens already use.
  Future<void> fetch(String productId, {bool force = false}) =>
      loadCached(productId);

  /// Free-text search: other users' shared purchases matching [query].
  Future<List<StoreResult>> searchProducts(
    String query, {
    List<String> malls = kMalls,
    bool force = false,
  }) async {
    final key = _queryKey(query);
    if (key.isEmpty || Firebase.apps.isEmpty) return const [];
    _loading.add(key);
    _errors.remove(key);
    // Search can start from LiveSearchScreen.initState while Navigator is
    // building the pushed route. Its parent product page listens to this
    // service through MarketRepository, so notify after the frame in that case.
    _notifyAfterBuild();
    try {
      final offers = await SharedPriceRepository.instance
          .searchShared(query)
          .timeout(const Duration(seconds: 15));
      final results =
          _toStoreResults(offers)
              .where((r) => malls.isEmpty || malls.contains(r.mall))
              .toList()
            ..sort((a, b) => a.price.compareTo(b.price));
      _shared[key] = results;
      _loadedAt[key] = DateTime.now();
      return results;
    } catch (e) {
      debugPrint('Shared price search failed: $e');
      _errors[key] = 'Could not search community prices.';
      return _shared[key] ?? const [];
    } finally {
      _loading.remove(key);
      notifyListeners();
    }
  }

  List<StoreResult> _toStoreResults(List<SharedPrice> offers) {
    final sorted = [...offers]..sort((a, b) => a.price.compareTo(b.price));
    return [
      for (final offer in sorted)
        StoreResult(
          mall: offer.store,
          title: offer.productName,
          price: offer.price,
          url: mallSearchUri(offer.store, offer.productName).toString(),
          fromUser: true,
          note: 'Shared by another user',
          date: offer.purchasedAt,
        ),
    ];
  }

  static String _queryKey(String query) =>
      query.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
}

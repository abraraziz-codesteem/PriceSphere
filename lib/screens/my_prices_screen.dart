import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/market_data.dart';
import '../services/price_repository.dart';
import '../services/market_repository.dart';
import '../widgets/ui_kit.dart' show ItemAvatar;
import 'add_price_screen.dart';
import 'compare_prices_screen.dart';
import 'insights_screen.dart';
import 'product_price_history_screen.dart';
import 'profile_screen.dart';

/// An item the user tracks.
class TrackedItem {
  final String name;
  final String image; // asset path
  final double last; // last price paid
  final double change; // percent change, negative = price dropped
  final List<PriceHistoryPoint> history;

  const TrackedItem({
    required this.name,
    required this.image,
    required this.last,
    required this.change,
    this.history = const [],
  });

  String get lastLabel => 'Last: \$${last.toStringAsFixed(2)}';

  String get changeLabel {
    final sign = change >= 0 ? '+' : '−';
    return '$sign${change.abs().toStringAsFixed(1)}%';
  }
}

const List<TrackedItem> kDefaultTrackedItems = [
  TrackedItem(
    name: 'Milk 1L',
    image: 'assets/images/milk.png',
    last: 0,
    change: 0,
  ),
  TrackedItem(
    name: 'Eggs (12)',
    image: 'assets/images/eggs.png',
    last: 0,
    change: 0,
  ),
  TrackedItem(
    name: 'Rice 5kg',
    image: 'assets/images/rice.png',
    last: 0,
    change: 0,
  ),
  TrackedItem(
    name: 'Headphones',
    image: 'assets/images/headphones.png',
    last: 0,
    change: 0,
  ),
];

/// My Prices screen (bottom bar tab).
/// Responsive: the list scrolls, the Add Price button stays pinned above the
/// nav bar, and text scales down instead of overflowing.
class MyPricesScreen extends StatefulWidget {
  final List<TrackedItem> items;

  const MyPricesScreen({super.key, this.items = kDefaultTrackedItems});

  @override
  State<MyPricesScreen> createState() => _MyPricesScreenState();
}

class _RecordedPrice {
  const _RecordedPrice(this.date, this.price, this.store);

  final DateTime date;
  final double price;
  final String store;
}

class _MyPricesScreenState extends State<MyPricesScreen> {
  static const _bg = Color(0xFFFCFCFA);
  static const _ink = Color(0xFF14211B);
  static const _green = Color(0xFF1E7F4F);

  /// The starting items updated with every price the user saved.
  List<TrackedItem> _items = const [];
  int _reloadGeneration = 0;

  @override
  void initState() {
    super.initState();
    PriceRepository.instance.addListener(_onPricesChanged);
    MarketRepository.instance.addListener(_onPricesChanged);
    _reload(refreshMarketPrices: true);
  }

  @override
  void dispose() {
    PriceRepository.instance.removeListener(_onPricesChanged);
    MarketRepository.instance.removeListener(_onPricesChanged);
    super.dispose();
  }

  void _onPricesChanged() {
    unawaited(_reload());
  }

  /// Loads cached prices and items, then refreshes when Firestore syncs.
  Future<void> _reload({bool refreshMarketPrices = false}) async {
    final generation = ++_reloadGeneration;
    if (refreshMarketPrices) await MarketRepository.instance.load();
    final repo = PriceRepository.instance;
    final entries = await repo.load();
    final custom = await repo.loadItems();
    if (!mounted || generation != _reloadGeneration) return;
    setState(
      () => _items = _applyEntries(
        entries,
        custom,
        MarketRepository.instance.allUserPrices,
      ),
    );
  }

  List<TrackedItem> _applyEntries(
    List<PriceEntry> entries,
    List<CustomItem> custom,
    List<UserPrice> catalogPrices,
  ) {
    final namesByKey = <String, String>{};
    final imagesByKey = <String, String>{};
    void addItem(String name, String image) {
      final key = name.trim().toLowerCase();
      if (key.isEmpty) return;
      namesByKey.putIfAbsent(key, () => name);
      if (image.isNotEmpty) imagesByKey.putIfAbsent(key, () => image);
    }

    for (final item in widget.items) {
      addItem(item.name, item.image);
    }
    for (final c in custom) {
      addItem(c.name, c.image ?? '');
    }
    for (final product in kProducts) {
      addItem(product.name, product.image ?? '');
    }

    final pricesByKey = <String, List<_RecordedPrice>>{};
    for (final entry in entries) {
      final key = entry.item.trim().toLowerCase();
      addItem(entry.item, '');
      pricesByKey
          .putIfAbsent(key, () => [])
          .add(_RecordedPrice(entry.date, entry.price, entry.store));
    }
    for (final report in catalogPrices) {
      final product = kProductById[report.productId];
      if (product == null) continue;
      final key = product.name.trim().toLowerCase();
      addItem(product.name, product.image ?? '');
      pricesByKey
          .putIfAbsent(key, () => [])
          .add(_RecordedPrice(report.date, report.price, report.mall));
    }

    final result = <TrackedItem>[];
    for (final entry in pricesByKey.entries) {
      final records = entry.value..sort((a, b) => a.date.compareTo(b.date));
      if (records.isEmpty) continue;
      final latest = records.last;
      final previous = records.length > 1 ? records[records.length - 2] : null;
      final change = previous == null || previous.price == 0
          ? 0.0
          : (latest.price - previous.price) / previous.price * 100;

      result.add(
        TrackedItem(
          name: namesByKey[entry.key] ?? entry.key,
          image: imagesByKey[entry.key] ?? '',
          last: latest.price,
          change: change,
          history: [
            for (final record in records)
              PriceHistoryPoint(
                date: record.date,
                price: record.price,
                store: record.store,
              ),
          ],
        ),
      );
    }
    result.sort((a, b) {
      final aDate = a.history.last.date;
      final bDate = b.history.last.date;
      return bDate.compareTo(aDate);
    });
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.15,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                children: [
                  _topBar(context),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: _segmented(context),
                  ),
                  Expanded(child: _list(context)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(32, 8, 32, 16),
                    child: _addButton(),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: 1, // My Prices
          onTap: (i) {
            if (i == 0) {
              // Home is the first route (onboarding was replaced by it).
              Navigator.of(context).popUntil((route) => route.isFirst);
            } else if (i == 3) {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
            } else if (i == 2) {
              Navigator.of(context).pushNamed('/community');
            }
          },
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          elevation: 12,
          selectedItemColor: _green,
          unselectedItemColor: const Color(0xFF2B2B2B),
          selectedFontSize: 12,
          unselectedFontSize: 12,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.signal_cellular_alt_rounded),
              label: 'My Prices',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.people_outline),
              label: 'Community',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }

  // --------------------------------------------------------------- top bar
  Widget _topBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.chevron_left, size: 34, color: _ink),
          ),
          const Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'My Prices',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 48), // balances the back button
        ],
      ),
    );
  }

  // ------------------------------------------------------------- segmented
  Widget _segmented(BuildContext context) {
    Widget seg(String label, {required bool selected, VoidCallback? onTap}) {
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: selected
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF2FA354), Color(0xFF177A3A)],
                    )
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : _ink,
                  fontSize: 17,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F1EC),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          seg('My Items', selected: true),
          seg(
            'Insights',
            selected: false,
            onTap: () {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const InsightsScreen()));
            },
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ list
  Widget _list(BuildContext context) {
    if (_items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Text(
            'No saved prices yet. Add a price from a product category to start your history.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF6D7478), fontSize: 15),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      itemCount: _items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final item = _items[i];
        return _ItemTile(
          item: item,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ProductPriceHistoryScreen(
                  productName: item.name,
                  currentPrice: item.last,
                  history: item.history,
                  onMarketPricesTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ComparePricesScreen(
                          productName: item.name,
                          productDescription: 'Compare prices across stores',
                          offers: item.name == 'Headphones'
                              ? kDefaultOffers
                              : _sampleOffers(item.last),
                          imageAsset: item.image,
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// SAMPLE store prices around the item's own price, until real market
  /// prices are connected.
  List<StoreOffer> _sampleOffers(double base) {
    const stores = [
      ('Amazon', 'amazon', 0.97),
      ('Walmart', 'walmart', 1.00),
      ('Best Buy', 'bestbuy', 1.03),
      ('Target', 'target', 1.06),
    ];
    return [
      for (final s in stores)
        StoreOffer(
          logo: 'assets/logos/${s.$2}.png',
          store: s.$1,
          price: double.parse((base * s.$3).toStringAsFixed(2)),
        ),
    ];
  }

  // ------------------------------------------------------------ add button
  Widget _addButton() {
    return Container(
      height: 58,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2FA354), Color(0xFF177A3A)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x3322A24C),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: () async {
            final priceItems = _items.isEmpty ? kDefaultTrackedItems : _items;
            final saved = await Navigator.of(context).push<PriceEntry>(
              MaterialPageRoute(
                builder: (_) => AddPriceScreen(
                  items: priceItems,
                  initialItem: priceItems.first,
                ),
              ),
            );
            if (saved != null) _reload(); // show the new price + trend
          },
          child: const Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, color: Colors.white, size: 28),
                  SizedBox(width: 10),
                  Text(
                    'Add Price',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================== item tile
class _ItemTile extends StatelessWidget {
  final TrackedItem item;
  final VoidCallback onTap;

  const _ItemTile({required this.item, required this.onTap});

  // The design shows every change in green. Change _upColor to red if you
  // want price increases to look like a warning.
  static const _upColor = Color(0xFF1E9A3A);
  static const _downColor = Color(0xFF1E9A3A);
  static const _ink = Color(0xFF14211B);

  @override
  Widget build(BuildContext context) {
    final up = item.change >= 0;
    final changeColor = up ? _upColor : _downColor;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFF8F8F4),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                ItemAvatar(name: item.name, image: item.image, size: 60),
                const SizedBox(width: 14),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.name,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.lastLabel,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7F6E7),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        up
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 18,
                        color: changeColor,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        item.changeLabel,
                        maxLines: 1,
                        style: TextStyle(
                          color: changeColor,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, size: 24, color: _ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

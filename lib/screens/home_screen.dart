import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart' hide Thumb;

import '../data/catalog_helpers.dart';
import '../data/market_data.dart';
import 'add_price_screen.dart';
import 'catalog_product_screen.dart';
import 'category_screen.dart';
import '../services/live_price_service.dart';
import '../services/profile_repository.dart';
import '../services/market_repository.dart';
import 'compare_prices_screen.dart';
import 'live_search_screen.dart';
import 'my_prices_screen.dart';
import 'profile_screen.dart';
import '../widgets/live_comparison_card.dart';
import '../widgets/ui_kit.dart';

/// PriceSphere home screen.
class HomeScreen extends StatefulWidget {
  final String userName;

  const HomeScreen({super.key, this.userName = 'Alex'});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _DealBanner {
  const _DealBanner({required this.id, required this.icon, this.image});

  final String id;
  final String? image;
  final IconData icon;
}

class _HomeScreenState extends State<HomeScreen> {
  static const _bg = Color(0xFFFBFBF8);
  static const _ink = Color(0xFF14211B);
  static const _green = Color(0xFF1E7F4F);
  static const _dealBanners = [
    _DealBanner(
      id: 'headphones',
      image: 'assets/images/headphones.png',
      icon: Icons.headphones_rounded,
    ),
    _DealBanner(id: 'beauty', icon: Icons.spa_outlined),
    _DealBanner(id: 'sports', icon: Icons.fitness_center_outlined),
  ];

  int _tab = 0;
  int _dealIndex = 0;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Object? _marketLoadError;
  final Set<String> _liveRequested = {};

  /// Loads community/saved prices (once per search) for the top search results
  /// so the cheapest option can be shown first.
  ///
  /// This is called from uild, so it must not notify listeners synchronously
  /// (that calls markNeedsBuild during build). It only schedules the work after
  /// the current frame, and each product is requested once per search session.
  void _requestLivePricesFor(List<Comparison> matches) {
    if (kIsWeb) return;
    final pending = <CatalogProduct>[
      for (final match in matches.take(3))
        if (_liveRequested.add(match.product.id)) match.product,
    ];
    if (pending.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final product in pending) {
        unawaited(MarketRepository.instance.refreshLivePrices(product));
      }
    });
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning';
    if (h < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadMarketPrices());
  }

  Future<void> _loadMarketPrices() async {
    try {
      await MarketRepository.instance.load();
      if (mounted && _marketLoadError != null) {
        setState(() => _marketLoadError = null);
      }
    } catch (error) {
      if (mounted) setState(() => _marketLoadError = error);
    }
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
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Greeting updates automatically when profile changes.
                    ValueListenableBuilder<ProfileData>(
                      valueListenable: ProfileRepository.instance.profile,
                      builder: (context, profile, child) {
                        return Text(
                          '$_greeting, ${profile.shortName} 👋',
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 18),

                    // Search
                    _searchBar(),
                    if (_searchQuery.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _searchResults(),
                    ] else ...[
                      const SizedBox(height: 20),

                      // Categories
                      _categories(),
                      const SizedBox(height: 24),

                      // Compare / Track
                      Row(
                        children: [
                          Expanded(
                            child: _ActionCard(
                              label: 'Compare\nPrices',
                              color: const Color(0xFFD9F2D6),
                              iconColor: const Color(0xFF1E8E3E),
                              icon: (size, color) =>
                                  Icon(Icons.search, size: size, color: color),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const ComparePricesScreen(),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _ActionCard(
                              label: 'Track\nMy Prices',
                              color: const Color(0xFFFDE8D0),
                              iconColor: const Color(0xFFF28C28),
                              icon: (size, color) => Icon(
                                Icons.signal_cellular_alt_rounded,
                                size: size,
                                color: color,
                              ),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const MyPricesScreen(),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Today's Top Deals
                      _dealsBanner(),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: _bottomNav(),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- search

  Widget _searchBar() {
    return TextField(
      key: const ValueKey('home-product-search'),
      controller: _searchController,
      onChanged: (value) => setState(() => _searchQuery = value),
      decoration: InputDecoration(
        hintText: 'Search for any product...',
        hintStyle: const TextStyle(color: Color(0xFF3A3A3A), fontSize: 15),
        prefixIcon: const Icon(Icons.search, color: _ink),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_searchQuery.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.clear, color: _ink),
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              ),
            IconButton(
              icon: const Icon(Icons.qr_code_scanner, color: _ink),
              tooltip: 'Scan receipt',
              onPressed: _openScanner,
            ),
          ],
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: Color(0xFFE2E2DD)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: _green, width: 1.5),
        ),
      ),
    );
  }

  Widget _searchResults() {
    return ListenableBuilder(
      listenable: MarketRepository.instance,
      builder: (context, _) {
        final matches = MarketRepository.instance.searchProducts(_searchQuery);
        _requestLivePricesFor(matches);
        if (matches.isEmpty) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE2E2DD)),
            ),
            child: const Text(
              'No products found.',
              style: TextStyle(color: Color(0xFF3A3A3A), fontSize: 14),
            ),
          );
        }

        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E2DD)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Sorted by lowest available price',
                        style: TextStyle(
                          color: Color(0xFF3A3A3A),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (!kIsWeb)
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => LiveSearchScreen(
                                initialQuery: _searchQuery,
                              ),
                            ),
                          );
                        },
                        child: const Text('Find in stores'),
                      ),
                  ],
                ),
              ),
              if (_marketLoadError != null)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Could not load your saved prices. Showing catalog estimates.',
                      style: TextStyle(color: Color(0xFF9A4D00), fontSize: 12),
                    ),
                  ),
                ),
              for (var i = 0; i < matches.length; i++) ...[
                Builder(
                  builder: (context) {
                    final comparison = matches[i];
                    final product = comparison.product;
                    final best = comparison.best;
                    final checking = LivePriceService.instance.isFetching(
                      product.id,
                    );
                    return Material(
                      color: Colors.white,
                      child: ListTile(
                        key: ValueKey('home-search-result-${product.id}'),
                        leading: Thumb(
                          image: product.image,
                          icon: product.icon,
                          emoji: emojiForProduct(product),
                          emojiOnly: true,
                          size: 44,
                          tint: product.category?.fg ?? _green,
                        ),
                        title: Text(
                          product.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          best == null
                              ? (product.category?.name ?? '')
                              : '${product.category?.name ?? ''} · '
                                    '${best.mall} · ${best.sourceLabel}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: best == null
                            ? const Icon(Icons.chevron_right, color: _ink)
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (checking) ...[
                                        const SizedBox(
                                          width: 11,
                                          height: 11,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 1.6,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                      ] else if (best.isLive) ...[
                                        const Icon(
                                          Icons.sensors,
                                          size: 13,
                                          color: _green,
                                        ),
                                        const SizedBox(width: 3),
                                      ],
                                      Text(
                                        '\$${best.price!.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          color: _green,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (i == 0)
                                    Text(
                                      best.isLive ? 'Cheapest · checked' : 'Cheapest',
                                      style: const TextStyle(
                                        color: _green,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                CatalogProductScreen(product: product),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                if (i < matches.length - 1)
                  const Divider(height: 1, indent: 68),
              ],
              if (!kIsWeb) ...[
                const Divider(height: 1),
                // Live comparison for the top result: real store prices, cheapest
                // first, plus what other users paid for the same product.
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: LiveComparisonCard(product: matches.first.product),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  // Opens Add Price directly on the Scan Receipt tab.
  void _openScanner() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            AddPriceScreen(items: kDefaultTrackedItems, startInScanMode: true),
      ),
    );
  }

  // ------------------------------------------------------------ categories

  Widget _categories() {
    final cats = <_Category>[
      const _Category(
        'Electronics',
        Icons.laptop_mac_outlined,
        Color(0xFFDCEBFF),
        Color(0xFF1E6FD9),
      ),
      const _Category(
        'Groceries',
        Icons.shopping_cart_outlined,
        Color(0xFFE6F4D9),
        Color(0xFF2E8B3D),
      ),
      const _Category(
        'Fashion',
        Icons.checkroom_outlined,
        Color(0xFFFDE0E2),
        Color(0xFFE23B4B),
      ),
      const _Category(
        'More',
        Icons.grid_view_outlined,
        Color(0xFFFBEBD3),
        Color(0xFFB5651D),
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < cats.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: _CategoryTile(cat: cats[i])),
        ],
      ],
    );
  }

  // ----------------------------------------------------------------- deals

  Widget _dealsBanner() {
    final banner = _dealBanners[_dealIndex];
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final isIncoming = child.key == ValueKey('deal-banner-${banner.id}');
        final position = animation.drive(
          Tween<Offset>(
            begin: isIncoming ? const Offset(1, 0) : Offset.zero,
            end: isIncoming ? Offset.zero : const Offset(-1, 0),
          ).chain(CurveTween(curve: Curves.easeInOut)),
        );
        return ClipRect(
          child: SlideTransition(position: position, child: child),
        );
      },
      child: Container(
        key: ValueKey('deal-banner-${banner.id}'),
        padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xFFD6F0EA), Color(0xFFE4DCF8)],
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              flex: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Text(
                    'Today’s Top Deals',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Real deals shared by the community',
                    style: TextStyle(
                      color: Color(0xFF2B3A33),
                      fontSize: 15,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 5,
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  AspectRatio(
                    aspectRatio: 1.1,
                    child: banner.image == null
                        ? Icon(banner.icon, color: _ink, size: 64)
                        : Image.asset(
                            banner.image!,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) =>
                                Icon(banner.icon, color: _ink, size: 64),
                          ),
                  ),
                  Material(
                    color: Colors.white,
                    shape: const CircleBorder(),
                    elevation: 2,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(
                        () =>
                            _dealIndex = (_dealIndex + 1) % _dealBanners.length,
                      ),
                      child: const Tooltip(
                        message: 'Next deal',
                        child: Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: _ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ bottom nav

  Widget _bottomNav() {
    return BottomNavigationBar(
      currentIndex: _tab,
      onTap: (i) {
        if (i == 1) {
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const MyPricesScreen()));
          return;
        }

        if (i == 2) {
          Navigator.of(context).pushNamed('/community');
          return;
        }

        if (i == 3) {
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
          return;
        }

        setState(() => _tab = i);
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
          activeIcon: Icon(Icons.home_rounded),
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
    );
  }
}

// =========================================================== category tile

class _Category {
  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;

  const _Category(this.label, this.icon, this.bg, this.fg);
}

class _CategoryTile extends StatelessWidget {
  final _Category cat;

  const _CategoryTile({required this.cat});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 0.88,
      child: Material(
        color: cat.bg,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            final id = cat.label.toLowerCase();
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => id == 'more'
                    ? const MoreScreen()
                    : CategoryScreen(
                        category: Cats.byId(id) ?? Cats.electronics,
                      ),
              ),
            );
          },
          child: LayoutBuilder(
            builder: (context, box) {
              final iconSize = (box.maxWidth * 0.42).clamp(22.0, 44.0);

              return Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(cat.icon, size: iconSize, color: cat.fg),
                      SizedBox(height: box.maxWidth * 0.08),
                      SizedBox(
                        width: box.maxWidth - 8,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            cat.label,
                            maxLines: 1,
                            style: const TextStyle(
                              color: Color(0xFF14211B),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ============================================================ action card

class _ActionCard extends StatelessWidget {
  final String label;
  final Color color;
  final Color iconColor;
  final Widget Function(double size, Color color) icon;
  final VoidCallback onTap;

  const _ActionCard({
    required this.label,
    required this.color,
    required this.iconColor,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.05,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, box) {
              final iconSize = (box.maxWidth * 0.26).clamp(30.0, 56.0);
              final fontSize = (box.maxWidth * 0.1).clamp(15.0, 22.0);

              return Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        icon(iconSize, iconColor),
                        SizedBox(height: box.maxWidth * 0.05),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: const Color(0xFF14211B),
                            fontSize: fontSize,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

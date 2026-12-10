import 'package:material_ui/material_ui.dart';

import '../data/catalog_helpers.dart';
import 'price_alerts_screen.dart';
import 'my_prices_screen.dart';
import 'profile_screen.dart';
import '../widgets/mall_details_sheet.dart';

/// One store's price for the product.
class StoreOffer {
  final String logo; // asset path, e.g. assets/logos/amazon.png
  final String store;
  final double price;

  const StoreOffer({
    required this.logo,
    required this.store,
    required this.price,
  });
}

const List<StoreOffer> kDefaultOffers = [
  StoreOffer(logo: 'assets/logos/amazon.png', store: 'Amazon', price: 349.99),
  StoreOffer(logo: 'assets/logos/walmart.png', store: 'Walmart', price: 358.00),
  StoreOffer(
    logo: 'assets/logos/bestbuy.png',
    store: 'Best Buy',
    price: 359.99,
  ),
  StoreOffer(logo: 'assets/logos/target.png', store: 'Target', price: 369.99),
];

/// Compare Prices screen.
/// Responsive: the list scrolls, the button stays pinned above the nav bar,
/// and text scales down instead of overflowing.
class ComparePricesScreen extends StatelessWidget {
  final String productName;
  final String productDescription;
  final String imageAsset;
  final List<StoreOffer> offers;

  const ComparePricesScreen({
    super.key,
    this.productName = 'Sony WH-1000XM5',
    this.productDescription = 'Wireless Noise Cancelling Headphones',
    this.imageAsset = 'assets/images/headphones.png',
    this.offers = kDefaultOffers,
  });

  static const _bg = Color(0xFFFCFCFA);
  static const _ink = Color(0xFF14211B);
  static const _blueGrey = Color(0xFF3C5A78);

  @override
  Widget build(BuildContext context) {
    // Cheapest first; the cheapest one gets the "Best Price" badge.
    final sorted = [...offers]..sort((a, b) => a.price.compareTo(b.price));
    final bestPrice = sorted.isEmpty ? null : sorted.first.price;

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
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _productHeader(),
                          const SizedBox(height: 18),
                          for (final o in sorted) ...[
                            _OfferTile(
                              offer: o,
                              isBest: o.price == bestPrice,
                              onTap: () {
                                final catalog = findProductByName(productName);
                                if (catalog == null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'No details for this product yet',
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                showMallDetails(
                                  context,
                                  product: catalog,
                                  mall: o.store,
                                );
                              },
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: _alertButton(context),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: 0,
          onTap: (i) {
            if (i == 0) {
              // Home is the first route (onboarding was replaced by it).
              Navigator.of(context).popUntil((route) => route.isFirst);
            }
            if (i == 1) {
              // Swap this screen for My Prices so Back goes straight to Home.
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const MyPricesScreen()),
              );
            }
            if (i == 3) {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
            }
            if (i == 2) {
              Navigator.of(context).pushNamed('/community');
            }
          },
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          elevation: 12,
          // No tab is highlighted on this screen, so both colors are the same.
          selectedItemColor: _ink,
          unselectedItemColor: _ink,
          selectedFontSize: 12,
          unselectedFontSize: 12,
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
                  'Compare Prices',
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

  // -------------------------------------------------------- product header
  Widget _productHeader() {
    return LayoutBuilder(
      builder: (context, box) {
        final img = (box.maxWidth * 0.34).clamp(84.0, 150.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: img,
              height: img,
              child: Image.asset(
                imageAsset,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Icon(
                  Icons.headphones_rounded,
                  size: img * 0.6,
                  color: _ink,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    productName,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    productDescription,
                    style: const TextStyle(
                      color: _blueGrey,
                      fontSize: 15,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------- alert button
  Widget _alertButton(BuildContext context) {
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
          onTap: () {
            final cheapest = offers.isEmpty
                ? null
                : offers.map((o) => o.price).reduce((a, b) => a < b ? a : b);
            showCreateAlertSheet(
              context,
              itemName: productName,
              image: imageAsset,
              suggestedTarget: cheapest == null
                  ? null
                  : double.parse((cheapest * 0.95).toStringAsFixed(2)),
            );
          },
          child: const Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.notifications_none_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Set Price Alert',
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

// ============================================================== offer tile
class _OfferTile extends StatelessWidget {
  final StoreOffer offer;
  final bool isBest;
  final VoidCallback onTap;

  const _OfferTile({
    required this.offer,
    required this.isBest,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEFEFEA)),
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Image.asset(
                  offer.logo,
                  width: 40,
                  height: 40,
                  fit: BoxFit.contain,
                  // Shows a store icon until you add the logo file.
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.storefront_outlined,
                    size: 36,
                    color: Color(0xFF14211B),
                  ),
                ),
                const SizedBox(width: 12),
                // Store name (+ badge) shrinks instead of overflowing.
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            offer.store,
                            style: const TextStyle(
                              color: Color(0xFF14211B),
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (isBest) ...[
                            const SizedBox(width: 8),
                            const _BestPriceBadge(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '\$${offer.price.toStringAsFixed(2)}',
                  maxLines: 1,
                  style: const TextStyle(
                    color: Color(0xFF14211B),
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(
                  Icons.chevron_right,
                  size: 24,
                  color: Color(0xFF14211B),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BestPriceBadge extends StatelessWidget {
  const _BestPriceBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF39B24E), Color(0xFF1E9A3A)],
        ),
        border: Border.all(color: const Color(0xFF7CD58B)),
      ),
      child: const Text(
        'Best Price',
        style: TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

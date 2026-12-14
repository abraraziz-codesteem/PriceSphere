import 'package:material_ui/material_ui.dart';

/// The four malls. Every price list below uses this order.
const kMalls = ['Amazon', 'Walmart', 'Best Buy', 'Target'];

String mallLogo(String mall) =>
    'assets/logos/${mall.toLowerCase().replaceAll(' ', '')}.png';

/// Public search pages used by the price scraper (Cloud Function) and by the
/// "Search this store" fallback in the app.
const kMallSearchUrls = <String, String>{
  'Amazon': 'https://www.amazon.com/s?k=',
  'Walmart': 'https://www.walmart.com/search?q=',
  'Best Buy': 'https://www.bestbuy.com/site/searchpage.jsp?st=',
  'Target': 'https://www.target.com/s?searchTerm=',
};

/// The store's search page for [query] (e.g. "Milk 1L").
Uri mallSearchUri(String mall, String query) => Uri.parse(
  '${kMallSearchUrls[mall] ?? kMallSearchUrls['Amazon']!}'
  '${Uri.encodeQueryComponent(query)}',
);

class MarketCategory {
  const MarketCategory(
    this.id,
    this.name,
    this.icon,
    this.bg,
    this.fg, {
    this.parent,
  });

  final String id;
  final String name;
  final IconData icon;
  final Color bg;
  final Color fg;

  /// 'more' for the categories that live on the More screen.
  final String? parent;

  String get topId => parent ?? id;
}

class Cats {
  Cats._();

  static const electronics = MarketCategory(
    'electronics',
    'Electronics',
    Icons.laptop_mac_outlined,
    Color(0xFFDCEBFF),
    Color(0xFF1E6FD9),
  );
  static const groceries = MarketCategory(
    'groceries',
    'Groceries',
    Icons.shopping_cart_outlined,
    Color(0xFFE6F4D9),
    Color(0xFF2E8B3D),
  );
  static const fashion = MarketCategory(
    'fashion',
    'Fashion',
    Icons.checkroom_outlined,
    Color(0xFFFDE0E2),
    Color(0xFFE23B4B),
  );
  static const more = MarketCategory(
    'more',
    'More',
    Icons.grid_view_outlined,
    Color(0xFFFBEBD3),
    Color(0xFFB5651D),
  );

  static const home = MarketCategory(
    'home',
    'Home & Kitchen',
    Icons.kitchen_outlined,
    Color(0xFFE3F2F1),
    Color(0xFF1B8A80),
    parent: 'more',
  );
  static const beauty = MarketCategory(
    'beauty',
    'Beauty',
    Icons.spa_outlined,
    Color(0xFFF8E3F1),
    Color(0xFFC2358A),
    parent: 'more',
  );
  static const sports = MarketCategory(
    'sports',
    'Sports',
    Icons.sports_soccer_outlined,
    Color(0xFFE5E9FB),
    Color(0xFF3F51B5),
    parent: 'more',
  );
  static const toys = MarketCategory(
    'toys',
    'Toys',
    Icons.toys_outlined,
    Color(0xFFFFF0D5),
    Color(0xFFE08A00),
    parent: 'more',
  );

  static const top = [electronics, groceries, fashion, more];
  static const moreList = [home, beauty, sports, toys];

  static MarketCategory? byId(String id) {
    for (final c in [...top, ...moreList]) {
      if (c.id == id) return c;
    }
    return null;
  }
}

class CatalogProduct {
  const CatalogProduct(
    this.id,
    this.name,
    this.categoryId,
    this.icon,
    this.seed, {
    this.image,
    this.searchQuery,
    this.ignoreWords = const [],
  });

  final String id;
  final String name;
  final String categoryId;
  final IconData icon;

  /// SAMPLE starting price per mall, in [kMalls] order. null = not sold there.
  final List<double?> seed;
  final String? image;

  /// Text sent to the price scraper (Cloud Function). Defaults to [name].
  final String? searchQuery;

  /// Extra words the scraper should skip when matching a store result title.
  final List<String> ignoreWords;

  /// Query used to look this product up in the stores.
  String get scraperQuery => searchQuery ?? name;

  MarketCategory? get category => Cats.byId(categoryId);
  String get topCategoryId => category?.topId ?? categoryId;
}

const kProducts = <CatalogProduct>[
  // Electronics
  CatalogProduct(
    'sony-xm5',
    'Sony WH-1000XM5 Headphones',
    'electronics',
    Icons.headphones_outlined,
    [349.99, 358.00, 359.99, 369.99],
    image: 'assets/images/headphones.png',
    searchQuery: 'Sony WH-1000XM5',
    ignoreWords: ['headphone', 'wireless', 'noise', 'cancelling', 'canceling'],
  ),
  CatalogProduct(
    'airpods-pro',
    'Apple AirPods Pro',
    'electronics',
    Icons.earbuds_outlined,
    [189.99, 199.00, 199.99, 197.00],
  ),
  CatalogProduct(
    'samsung-tv-55',
    'Samsung 55" 4K TV',
    'electronics',
    Icons.tv_outlined,
    [449.99, 438.00, 459.99, 469.99],
    searchQuery: 'Samsung 55 inch 4K TV',
    ignoreWords: ['tv', 'inch', 'smart', 'uhd'],
  ),
  CatalogProduct(
    'iphone-15',
    'iPhone 15 128GB',
    'electronics',
    Icons.phone_iphone_outlined,
    [699.00, 729.00, 719.99, 724.00],
  ),
  CatalogProduct(
    'mx-master-3s',
    'Logitech MX Master 3S Mouse',
    'electronics',
    Icons.mouse_outlined,
    [89.99, 99.99, 99.99, 97.99],
    searchQuery: 'Logitech MX Master 3S',
    ignoreWords: ['mouse', 'wireless'],
  ),
  CatalogProduct(
    'jbl-flip-6',
    'JBL Flip 6 Speaker',
    'electronics',
    Icons.speaker_outlined,
    [109.95, 99.99, 119.99, 114.99],
  ),
  // Groceries
  CatalogProduct(
    'milk-1l',
    'Milk 1L',
    'groceries',
    Icons.local_drink_outlined,
    [1.95, 1.89, null, 1.99],
    image: 'assets/images/milk.png',
    searchQuery: 'whole milk 1 liter',
    ignoreWords: ['milk', 'liter', 'litre', '1l'],
  ),
  CatalogProduct(
    'eggs-12',
    'Eggs (12)',
    'groceries',
    Icons.egg_outlined,
    [3.49, 3.29, null, 3.59],
    image: 'assets/images/eggs.png',
    searchQuery: 'large eggs 12 count',
    ignoreWords: ['egg', 'count', 'large'],
  ),
  CatalogProduct(
    'rice-5kg',
    'Rice 5kg',
    'groceries',
    Icons.rice_bowl_outlined,
    [6.99, 6.49, null, 7.29],
    image: 'assets/images/rice.png',
    searchQuery: 'white rice 5 kg bag',
    ignoreWords: ['rice', 'kg', 'white', 'bag'],
  ),
  CatalogProduct(
    'bread-600g',
    'Bread 600g',
    'groceries',
    Icons.bakery_dining_outlined,
    [2.49, 2.29, null, 2.39],
    searchQuery: 'sliced bread 600g',
    ignoreWords: ['bread', 'sliced', '600g'],
  ),
  CatalogProduct(
    'bananas-1kg',
    'Bananas 1kg',
    'groceries',
    Icons.eco_outlined,
    [1.09, 0.89, null, 0.99],
    searchQuery: 'bananas 1 kg',
    ignoreWords: ['banana', 'kg'],
  ),
  CatalogProduct(
    'olive-oil-1l',
    'Olive Oil 1L',
    'groceries',
    Icons.water_drop_outlined,
    [9.99, 8.97, null, 10.49],
    searchQuery: 'extra virgin olive oil 1L',
    ignoreWords: ['olive', 'oil', 'extra', 'virgin'],
  ),
  // Fashion
  CatalogProduct(
    'levis-501',
    "Levi's 501 Jeans",
    'fashion',
    Icons.checkroom_outlined,
    [59.50, 54.99, null, 57.99],
  ),
  CatalogProduct(
    'nike-air-max-90',
    'Nike Air Max 90',
    'fashion',
    Icons.directions_run_outlined,
    [130.00, 125.00, null, 129.99],
  ),
  CatalogProduct(
    'tshirt-3pack',
    'Plain T-Shirt 3-Pack',
    'fashion',
    Icons.dry_cleaning_outlined,
    [24.99, 19.97, null, 22.99],
  ),
  CatalogProduct(
    'hoodie-fleece',
    'Fleece Hoodie',
    'fashion',
    Icons.dry_cleaning_outlined,
    [39.99, 34.99, null, 36.99],
  ),
  CatalogProduct(
    'socks-6pack',
    'Running Socks 6-Pack',
    'fashion',
    Icons.checkroom_outlined,
    [14.99, 12.98, null, 13.99],
  ),
  CatalogProduct(
    'backpack-25l',
    'Backpack 25L',
    'fashion',
    Icons.backpack_outlined,
    [44.99, 39.97, null, 42.99],
  ),
  // More: Home & Kitchen
  CatalogProduct(
    'air-fryer-5l',
    'Air Fryer 5L',
    'home',
    Icons.kitchen_outlined,
    [89.99, 79.00, 99.99, 84.99],
  ),
  CatalogProduct(
    'coffee-maker',
    'Drip Coffee Maker',
    'home',
    Icons.coffee_maker_outlined,
    [69.99, 64.88, 74.99, 69.99],
  ),
  CatalogProduct(
    'robot-vacuum',
    'Robot Vacuum',
    'home',
    Icons.cleaning_services_outlined,
    [249.99, 229.00, 259.99, 239.99],
  ),
  // More: Beauty
  CatalogProduct(
    'face-cream',
    'Face Moisturiser 50ml',
    'beauty',
    Icons.spa_outlined,
    [18.99, 16.97, null, 17.99],
  ),
  CatalogProduct(
    'shampoo-400',
    'Shampoo 400ml',
    'beauty',
    Icons.clean_hands_outlined,
    [6.99, 5.97, null, 6.49],
  ),
  CatalogProduct(
    'perfume-50ml',
    'Perfume 50ml',
    'beauty',
    Icons.local_florist_outlined,
    [59.00, 54.50, null, 57.99],
  ),
  // More: Sports
  CatalogProduct(
    'yoga-mat',
    'Yoga Mat',
    'sports',
    Icons.self_improvement_outlined,
    [24.99, 19.88, null, 22.99],
  ),
  CatalogProduct(
    'dumbbell-set',
    'Dumbbell Set 20kg',
    'sports',
    Icons.fitness_center_outlined,
    [79.99, 74.00, null, 84.99],
  ),
  CatalogProduct(
    'water-bottle',
    'Steel Water Bottle',
    'sports',
    Icons.water_drop_outlined,
    [19.99, 17.97, null, 18.99],
  ),
  // More: Toys
  CatalogProduct(
    'lego-set',
    'Building Blocks Set',
    'toys',
    Icons.extension_outlined,
    [49.99, 44.97, null, 47.99],
  ),
  CatalogProduct(
    'board-game',
    'Family Board Game',
    'toys',
    Icons.casino_outlined,
    [24.99, 22.00, null, 21.99],
  ),
  CatalogProduct('plush-bear', 'Plush Bear', 'toys', Icons.toys_outlined, [
    14.99,
    12.88,
    null,
    13.99,
  ]),
];

final Map<String, CatalogProduct> kProductById = {
  for (final p in kProducts) p.id: p,
};

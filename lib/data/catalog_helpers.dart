import 'market_data.dart';

/// Emoji avatar of every catalog product. An emoji always matches the
/// product (socks show 🧦, not a hanger icon).
const Map<String, String> kProductEmoji = {
  // Electronics
  'sony-xm5': '🎧',
  'airpods-pro': '🎵',
  'samsung-tv-55': '📺',
  'iphone-15': '📱',
  'mx-master-3s': '🖱️',
  'jbl-flip-6': '🔊',
  // Groceries
  'milk-1l': '🥛',
  'eggs-12': '🥚',
  'rice-5kg': '🍚',
  'bread-600g': '🍞',
  'bananas-1kg': '🍌',
  'olive-oil-1l': '🫒',
  // Fashion
  'levis-501': '👖',
  'nike-air-max-90': '👟',
  'tshirt-3pack': '👕',
  'hoodie-fleece': '🧥',
  'socks-6pack': '🧦',
  'backpack-25l': '🎒',
  // Home & Kitchen
  'air-fryer-5l': '🍳',
  'coffee-maker': '☕',
  'robot-vacuum': '🧹',
  // Beauty
  'face-cream': '🫧',
  'shampoo-400': '🧴',
  'perfume-50ml': '🌸',
  // Sports
  'yoga-mat': '🧘',
  'dumbbell-set': '🏋️',
  'water-bottle': '🥤',
  // Toys
  'lego-set': '🧱',
  'board-game': '🎲',
  'plush-bear': '🧸',
};

/// Words in an item name -> emoji. The first match wins, so the specific
/// ones come first. Used for items you add yourself.
const List<(String, String)> _emojiWords = [
  ('air max', '👟'),
  ('coffee maker', '☕'),
  ('board game', '🎲'),
  ('water bottle', '🥤'),
  ('olive oil', '🫒'),
  ('ice cream', '🍦'),
  ('face wash', '🫧'),
  ('facewash', '🫧'),
  ('face cream', '🫧'),
  // Electronics
  ('headphone', '🎧'),
  ('airpod', '🎵'),
  ('earbud', '🎵'),
  ('tv', '📺'),
  ('laptop', '💻'),
  ('iphone', '📱'),
  ('phone', '📱'),
  ('tablet', '📱'),
  ('mouse', '🖱️'),
  ('keyboard', '⌨️'),
  ('speaker', '🔊'),
  ('camera', '📷'),
  ('watch', '⌚'),
  ('charger', '🔌'),
  // Fashion
  ('sock', '🧦'),
  ('jean', '👖'),
  ('denim', '👖'),
  ('sneaker', '👟'),
  ('shoe', '👟'),
  ('trainer', '👟'),
  ('shirt', '👕'),
  ('hoodie', '🧥'),
  ('jacket', '🧥'),
  ('coat', '🧥'),
  ('backpack', '🎒'),
  ('dress', '👗'),
  // Groceries
  ('milk', '🥛'),
  ('yogurt', '🥛'),
  ('egg', '🥚'),
  ('rice', '🍚'),
  ('bread', '🍞'),
  ('banana', '🍌'),
  ('apple', '🍎'),
  ('tomato', '🍅'),
  ('potato', '🥔'),
  ('onion', '🧅'),
  ('carrot', '🥕'),
  ('chicken', '🍗'),
  ('beef', '🥩'),
  ('meat', '🥩'),
  ('fish', '🐟'),
  ('cheese', '🧀'),
  ('butter', '🧈'),
  ('oil', '🫒'),
  ('sugar', '🍬'),
  ('coffee', '☕'),
  ('tea', '🍵'),
  ('juice', '🧃'),
  ('orange', '🍊'),
  ('lemon', '🍋'),
  ('cereal', '🥣'),
  ('pasta', '🍝'),
  ('chocolate', '🍫'),
  ('cookie', '🍪'),
  ('biscuit', '🍪'),
  ('flour', '🌾'),
  ('water', '💧'),
  // Home, beauty, sports, toys
  ('fryer', '🍳'),
  ('vacuum', '🧹'),
  ('blender', '🥤'),
  ('perfume', '🌸'),
  ('shampoo', '🧴'),
  ('cream', '🧴'),
  ('lotion', '🧴'),
  ('soap', '🧼'),
  ('toothpaste', '🦷'),
  ('yoga', '🧘'),
  ('dumbbell', '🏋️'),
  ('ball', '⚽'),
  ('bottle', '🥤'),
  ('lego', '🧱'),
  ('block', '🧱'),
  ('plush', '🧸'),
  ('bear', '🧸'),
  ('toy', '🧸'),
];

/// Emoji for any item name, e.g. "Running Socks" -> 🧦.
/// Whole words only, so "Toilet paper" is not mistaken for "oil".
String emojiFor(String name, {String? categoryId}) {
  final n = name.toLowerCase();
  final words = n
      .split(RegExp(r'[^a-z0-9]+'))
      .where((w) => w.isNotEmpty)
      .toList();

  for (final (rule, emoji) in _emojiWords) {
    final hit = rule.contains(' ')
        ? n.contains(rule)
        : words.any((w) => w == rule || w == '${rule}s' || w == '${rule}es');
    if (hit) return emoji;
  }

  switch (categoryId) {
    case 'electronics':
      return '🔌';
    case 'groceries':
      return '🛒';
    case 'fashion':
      return '👕';
    case 'home':
      return '🏠';
    case 'beauty':
      return '💄';
    case 'sports':
      return '⚽';
    case 'toys':
      return '🧸';
    default:
      return '🛍️';
  }
}

/// Emoji of a catalog product.
String emojiForProduct(CatalogProduct p) =>
    kProductEmoji[p.id] ?? emojiFor(p.name, categoryId: p.topCategoryId);

/// Finds the catalog product that matches a name like "Sony WH-1000XM5"
/// or "Milk 1L". Returns null if there is none.
CatalogProduct? findProductByName(String name) {
  final n = name.trim().toLowerCase();
  if (n.isEmpty) return null;
  for (final p in kProducts) {
    final pn = p.name.toLowerCase();
    if (pn == n || pn.contains(n) || n.contains(pn)) return p;
  }
  return null;
}

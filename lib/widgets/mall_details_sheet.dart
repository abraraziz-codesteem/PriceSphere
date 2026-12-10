import 'package:material_ui/material_ui.dart' hide Thumb;

import '../data/catalog_helpers.dart';
import '../data/market_data.dart';
import '../screens/price_alerts_screen.dart';
import '../services/market_repository.dart';
import '../utils/format.dart';
import 'ui_kit.dart';

/// Opens the details of one mall's price for a product.
/// Call it when a mall row in a comparison list is tapped:
/// `showMallDetails(context, product: product, mall: 'Walmart')`.
Future<void> showMallDetails(
  BuildContext context, {
  required CatalogProduct product,
  required String mall,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) =>
        _MallDetailsSheet(product: product, mall: mall, rootContext: context),
  );
}

class _MallDetailsSheet extends StatelessWidget {
  const _MallDetailsSheet({
    required this.product,
    required this.mall,
    required this.rootContext,
  });

  final CatalogProduct product;
  final String mall;
  final BuildContext rootContext;

  Widget _line(String label, String value, {Color color = kInk}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: const TextStyle(color: kMuted, fontSize: 14),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: color,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = MarketRepository.instance;
    final cmp = repo.compare(product);
    final entry = cmp.prices.where((m) => m.mall == mall).firstOrNull;
    final price = entry?.price;
    final best = cmp.best;
    final worst = cmp.worst;
    final available = cmp.available;
    final isBest = best != null && best.mall == mall;
    final rank = available.indexWhere((m) => m.mall == mall) + 1;
    final mine = repo
        .userPrices(product.id)
        .where((u) => u.mall == mall)
        .take(5)
        .toList();

    var aboveBest = 0.0;
    var aboveBestPct = 0.0;
    var belowWorst = 0.0;
    if (price != null && best != null && best.price != null) {
      aboveBest = price - best.price!;
      if (best.price! > 0) aboveBestPct = aboveBest / best.price! * 100;
    }
    if (price != null && worst != null && worst.price != null) {
      belowWorst = worst.price! - price;
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                MallLogo(mall, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: kInk,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${emojiForProduct(product)}  ${product.name}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: kMuted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                if (isBest) ...[
                  const SizedBox(width: 8),
                  const Pill('Best Price'),
                ],
              ],
            ),
            const SizedBox(height: 14),
            Text(
              price == null ? 'Not sold here' : money(price),
              style: const TextStyle(
                color: kInk,
                fontSize: 34,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              entry != null && entry.byUser
                  ? 'Added by you · ${formatDate(entry.date!)}'
                  : 'Sample price, not a live store price',
              style: const TextStyle(color: kMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            if (price != null) ...[
              _line(
                'Where it ranks',
                rank == 0 ? '-' : '#$rank of ${available.length} malls',
              ),
              _line(
                'Compared with the cheapest',
                isBest
                    ? 'This is the cheapest'
                    : '+${money(aboveBest)} (+${aboveBestPct.toStringAsFixed(1)}%)'
                          ' vs ${best?.mall}',
                color: isBest ? kGreen : const Color(0xFFE08A00),
              ),
              if (!isBest && worst != null && worst.mall != mall)
                _line(
                  'Compared with the dearest',
                  'Saves ${money(belowWorst)} vs ${worst.mall}',
                ),
              if (!isBest && worst != null && worst.mall == mall)
                _line(
                  'Compared with the dearest',
                  'This is the most expensive',
                  color: const Color(0xFFD32F2F),
                ),
            ],
            const Divider(height: 1),
            const SizedBox(height: 12),
            Text(
              'Your prices at $mall',
              style: const TextStyle(
                color: kInk,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            if (mine.isEmpty)
              const Text(
                'You have not added a price for this mall yet.',
                style: TextStyle(color: kMuted, fontSize: 13.5),
              )
            else
              for (final u in mine)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          formatDate(u.date),
                          style: const TextStyle(color: kMuted, fontSize: 13.5),
                        ),
                      ),
                      Text(
                        money(u.price),
                        style: const TextStyle(
                          color: kInk,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: GreenButton(
                    label: 'Shopping List',
                    icon: Icons.playlist_add,
                    outlined: true,
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(rootContext);
                      Navigator.of(context).pop();
                      await ShoppingRepository.instance.addProduct(product);
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            '${product.name} added to your shopping list',
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GreenButton(
                    label: 'Set Alert',
                    icon: Icons.notifications_none_rounded,
                    outlined: true,
                    onPressed: () {
                      Navigator.of(context).pop();
                      if (!rootContext.mounted) return;
                      showCreateAlertSheet(
                        rootContext,
                        itemName: product.name,
                        image: product.image,
                        suggestedTarget: best?.price == null
                            ? null
                            : double.parse(
                                (best!.price! * 0.95).toStringAsFixed(2),
                              ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

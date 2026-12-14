import 'package:material_ui/material_ui.dart' hide Thumb;

import '../data/market_data.dart';
import '../services/live_price_service.dart';
import '../services/market_repository.dart';
import '../services/shared_price_repository.dart';
import '../utils/format.dart';
import 'ui_kit.dart';

/// Real store prices for [product], cheapest first, with the source of every
/// price and - when other users chose to share their purchases - what they paid
/// for the same product.
///
/// Used under the Home search results so the cheapest option is always the
/// first thing the user sees.
class LiveComparisonCard extends StatefulWidget {
  const LiveComparisonCard({super.key, required this.product});

  final CatalogProduct product;

  @override
  State<LiveComparisonCard> createState() => _LiveComparisonCardState();
}

class _LiveComparisonCardState extends State<LiveComparisonCard> {
  @override
  void initState() {
    super.initState();
    LivePriceService.instance.addListener(_onLiveChanged);
    // Show whatever was cached first, then refresh when it is stale.
    // Deferred to after the first frame so no listener is notified during
    // build (which would throw "markNeedsBuild during build").
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) MarketRepository.instance.refreshLivePrices(widget.product);
    });
  }

  @override
  void dispose() {
    LivePriceService.instance.removeListener(_onLiveChanged);
    super.dispose();
  }

  void _onLiveChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _refresh() async {
    await MarketRepository.instance.refreshLivePrices(
      widget.product,
      force: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cmp = MarketRepository.instance.compare(widget.product);
    final live = LivePriceService.instance;
    final best = cmp.best;
    final checking = live.isFetching(widget.product.id);
    final loadedAt = live.loadedAt(widget.product.id);
    final error = live.errorFor(widget.product.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Best live price: ${widget.product.name}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: kInk,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh live prices',
              visualDensity: VisualDensity.compact,
              onPressed: checking ? null : _refresh,
              icon: checking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, size: 20, color: kInk),
            ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              error,
              style: const TextStyle(color: Color(0xFF9A4D00), fontSize: 12),
            ),
          ),
        if (loadedAt != null)
          Text(
            cmp.hasLive
                ? 'Community prices checked ${formatDate(loadedAt)} Â· cheapest first'
                : 'Catalog estimates (community check ${formatDate(loadedAt)})',
            style: const TextStyle(color: kMuted, fontSize: 11.5),
          ),
        const SizedBox(height: 6),
        for (final m in cmp.available)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                MallLogo(m.mall, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    m.mall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: kInk,
                      fontSize: 13.5,
                      fontWeight: m == best ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                ),
                Pill(
                  m == best
                      ? 'Cheapest'
                      : m.isLive
                      ? (m.isCommunity ? 'Community' : 'Saved')
                      : m.byUser
                      ? 'Yours'
                      : 'Est.',
                  bg: m == best
                      ? const Color(0xFFE2F4E6)
                      : m.isLive
                      ? const Color(0xFFDCEEFF)
                      : const Color(0xFFF1F1EC),
                  fg: m == best
                      ? kGreen
                      : m.isLive
                      ? const Color(0xFF1E6FD9)
                      : kMuted,
                ),
                const SizedBox(width: 8),
                Text(
                  money(m.price!),
                  style: TextStyle(
                    color: m == best ? kGreen : kInk,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        _OtherUsersPrices(product: widget.product),
      ],
    );
  }
}

/// What other signed-in users paid for the same product (only users who turned
/// on "Share purchase prices" appear here).
class _OtherUsersPrices extends StatelessWidget {
  const _OtherUsersPrices({required this.product});

  final CatalogProduct product;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SharedPrice>>(
      stream: SharedPriceRepository.instance.watchProduct(product.id),
      builder: (context, snapshot) {
        final offers = snapshot.data ?? const <SharedPrice>[];
        if (offers.isEmpty || snapshot.hasError) return const SizedBox.shrink();
        final lowest = offers.first; // already sorted by price
        final highest = offers.last;
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF2F8F3),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.people_outline, size: 18, color: kGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    offers.length == 1
                        ? 'Another user paid ${money(lowest.price)} at ${lowest.store}'
                        : '${offers.length} other users paid ${money(lowest.price)}â€“'
                              '${money(highest.price)} (lowest at ${lowest.store})',
                    style: const TextStyle(color: kInk, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

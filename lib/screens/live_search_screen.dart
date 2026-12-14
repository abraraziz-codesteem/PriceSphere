import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart' hide Thumb;
import 'package:url_launcher/url_launcher.dart';

import '../data/catalog_helpers.dart';
import '../data/market_data.dart';
import '../services/live_price_service.dart';
import '../services/market_repository.dart';
import '../widgets/ui_kit.dart';

/// "Find in stores" - works on the free Spark plan, with no server functions.
///
/// It combines three free things:
///  * your own purchases for the product (from My Prices / receipts),
///  * other users' shared purchases for the text you search,
///  * the store's real search page, opened in the browser to confirm the price.
/// After checking a store the user can save that price as a reference.
class LiveSearchScreen extends StatefulWidget {
  const LiveSearchScreen({super.key, required this.initialQuery, this.mall});

  final String initialQuery;

  /// When set, only this store is offered (used from the product page).
  final String? mall;

  @override
  State<LiveSearchScreen> createState() => _LiveSearchScreenState();
}

class _LiveSearchScreenState extends State<LiveSearchScreen> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialQuery,
  );
  late String _query = widget.initialQuery;

  List<StoreResult> _results = const [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.trim().isNotEmpty) _search(widget.initialQuery);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search(String raw) async {
    final query = raw.trim();
    if (query.length < 2) return;
    setState(() {
      _loading = true;
      _error = null;
      _query = query;
    });
    try {
      final results = await MarketRepository.instance.searchLiveProducts(
        query,
        malls: widget.mall == null ? kMalls : [widget.mall!],
      );
      if (!mounted) return;
      setState(() {
        _results = results;
        if (results.isEmpty) _error = 'No community prices for "$query" yet.';
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not search: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the store page')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final malls = widget.mall == null ? kMalls : [widget.mall!];
    final product = findProductByName(_query);
    return ScreenFrame(
      title: widget.mall == null ? 'Find in stores' : 'Search ${widget.mall}',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          TextField(
            key: const ValueKey('live-search-field'),
            controller: _controller,
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
            decoration: InputDecoration(
              hintText: 'e.g. Sony WH-1000XM5',
              prefixIcon: const Icon(Icons.search, color: kInk),
              suffixIcon: IconButton(
                tooltip: 'Search',
                onPressed: _loading ? null : () => _search(_controller.text),
                icon: const Icon(Icons.arrow_forward, color: kGreen),
              ),
              filled: true,
              fillColor: Colors.white,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: const BorderSide(color: Color(0xFFE2E2DD)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: const BorderSide(color: kGreen, width: 1.5),
              ),
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                _error!,
                style: const TextStyle(color: Color(0xFF9A4D00), fontSize: 13),
              ),
            ),
          if (_results.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Bought by other users · cheapest first',
              style: TextStyle(
                color: kInk,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _results.length; i++)
              _ResultTile(
                result: _results[i],
                isCheapest: i == 0,
                onOpenStore: () => _open(_results[i].url),
              ),
          ],
          const SizedBox(height: 16),
          const Text(
            'Open the store to see its current price',
            style: TextStyle(
              color: kInk,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          for (final mall in malls)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SoftCard(
                onTap: () => _open(mallSearchUri(mall, _query).toString()),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    MallLogo(mall, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Search "$_query" at $mall',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: kInk,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Icon(Icons.open_in_new, size: 16, color: kMuted),
                  ],
                ),
              ),
            ),
          if (product != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.save_alt),
              label: Text('Save the price you see for ${product.name}'),
              onPressed: () => _savePrice(product),
            ),
          ],
          if (kIsWeb)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'Store links open in a new browser tab on the web.',
                style: TextStyle(color: kMuted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _savePrice(CatalogProduct product) async {
    final mall = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in widget.mall == null ? kMalls : [widget.mall!])
              ListTile(
                leading: MallLogo(m, size: 28),
                title: Text(m),
                onTap: () => Navigator.pop(ctx, m),
              ),
          ],
        ),
      ),
    );
    if (mall == null || !mounted) return;
    final price = await promptText(
      context,
      title: 'Price at $mall',
      keyboard: const TextInputType.numberWithOptions(decimal: true),
    );
    final value = double.tryParse((price ?? '').replaceAll(',', '.'));
    if (value == null || value <= 0 || !mounted) return;
    await LivePriceService.instance.saveLink(
      productId: product.id,
      mall: mall,
      price: value,
      title: product.name,
      url: mallSearchUri(mall, product.scraperQuery).toString(),
    );
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Saved ${money(value)} at $mall')));
    }
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.result,
    required this.isCheapest,
    required this.onOpenStore,
  });

  final StoreResult result;
  final bool isCheapest;
  final VoidCallback onOpenStore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SoftCard(
        onTap: onOpenStore,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            MallLogo(result.mall, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: kInk,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${result.mall} · ${result.note ?? 'Community price'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: kMuted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  money(result.price),
                  style: TextStyle(
                    color: isCheapest ? kGreen : kInk,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (isCheapest)
                  const Text(
                    'Cheapest',
                    style: TextStyle(
                      color: kGreen,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const Icon(Icons.open_in_new, size: 16, color: kMuted),
          ],
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart' hide Thumb;

import '../widgets/mall_details_sheet.dart';
import '../data/market_data.dart';
import '../services/alert_repository.dart';
import '../services/market_repository.dart';
import '../services/settings_store.dart';
import '../utils/format.dart';
import '../widgets/compose_post_sheet.dart';
import '../widgets/ui_kit.dart';
import 'price_alerts_screen.dart';
import '../data/catalog_helpers.dart';

/// One product: every mall's price, the differences, and the actions.
class CatalogProductScreen extends StatelessWidget {
  const CatalogProductScreen({super.key, required this.product});

  final CatalogProduct product;

  Widget _heading(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
    child: Text(
      t,
      style: const TextStyle(
        color: kInk,
        fontSize: 17,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ScreenFrame(
      title: product.name,
      child: ListenableBuilder(
        listenable: MarketRepository.instance,
        builder: (context, _) {
          final repo = MarketRepository.instance;
          final cmp = repo.compare(product);
          final mine = repo.userPrices(product.id);
          final best = cmp.best;
          final worst = cmp.worst;
          final tint = product.category?.fg ?? kGreen;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              SoftCard(
                child: Row(
                  children: [
                    Thumb(
                      image: product.image,
                      icon: product.icon,
                      emoji: emojiForProduct(product),
                      emojiOnly: true,
                      size: 88,
                      tint: tint,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.category?.name ?? '',
                            style: const TextStyle(color: kMuted, fontSize: 13),
                          ),
                          const SizedBox(height: 6),
                          if (best != null) ...[
                            const Text(
                              'Best price',
                              style: TextStyle(color: kMuted, fontSize: 12),
                            ),
                            Text(
                              money(best.price!),
                              style: const TextStyle(
                                color: kGreen,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'at ${best.mall}',
                              style: const TextStyle(color: kInk, fontSize: 14),
                            ),
                          ] else
                            const Text(
                              'No prices yet',
                              style: TextStyle(color: kMuted),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (best != null && worst != null && cmp.saving > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                  child: Text(
                    'Choosing ${best.mall} instead of ${worst.mall} saves you '
                    '${money(cmp.saving)} (${cmp.savingPercent.toStringAsFixed(1)}%).',
                    style: const TextStyle(
                      color: kInk,
                      fontSize: 14,
                      height: 1.35,
                    ),
                  ),
                ),
              _heading('Prices by mall'),
              for (final m in cmp.prices)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _MallRow(
                    price: m,
                    best: best,
                    worst: worst,
                    onTap: m.price == null
                        ? null
                        : () => showMallDetails(
                            context,
                            product: product,
                            mall: m.mall,
                          ),
                  ),
                ),
              const SizedBox(height: 8),
              GreenButton(
                label: 'Add Price',
                icon: Icons.add,
                onPressed: () => showAddPriceSheet(context, product),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: GreenButton(
                      label: 'Shopping List',
                      icon: Icons.playlist_add,
                      outlined: true,
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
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
                      onPressed: () => showCreateAlertSheet(
                        context,
                        itemName: product.name,
                        image: product.image,
                        suggestedTarget: best == null
                            ? null
                            : double.parse(
                                (best.price! * 0.95).toStringAsFixed(2),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              GreenButton(
                label: 'Share this deal',
                icon: Icons.ios_share_rounded,
                outlined: true,
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final posted = await showComposePostSheet(
                    context,
                    product: product,
                    mall: best?.mall,
                  );
                  if (posted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Posted to Community')),
                    );
                  }
                },
              ),
              if (mine.isNotEmpty) ...[
                _heading('Prices you added'),
                SoftCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      for (final u in mine.take(8))
                        Row(
                          children: [
                            MallLogo(u.mall, size: 24),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${u.mall} · ${formatDate(u.date)}',
                                style: const TextStyle(
                                  color: kMuted,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Text(
                              money(u.price),
                              style: const TextStyle(
                                color: kInk,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            IconButton(
                              onPressed: () => repo.deletePrice(u),
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 20,
                                color: kMuted,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _MallRow extends StatelessWidget {
  const _MallRow({
    required this.price,
    required this.best,
    required this.worst,
    this.onTap,
  });

  final MallPrice price;
  final MallPrice? best;
  final MallPrice? worst;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = price.price;
    if (p == null) {
      return SoftCard(
        color: const Color(0xFFF6F6F2),
        child: Row(
          children: [
            Opacity(opacity: 0.5, child: MallLogo(price.mall)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                price.mall,
                style: const TextStyle(color: kMuted, fontSize: 16),
              ),
            ),
            const Text(
              'Not sold here',
              style: TextStyle(color: kMuted, fontSize: 13),
            ),
          ],
        ),
      );
    }

    final isBest = best != null && price.mall == best!.mall;
    final diff = best == null ? 0.0 : p - best!.price!;
    final pct = (best == null || best!.price == 0)
        ? 0.0
        : diff / best!.price! * 100;
    final ratio = (worst == null || worst!.price == 0)
        ? 1.0
        : p / worst!.price!;
    final color = isBest ? kGreen : const Color(0xFFE08A00);

    return SoftCard(
      onTap: onTap,
      child: Column(
        children: [
          Row(
            children: [
              MallLogo(price.mall),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            price.mall,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: kInk,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (isBest) ...[
                          const SizedBox(width: 8),
                          const Pill('Best Price'),
                        ],
                      ],
                    ),
                    if (price.byUser)
                      Text(
                        'Added by you · ${formatDate(price.date!)}',
                        style: const TextStyle(color: kMuted, fontSize: 12),
                      ),
                  ],
                ),
              ),
              Text(
                money(p),
                style: const TextStyle(
                  color: kInk,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: const Color(0xFFEDEFEA),
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                isBest
                    ? 'Lowest'
                    : '+${money(diff)} (+${pct.toStringAsFixed(1)}%)',
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Lets the user add a price they saw at a mall.
Future<void> showAddPriceSheet(
  BuildContext context,
  CatalogProduct product,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _AddPriceSheet(product: product),
  );
  if (message != null) messenger.showSnackBar(SnackBar(content: Text(message)));
}

class _AddPriceSheet extends StatefulWidget {
  const _AddPriceSheet({required this.product});

  final CatalogProduct product;

  @override
  State<_AddPriceSheet> createState() => _AddPriceSheetState();
}

class _AddPriceSheetState extends State<_AddPriceSheet> {
  late String _mall = SettingsStore.instance.defaultMall;
  final _price = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final price = double.tryParse(_price.text.replaceAll(',', '.').trim());
    if (price == null || price <= 0) {
      setState(() => _error = 'Enter a price above 0');
      return;
    }
    setState(() => _busy = true);
    try {
      await MarketRepository.instance.addPrice(widget.product.id, _mall, price);
      final hits = await AlertRepository.instance.evaluate(
        item: widget.product.name,
        price: price,
        store: _mall,
        date: DateTime.now(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        'Price saved: ${money(price)} at $_mall'
        '${hits.isEmpty ? '' : '\nYour price alert was reached!'}',
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not save: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Add a price for ${widget.product.name}',
              style: const TextStyle(
                color: kInk,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Mall',
              style: TextStyle(
                color: kMuted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final m in kMalls)
                  ChoiceChip(
                    label: Text(m),
                    selected: _mall == m,
                    onSelected: (_) => setState(() => _mall = m),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _price,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                prefixText: '\$',
                labelText: 'Price you saw',
                errorText: _error,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 14),
            GreenButton(label: 'Save Price', onPressed: _busy ? null : _save),
          ],
        ),
      ),
    );
  }
}

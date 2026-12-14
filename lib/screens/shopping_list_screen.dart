import 'package:material_ui/material_ui.dart' hide Thumb;

import '../data/market_data.dart';
import '../services/market_repository.dart';
import '../services/settings_store.dart';
import '../widgets/record_purchase_sheet.dart';
import '../widgets/ui_kit.dart';
import 'live_search_screen.dart';

class ShoppingListScreen extends StatefulWidget {
  const ShoppingListScreen({super.key});

  @override
  State<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends State<ShoppingListScreen> {
  final _repo = ShoppingRepository.instance;

  @override
  void initState() {
    super.initState();
    _repo.load();
    MarketRepository.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    return ScreenFrame(
      title: 'Shopping List',
      trailing: IconButton(
        tooltip: 'Remove ticked items',
        onPressed: _repo.clearChecked,
        icon: const Icon(Icons.delete_sweep_outlined, color: kInk),
      ),
      fab: FloatingActionButton(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.white,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (_) => const _AddItemSheet(),
        ),
        backgroundColor: kGreen,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
      child: ListenableBuilder(
        listenable: Listenable.merge([_repo, MarketRepository.instance]),
        builder: (context, _) {
          final items = _repo.items;
          if (items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shopping_cart_outlined,
                      size: 60,
                      color: Color(0xFFB3BDB7),
                    ),
                    SizedBox(height: 14),
                    Text(
                      'Your list is empty',
                      style: TextStyle(
                        color: kInk,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Tap + to add items, or add them from a product page.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kMuted),
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              for (final i in items) _ItemRow(item: i),
              const SizedBox(height: 8),
              _Summary(items: items.where((i) => !i.checked).toList()),
            ],
          );
        },
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});

  final ShoppingItem item;

  @override
  Widget build(BuildContext context) {
    final repo = ShoppingRepository.instance;
    final product = item.productId == null
        ? null
        : kProductById[item.productId];
    final best = product == null
        ? null
        : MarketRepository.instance.compare(product).best;

    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => repo.remove(item.id),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFFFE1E1),
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.red),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SoftCard(
          padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
          child: Row(
            children: [
              Checkbox(
                value: item.checked,
                activeColor: kGreen,
                onChanged: (_) => repo.toggle(item.id),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: item.checked ? kMuted : kInk,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        decoration: item.checked
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    Text(
                      product == null
                          ? 'Custom item'
                          : best == null
                          ? 'No price yet'
                          : 'Best ${money(best.price!)} at ${best.mall}',
                      style: const TextStyle(color: kMuted, fontSize: 12),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final saved = await showRecordPurchaseSheet(
                          context,
                          itemName: product?.name ?? item.name,
                        );
                        if (!saved || !context.mounted) return;
                        if (!item.checked) {
                          await ShoppingRepository.instance.toggle(item.id);
                        }
                        if (context.mounted) {
                          final shared =
                              SettingsStore.instance.sharePurchaseHistory;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                shared
                                    ? 'Purchase saved to your history and shared price comparisons.'
                                    : 'Purchase saved to your private history.',
                              ),
                            ),
                          );
                        }
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.receipt_long_outlined, size: 17),
                      label: const Text('Record purchase'),
                    ),
                  ],
                ),
              ),
              if (product == null)
                IconButton(
                  tooltip: 'Compare community purchase prices',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => LiveSearchScreen(initialQuery: item.name),
                    ),
                  ),
                  icon: const Icon(Icons.groups_outlined, color: kGreen),
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => repo.setQuantity(item.id, item.quantity - 1),
                icon: const Icon(
                  Icons.remove_circle_outline,
                  size: 22,
                  color: kMuted,
                ),
              ),
              Text(
                '${item.quantity}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => repo.setQuantity(item.id, item.quantity + 1),
                icon: const Icon(
                  Icons.add_circle_outline,
                  size: 22,
                  color: kGreen,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Totals for the items still to buy: at the lowest prices, and at one mall.
class _Summary extends StatelessWidget {
  const _Summary({required this.items});

  final List<ShoppingItem> items;

  @override
  Widget build(BuildContext context) {
    final repo = MarketRepository.instance;
    var mix = 0.0;
    var counted = 0;
    final totals = {for (final m in kMalls) m: 0.0};
    final sellsAll = {for (final m in kMalls) m: true};

    for (final i in items) {
      final product = i.productId == null ? null : kProductById[i.productId];
      if (product == null) continue;
      final cmp = repo.compare(product);
      if (cmp.best == null) continue;
      counted++;
      mix += cmp.best!.price! * i.quantity;
      for (final mp in cmp.prices) {
        if (mp.price == null) {
          sellsAll[mp.mall] = false;
        } else {
          totals[mp.mall] = totals[mp.mall]! + mp.price! * i.quantity;
        }
      }
    }
    if (counted == 0) return const SizedBox.shrink();

    final singles = [
      for (final m in kMalls)
        if (sellsAll[m]!) MapEntry(m, totals[m]!),
    ]..sort((a, b) => a.value.compareTo(b.value));
    final saving = singles.isEmpty ? 0.0 : singles.first.value - mix;

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Total at the lowest prices',
                  style: TextStyle(
                    color: kInk,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                money(mix),
                style: const TextStyle(
                  color: kGreen,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Buying each item where it is cheapest. Custom items are not counted.',
            style: TextStyle(color: kMuted, fontSize: 12),
          ),
          if (singles.isNotEmpty) ...[
            const Divider(height: 22),
            const Text(
              'Everything at one mall',
              style: TextStyle(
                color: kInk,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            for (final s in singles)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    MallLogo(s.key, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(s.key, style: const TextStyle(color: kInk)),
                    ),
                    Text(
                      money(s.value),
                      style: const TextStyle(
                        color: kInk,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            if (saving > 0.005)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Mixing malls saves ${money(saving)} compared with the cheapest single mall (${singles.first.key}).',
                  style: const TextStyle(
                    color: kGreen,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _AddItemSheet extends StatefulWidget {
  const _AddItemSheet();

  @override
  State<_AddItemSheet> createState() => _AddItemSheetState();
}

class _AddItemSheetState extends State<_AddItemSheet> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim();
    final matches = kProducts
        .where((p) => p.name.toLowerCase().contains(q.toLowerCase()))
        .take(30)
        .toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          children: [
            TextField(
              controller: _query,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search a product or type your own item',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  if (q.length >= 2)
                    ListTile(
                      leading: const Icon(
                        Icons.add_circle_outline,
                        color: kGreen,
                      ),
                      title: Text(
                        'Add "$q" as a custom item',
                        style: const TextStyle(
                          color: kGreen,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onTap: () async {
                        await ShoppingRepository.instance.addCustom(q);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                    ),
                  for (final p in matches)
                    ListTile(
                      leading: Thumb(
                        image: p.image,
                        icon: p.icon,
                        size: 40,
                        tint: p.category?.fg ?? kGreen,
                      ),
                      title: Text(p.name),
                      subtitle: Text(p.category?.name ?? ''),
                      onTap: () async {
                        await ShoppingRepository.instance.addProduct(p);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

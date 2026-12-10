import 'package:material_ui/material_ui.dart' hide Thumb;

import '../data/catalog_helpers.dart';
import '../data/market_data.dart';
import '../services/market_repository.dart';
import '../widgets/ui_kit.dart';
import 'catalog_product_screen.dart';

/// Products of one category from all four malls.
class CategoryScreen extends StatefulWidget {
  const CategoryScreen({super.key, required this.category});

  final MarketCategory category;

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  static const _sorts = ['Lowest price', 'Biggest saving', 'A-Z'];
  String _query = '';
  int _sort = 0;

  @override
  void initState() {
    super.initState();
    MarketRepository.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    final cat = widget.category;
    return ScreenFrame(
      title: cat.name,
      child: ListenableBuilder(
        listenable: MarketRepository.instance,
        builder: (context, _) {
          final q = _query.trim().toLowerCase();
          final rows = [
            for (final p in kProducts)
              if (p.categoryId == cat.id && p.name.toLowerCase().contains(q))
                MarketRepository.instance.compare(p),
          ];
          rows.sort((a, b) {
            switch (_sort) {
              case 1:
                return b.saving.compareTo(a.saving);
              case 2:
                return a.product.name.compareTo(b.product.name);
              default:
                return (a.best?.price ?? double.infinity).compareTo(
                  b.best?.price ?? double.infinity,
                );
            }
          });

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Search ${cat.name.toLowerCase()}',
                    prefixIcon: const Icon(Icons.search, color: kInk),
                    filled: true,
                    fillColor: const Color(0xFFF2F3F2),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _sorts.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ChoiceChip(
                    label: Text(_sorts[i]),
                    selected: _sort == i,
                    onSelected: (_) => setState(() => _sort = i),
                  ),
                ),
              ),
              Expanded(
                child: rows.isEmpty
                    ? const Center(
                        child: Text(
                          'No products found',
                          style: TextStyle(color: kMuted),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: rows.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) =>
                            _ProductTile(cmp: rows[i], tint: cat.fg),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.cmp, required this.tint});

  final Comparison cmp;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final p = cmp.product;
    final best = cmp.best;
    return SoftCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CatalogProductScreen(product: p)),
      ),
      child: Row(
        children: [
          Thumb(
            image: p.image,
            icon: p.icon,
            emoji: emojiForProduct(p),
            emojiOnly: true,
            tint: tint,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kInk,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                if (best == null)
                  const Text(
                    'No prices yet',
                    style: TextStyle(color: kMuted, fontSize: 13),
                  )
                else
                  Row(
                    children: [
                      MallLogo(best.mall, size: 16),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'from ${money(best.price!)} at ${best.mall}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: kMuted, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          if (cmp.saving > 0) ...[
            const SizedBox(width: 6),
            Pill('Save ${money(cmp.saving)}'),
          ],
          const Icon(Icons.chevron_right, color: kInk),
        ],
      ),
    );
  }
}

/// The More tile: a grid of the extra categories.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ScreenFrame(
      title: 'More',
      child: GridView.count(
        crossAxisCount: 2,
        padding: const EdgeInsets.all(16),
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 1.1,
        children: [
          for (final c in Cats.moreList)
            Material(
              color: c.bg,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => CategoryScreen(category: c),
                  ),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(c.icon, size: 44, color: c.fg),
                      const SizedBox(height: 8),
                      Text(
                        c.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: kInk,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${kProducts.where((p) => p.categoryId == c.id).length} products',
                        style: const TextStyle(color: kMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

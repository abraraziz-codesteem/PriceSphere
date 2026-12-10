import 'package:material_ui/material_ui.dart' hide Thumb;

import '../data/catalog_helpers.dart';
import '../data/market_data.dart';
import '../services/market_repository.dart';
import '../services/settings_store.dart';
import 'ui_kit.dart';

/// Opens the New post sheet. Returns true if the user posted.
Future<bool> showComposePostSheet(
  BuildContext context, {
  CatalogProduct? product,
  String? mall,
}) async {
  final posted = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ComposeSheet(product: product, mall: mall),
  );
  return posted ?? false;
}

class _ComposeSheet extends StatefulWidget {
  const _ComposeSheet({this.product, this.mall});

  final CatalogProduct? product;
  final String? mall;

  @override
  State<_ComposeSheet> createState() => _ComposeSheetState();
}

class _ComposeSheetState extends State<_ComposeSheet> {
  late String _kind = widget.product == null ? 'discussion' : 'deal';
  late String _category = widget.product?.topCategoryId ?? 'electronics';
  late CatalogProduct? _product = widget.product;
  late String _mall = widget.mall ?? SettingsStore.instance.defaultMall;
  final _message = TextEditingController();
  final _price = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _fillPrice();
  }

  @override
  void dispose() {
    _message.dispose();
    _price.dispose();
    super.dispose();
  }

  void _fillPrice() {
    final p = _product;
    if (p == null) return;
    final cmp = MarketRepository.instance.compare(p);
    final at = cmp.prices
        .where((m) => m.mall == _mall && m.price != null)
        .firstOrNull;
    final price = at?.price ?? cmp.best?.price;
    _price.text = price == null ? '' : price.toStringAsFixed(2);
  }

  Future<void> _pickProduct() async {
    final list = kProducts.where((p) => p.topCategoryId == _category).toList();
    final picked = await showModalBottomSheet<CatalogProduct>(
      context: context,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final p in list)
              ListTile(
                leading: Thumb(
                  image: p.image,
                  icon: p.icon,
                  size: 40,
                  tint: p.category?.fg ?? kGreen,
                  emoji: emojiForProduct(p),
                ),
                title: Text(p.name),
                onTap: () => Navigator.of(ctx).pop(p),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _product = picked;
      _fillPrice();
    });
  }

  Future<void> _submit() async {
    final text = _message.text.trim();
    double? price;
    if (_kind == 'deal') {
      price = double.tryParse(_price.text.replaceAll(',', '.').trim());
      if (_product == null) return setState(() => _error = 'Choose a product');
      if (price == null || price <= 0) {
        return setState(() => _error = 'Enter the price');
      }
    }
    if (text.length < 3) {
      return setState(() => _error = 'Write a short message');
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await PostRepository.instance.create(
        kind: _kind,
        categoryId: _category,
        message: text,
        productId: _kind == 'deal' ? _product?.id : null,
        mall: _kind == 'deal' ? _mall : null,
        price: price,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not post: $e';
        });
      }
    }
  }

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(
      t,
      style: const TextStyle(
        color: kMuted,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        18 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'New post',
              style: TextStyle(
                color: kInk,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Deal'),
                  selected: _kind == 'deal',
                  onSelected: (_) => setState(() => _kind = 'deal'),
                ),
                ChoiceChip(
                  label: const Text('Discussion'),
                  selected: _kind == 'discussion',
                  onSelected: (_) => setState(() => _kind = 'discussion'),
                ),
              ],
            ),
            _label('Category'),
            Wrap(
              spacing: 8,
              children: [
                for (final c in Cats.top)
                  ChoiceChip(
                    label: Text(c.name),
                    selected: _category == c.id,
                    onSelected: (_) => setState(() {
                      _category = c.id;
                      if (_product != null && _product!.topCategoryId != c.id) {
                        _product = null;
                        _price.clear();
                      }
                    }),
                  ),
              ],
            ),
            if (_kind == 'deal') ...[
              _label('Product'),
              SoftCard(
                onTap: _pickProduct,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _product?.name ?? 'Choose a product',
                        style: TextStyle(
                          color: _product == null ? kMuted : kInk,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: kInk),
                  ],
                ),
              ),
              _label('Mall'),
              Wrap(
                spacing: 8,
                children: [
                  for (final m in kMalls)
                    ChoiceChip(
                      label: Text(m),
                      selected: _mall == m,
                      onSelected: (_) => setState(() {
                        _mall = m;
                        _fillPrice();
                      }),
                    ),
                ],
              ),
              _label('Price'),
              TextField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  prefixText: '\$',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
            _label('Message'),
            TextField(
              controller: _message,
              maxLines: 3,
              maxLength: 180,
              decoration: InputDecoration(
                hintText: _kind == 'deal'
                    ? 'Tell people about this deal'
                    : 'Ask or share something',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ),
            GreenButton(label: 'Post', onPressed: _busy ? null : _submit),
          ],
        ),
      ),
    );
  }
}

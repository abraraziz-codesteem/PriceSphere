import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/community_repository.dart';
import 'my_prices_screen.dart';

class _Store {
  final String name;
  final String logo; // asset path
  const _Store(this.name, this.logo);
}

const _stores = <_Store>[
  _Store('Amazon', 'assets/logos/amazon.png'),
  _Store('Walmart', 'assets/logos/walmart.png'),
  _Store('Best Buy', 'assets/logos/bestbuy.png'),
  _Store('Target', 'assets/logos/target.png'),
];

/// Create Post screen (opened with the + button on Community).
/// Saves the post locally and synchronizes it to the signed-in user's account.
class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({super.key});

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  static const _bg = Color(0xFFFCFCFA);
  static const _ink = Color(0xFF14211B);
  static const _green = Color(0xFF1E7F4F);

  bool _isDeal = true;
  _Store _store = _stores[1]; // Walmart
  bool _posting = false;

  final _text = TextEditingController();
  final _product = TextEditingController();
  final _price = TextEditingController();
  final _discount = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    _product.dispose();
    _price.dispose();
    _discount.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Uses the photo of one of your tracked items if the post mentions it.
  String? _imageFor(String text) {
    final lower = text.toLowerCase();
    for (final item in kDefaultTrackedItems) {
      final key = item.name.toLowerCase().split(RegExp(r'[\s(]')).first;
      if (key.length >= 3 && lower.contains(key)) return item.image;
      if (key == 'headphones' && lower.contains('headphone')) return item.image;
    }
    return null;
  }

  Future<void> _post() async {
    if (_posting) return;

    final text = _text.text.trim();
    if (text.length < 3) {
      _snack('Write something for your post.');
      return;
    }

    String? product;
    double? price;
    int? discount;
    if (_isDeal) {
      product = _product.text.trim();
      price = double.tryParse(_price.text.replaceAll(',', '.').trim());
      discount = int.tryParse(_discount.text.trim());
      if (product.length < 2) {
        _snack('Enter the product name.');
        return;
      }
      if (price == null || price <= 0) {
        _snack('Enter a valid price.');
        return;
      }
      if (discount != null && (discount < 1 || discount > 95)) {
        _snack('Discount must be between 1 and 95%.');
        return;
      }
    }

    setState(() => _posting = true);
    try {
      final post = CommunityPost(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        author: kMyName,
        avatar: kMyAvatar,
        createdAt: DateTime.now(),
        text: text,
        category: _isDeal ? 'deal' : 'discussion',
        mine: true,
        dealProduct: product,
        dealImage: _isDeal ? (_imageFor('$product $text') ?? '') : null,
        dealPrice: price,
        dealDiscount: discount,
        dealStore: _isDeal ? _store.name : null,
        dealStoreLogo: _isDeal ? _store.logo : null,
      );

      await CommunityRepository.instance
          .add(post)
          .timeout(const Duration(seconds: 8));

      if (!mounted) return;
      _snack('Posted');
      Navigator.of(context).pop(post);
    } on TimeoutException {
      debugPrint('Create post timeout');
      if (mounted) _snack('Saving took too long. Please try again.');
    } catch (e) {
      debugPrint('Create post failed: $e');
      if (mounted) _snack('Could not post: $e');
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  // ------------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: _typeTabs(),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label(
                            _isDeal
                                ? 'Tell people about the deal'
                                : 'Your post',
                          ),
                          _field(
                            controller: _text,
                            hint: _isDeal
                                ? 'e.g. Found this at Walmart — 25% off!'
                                : 'Ask a question or share a tip…',
                            maxLines: 5,
                            maxLength: 280,
                          ),
                          if (_isDeal) ...[
                            const SizedBox(height: 14),
                            _label('Product'),
                            _field(
                              controller: _product,
                              hint: 'e.g. Sony WH-1000XM5',
                              maxLength: 60,
                            ),
                            const SizedBox(height: 14),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _label('Price'),
                                      _field(
                                        controller: _price,
                                        hint: '349.99',
                                        prefix: '\$',
                                        number: true,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  flex: 2,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _label('Discount'),
                                      _field(
                                        controller: _discount,
                                        hint: '25',
                                        suffix: '%',
                                        number: true,
                                        integerOnly: true,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            _label('Store'),
                            _storeRow(),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    child: _postButton(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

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
                  'New Post',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }

  Widget _typeTabs() {
    Widget seg(String label, IconData icon, bool deal) {
      final selected = _isDeal == deal;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _isDeal = deal),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: selected
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF2FA354), Color(0xFF177A3A)],
                    )
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 20, color: selected ? Colors.white : _ink),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      color: selected ? Colors.white : _ink,
                      fontSize: 16,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F1EC),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          seg('Deal', Icons.local_offer_outlined, true),
          seg('Discussion', Icons.forum_outlined, false),
        ],
      ),
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 2),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF2B3A33),
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  OutlineInputBorder _border(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String hint,
    int maxLines = 1,
    int? maxLength,
    String? prefix,
    String? suffix,
    bool number = false,
    bool integerOnly = false,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: number
          ? TextInputType.numberWithOptions(decimal: !integerOnly)
          : (maxLines > 1 ? TextInputType.multiline : TextInputType.text),
      textCapitalization: number
          ? TextCapitalization.none
          : TextCapitalization.sentences,
      style: const TextStyle(
        color: _ink,
        fontSize: 17,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        hintText: hint,
        prefixText: prefix,
        suffixText: suffix,
        counterText: '',
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        enabledBorder: _border(const Color(0xFFE6E6E1)),
        focusedBorder: _border(_green, width: 1.5),
      ),
    );
  }

  Widget _storeRow() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE6E6E1)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _pickStore,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                _logo(_store.logo, 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _store.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right, color: _ink),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _logo(String asset, double size) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        asset,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Icon(
          Icons.storefront_outlined,
          size: size * 0.8,
          color: const Color(0xFF9AA5A0),
        ),
      ),
    );
  }

  Future<void> _pickStore() async {
    final picked = await showModalBottomSheet<_Store>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            for (final s in _stores)
              ListTile(
                leading: _logo(s.logo, 36),
                title: Text(
                  s.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                trailing: s.name == _store.name
                    ? const Icon(Icons.check, color: _green)
                    : null,
                onTap: () => Navigator.pop(ctx, s),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _store = picked);
  }

  Widget _postButton() {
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
          onTap: _posting ? null : _post,
          child: Center(
            child: _posting
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Post',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

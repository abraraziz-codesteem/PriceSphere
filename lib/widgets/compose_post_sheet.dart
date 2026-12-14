import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart' hide Thumb;

import '../data/catalog_helpers.dart';
import '../data/market_data.dart';
import '../services/market_repository.dart';
import '../services/settings_store.dart';
import '../services/drive_service.dart';
import 'ui_kit.dart';

/// Opens the New post sheet. Returns the published post kind, or null.
Future<String?> showComposePostSheet(
  BuildContext context, {
  CatalogProduct? product,
  String? mall,
}) async {
  final kind = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ComposeSheet(product: product, mall: mall),
  );
  return kind;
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
  Uint8List? _imageBytes;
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

  Future<void> _pickDiscussionImage() async {
    final sourceName = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
          ],
        ),
      ),
    );
    if (sourceName == null) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: sourceName == 'camera'
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 60,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > DriveService.maxSharedImageBytes) {
        if (mounted) {
          setState(() => _error = 'Choose an image smaller than 400 KB.');
        }
        return;
      }
      if (mounted) {
        setState(() {
          _imageBytes = bytes;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not select image: $error');
    }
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
    SharedDriveImage? uploadedImage;
    try {
      if (FirebaseAuth.instance.currentUser == null) {
        throw StateError('Sign in to publish a community post.');
      }
      uploadedImage = _imageBytes == null
          ? null
          : await DriveService.instance.uploadSharedImage(
              _imageBytes!,
              fileName:
                  'community_${DateTime.now().microsecondsSinceEpoch}.jpg',
            );
      final published = await PostRepository.instance.create(
        kind: _kind,
        categoryId: _category,
        message: text,
        productId: _kind == 'deal' ? _product?.id : null,
        mall: _kind == 'deal' ? _mall : null,
        price: price,
        imageId: uploadedImage?.id,
        imageUrl: uploadedImage?.url,
      );
      uploadedImage = null;
      if (mounted) {
        Navigator.of(context).pop(published ? _kind : '${_kind}_local');
      }
    } catch (e) {
      if (uploadedImage != null) {
        await DriveService.instance.deleteSharedImage(uploadedImage.id);
      }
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
            Stack(
              children: [
                TextField(
                  controller: _message,
                  maxLines: _kind == 'discussion' ? 2 : 3,
                  maxLength: 180,
                  textAlign: _kind == 'discussion'
                      ? TextAlign.start
                      : TextAlign.start,
                  textAlignVertical: _kind == 'discussion'
                      ? TextAlignVertical.center
                      : TextAlignVertical.top,
                  decoration: InputDecoration(
                    hintText: _kind == 'deal'
                        ? 'Tell people about this deal'
                        : 'Ask or share something',
                    counterText: '',
                    isDense: true,
                    contentPadding: EdgeInsets.fromLTRB(
                      _kind == 'discussion' ? 16 : 12,
                      10,
                      _kind == 'discussion' ? 48 : 12,
                      10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                if (_kind == 'discussion')
                  Positioned(
                    right: 4,
                    bottom: 2,
                    child: IconButton(
                      tooltip: _imageBytes == null
                          ? 'Add product photo'
                          : 'Change product photo',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 36,
                        height: 36,
                      ),
                      onPressed: _busy ? null : _pickDiscussionImage,
                      icon: Icon(
                        _imageBytes == null
                            ? Icons.add_photo_alternate_outlined
                            : Icons.image,
                        color: kGreen,
                      ),
                    ),
                  ),
              ],
            ),
            if (_kind == 'discussion' && _imageBytes != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      _imageBytes!,
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Product photo attached',
                      style: TextStyle(fontSize: 12, color: kMuted),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove photo',
                    visualDensity: VisualDensity.compact,
                    onPressed: _busy
                        ? null
                        : () => setState(() => _imageBytes = null),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: 132,
                height: 44,
                child: FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: kGreen,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 19,
                          height: 19,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Post',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

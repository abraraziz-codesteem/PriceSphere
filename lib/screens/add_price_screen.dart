import 'dart:typed_data';

import '../services/receipt_repository.dart';
import '../services/settings_store.dart';

import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:material_ui/material_ui.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart'
    as mlkit;
import 'package:image_picker/image_picker.dart';

import '../services/drive_service.dart';
import '../services/price_repository.dart';
import 'my_prices_screen.dart';
import 'profile_screen.dart';

class _Store {
  final String name;
  final String logo;
  const _Store(this.name, this.logo);
}

const _stores = <_Store>[
  _Store('Amazon', 'assets/logos/amazon.png'),
  _Store('Walmart', 'assets/logos/walmart.png'),
  _Store('Best Buy', 'assets/logos/bestbuy.png'),
  _Store('Target', 'assets/logos/target.png'),
];

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

class _Detected {
  final TrackedItem item;
  final double price;
  const _Detected(this.item, this.price);
}

class _Other {
  final String name;
  final double price;
  const _Other(this.name, this.price);
}

class _Page {
  final XFile file;
  final Uint8List bytes;
  const _Page(this.file, this.bytes);
}

class _ReceiptData {
  final List<_Detected> found;
  final List<_Other> other;
  final String? store;
  final DateTime? date;
  const _ReceiptData(this.found, this.other, this.store, this.date);
}

class AddPriceScreen extends StatefulWidget {
  final List<TrackedItem> items;
  final TrackedItem? initialItem;
  final bool startInScanMode;

  const AddPriceScreen({
    super.key,
    required this.items,
    this.initialItem,
    this.startInScanMode = false,
  });

  @override
  State<AddPriceScreen> createState() => _AddPriceScreenState();
}

class _AddPriceScreenState extends State<AddPriceScreen> {
  static const _bg = Color(0xFFFCFCFA);
  static const _ink = Color(0xFF14211B);
  static const _green = Color(0xFF1E7F4F);

  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  int _tab = 0;
  late List<TrackedItem> _items;
  late TrackedItem _item;

  List<_Other> _other = [];
  late _Store _store;
  DateTime _date = DateTime.now();

  final _priceController = TextEditingController();

  static const _maxPages = 6;
  final List<_Page> _pages = [];

  String _progress = '';
  bool _scanning = false;
  bool _saving = false;
  bool _filledFromReceipt = false;

  List<_Detected> _found = [];

  @override
  void initState() {
    super.initState();

    // Open the receipt scanning tab when launched from Home.
    _tab = widget.startInScanMode ? 1 : 0;

    _items = [...widget.items];
    _store = _stores.firstWhere(
      (s) => s.name == SettingsStore.instance.defaultMall,
      orElse: () => _stores[1],
    );
    if (_items.isEmpty && widget.initialItem == null) {
      throw StateError(
        'AddPriceScreen requires at least one item or an initialItem.',
      );
    }

    _item = widget.initialItem ?? _items.first;
    _priceController.text = _item.last.toStringAsFixed(2);

    _loadCustomItems();
  }

  @override
  void dispose() {
    _priceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.15,
      child: ScaffoldMessenger(
        key: _messengerKey,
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
                      child: _tabs(),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: _tab == 0 ? _manual() : _scan(),
                      ),
                    ),
                    if (_tab == 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                        child: _saveButton(),
                      ),
                  ],
                ),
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
                  'Add Price',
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

  Widget _tabs() {
    Widget seg(String label, IconData icon, int index) {
      final selected = _tab == index;

      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _tab = index),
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
          seg('Manual Entry', Icons.edit_outlined, 0),
          seg('Scan Receipt', Icons.photo_camera_outlined, 1),
        ],
      ),
    );
  }

  Widget _manual() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_filledFromReceipt) _receiptBanner(),
        _label('Item'),
        _fieldBox(
          onTap: _pickItem,
          child: Row(
            children: [
              _logo(_item.image, 36),
              const SizedBox(width: 12),
              Expanded(child: _fieldText(_item.name)),
              const Icon(Icons.chevron_right, color: _ink),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _label('Price'),
        TextField(
          controller: _priceController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(
            color: _ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          decoration: InputDecoration(
            prefixText: '\$',
            prefixStyle: const TextStyle(
              color: _ink,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 16,
            ),
            enabledBorder: _border(const Color(0xFFE6E6E1)),
            focusedBorder: _border(_green, width: 1.5),
          ),
        ),
        const SizedBox(height: 14),
        _label('Store'),
        _fieldBox(
          onTap: _pickStore,
          child: Row(
            children: [
              _logo(_store.logo, 32),
              const SizedBox(width: 12),
              Expanded(child: _fieldText(_store.name)),
              const Icon(Icons.chevron_right, color: _ink),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _label('Purchase Date'),
        _fieldBox(
          onTap: _pickDate,
          child: Row(
            children: [
              const Icon(
                Icons.calendar_month_outlined,
                color: Color(0xFF168A4A),
              ),
              const SizedBox(width: 12),
              Expanded(child: _fieldText(_dateLabel(_date))),
            ],
          ),
        ),
      ],
    );
  }

  OutlineInputBorder _border(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: width),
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

  Widget _fieldText(String text) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: _ink,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _fieldBox({required Widget child, required VoidCallback onTap}) {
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
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: child,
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
          Icons.image_outlined,
          size: size * 0.8,
          color: const Color(0xFF9AA5A0),
        ),
      ),
    );
  }

  Future<void> _pickItem() async {
    const newItem = '__new__';

    final picked = await showModalBottomSheet<Object>(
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
            for (final i in _items)
              ListTile(
                leading: _logo(i.image, 40),
                title: Text(
                  i.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                trailing: i.name == _item.name
                    ? const Icon(Icons.check, color: _green)
                    : null,
                onTap: () => Navigator.of(ctx).pop(i),
              ),
            ListTile(
              leading: const Icon(Icons.add_circle_outline, color: _green),
              title: const Text(
                'New item',
                style: TextStyle(fontWeight: FontWeight.w700, color: _green),
              ),
              onTap: () => Navigator.of(ctx).pop(newItem),
            ),
          ],
        ),
      ),
    );

    if (picked == null || !mounted) return;

    if (picked is TrackedItem) {
      setState(() {
        _item = picked;
        _priceController.text = picked.last > 0
            ? picked.last.toStringAsFixed(2)
            : '';
      });
      return;
    }

    final name = await _askItemName();
    if (name == null || !mounted) return;

    await _createItem(name);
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
                onTap: () => Navigator.of(ctx).pop(s),
              ),
          ],
        ),
      ),
    );

    if (picked == null || !mounted) return;
    setState(() => _store = picked);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );

    if (picked == null || !mounted) return;
    setState(() => _date = picked);
  }

  String _dateLabel(DateTime d) =>
      '${_months[d.month - 1]} ${d.day}, ${d.year}';

  void _snack(String message) {
    final messenger = _messengerKey.currentState;

    if (messenger == null) {
      debugPrint('ScaffoldMessenger unavailable: $message');
      return;
    }

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Widget _saveButton() {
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
          onTap: _saving ? null : _save,
          child: Center(
            child: _saving
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Save',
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

  Future<void> _save() async {
    final price = double.tryParse(
      _priceController.text.replaceAll(',', '.').trim(),
    );

    if (price == null || price <= 0) {
      _snack('Enter a valid price');
      return;
    }

    if (_saving) return;
    setState(() => _saving = true);

    try {
      final receiptId = _pages.isEmpty
          ? null
          : await ReceiptRepository.instance.create(
              store: _store.name,
              date: _date,
              pages: [for (final p in _pages) p.bytes],
            );

      final entry = PriceEntry(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        item: _item.name,
        price: price,
        store: _store.name,
        date: _date,
        receiptId: receiptId,
      );

      final triggered = await PriceRepository.instance.add(entry);

      if (!mounted) return;

      _finishSave('Price saved', [
        for (final a in triggered)
          '${a.item} reached \$${price.toStringAsFixed(2)}',
      ], hasReceipt: receiptId != null);

      Navigator.of(context).pop(entry);
    } catch (e) {
      debugPrint('Save failed: $e');
      if (mounted) _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveAll() async {
    if (_found.isEmpty || _saving) return;
    setState(() => _saving = true);

    try {
      final receiptId = _pages.isEmpty
          ? null
          : await ReceiptRepository.instance.create(
              store: _store.name,
              date: _date,
              pages: [for (final p in _pages) p.bytes],
            );

      final alerts = <String>[];
      PriceEntry? last;

      for (var i = 0; i < _found.length; i++) {
        final d = _found[i];

        last = PriceEntry(
          id: '${DateTime.now().microsecondsSinceEpoch}_$i',
          item: d.item.name,
          price: d.price,
          store: _store.name,
          date: _date,
          receiptId: receiptId,
        );

        final triggered = await PriceRepository.instance.add(last);

        for (final a in triggered) {
          alerts.add('${a.item} reached \$${d.price.toStringAsFixed(2)}');
        }
      }

      if (!mounted) return;

      _finishSave(
        '${_found.length} prices saved',
        alerts,
        hasReceipt: receiptId != null,
      );

      Navigator.of(context).pop(last);
    } catch (e) {
      debugPrint('Save all failed: $e');
      if (mounted) _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _finishSave(
    String message,
    List<String> alerts, {
    required bool hasReceipt,
  }) {
    final lines = <String>[
      message,
      if (alerts.isNotEmpty) 'Price alert: ${alerts.join(', ')}',
      if (hasReceipt && !DriveService.instance.isConnected) 'Receipt kept on this phone. Connect Google Drive in Profile to back it up.',
    ];

    _snack(lines.join('\n'));
  }

  Widget _scan() {
    final hasPages = _pages.isNotEmpty;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFE6E6E1)),
          ),
          child: Column(
            children: [
              const Icon(
                Icons.document_scanner_outlined,
                size: 56,
                color: _green,
              ),
              const SizedBox(height: 10),
              Text(
                hasPages
                    ? 'Receipt: ${_pages.length} ${_pages.length == 1 ? 'page' : 'pages'}'
                    : 'Scan a receipt',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                hasPages
                    ? 'Long receipt? Add the next part. Overlap the photos a little so no item is missed.'
                    : 'Take one photo, or several photos for a long receipt (up to $_maxPages pages).',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF3C5A78),
                  fontSize: 14.5,
                  height: 1.35,
                ),
              ),
              if (kIsWeb) ...[
                const SizedBox(height: 10),
                const Text(
                  'Reading the text on a receipt works in the Android and iOS app.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF8A5A00), fontSize: 13),
                ),
              ],
              if (hasPages) ...[
                const SizedBox(height: 14),
                SizedBox(
                  height: 92,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _pages.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(
                            _pages[i].bytes,
                            width: 68,
                            height: 92,
                            fit: BoxFit.cover,
                            cacheWidth: 200,
                          ),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: GestureDetector(
                            onTap: () => setState(() => _pages.removeAt(i)),
                            child: const CircleAvatar(
                              radius: 10,
                              backgroundColor: Color(0xCC000000),
                              child: Icon(
                                Icons.close,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 4,
                          left: 6,
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (_scanning)
                Column(
                  children: [
                    const CircularProgressIndicator(color: _green),
                    const SizedBox(height: 10),
                    Text(_progress),
                  ],
                )
              else ...[
                if (hasPages) ...[
                  _scanButton(
                    'Read Receipt',
                    Icons.auto_awesome_outlined,
                    filled: true,
                    onTap: _readReceipt,
                  ),
                  const SizedBox(height: 10),
                ],
                if (_pages.length < _maxPages) ...[
                  _scanButton(
                    hasPages ? 'Add Another Page' : 'Take Photo',
                    Icons.photo_camera_outlined,
                    filled: !hasPages,
                    onTap: () => _addPages(ImageSource.camera),
                  ),
                  const SizedBox(height: 10),
                  _scanButton(
                    'Choose from Gallery',
                    Icons.photo_library_outlined,
                    filled: false,
                    onTap: () => _addPages(ImageSource.gallery),
                  ),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _driveNote(),
      ],
    );
  }

  Widget _scanButton(
    String label,
    IconData icon, {
    required bool filled,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: Material(
        color: filled ? _green : Colors.white,
        shape: StadiumBorder(
          side: BorderSide(color: filled ? _green : const Color(0xFFCFD8D2)),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 22, color: filled ? Colors.white : _ink),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      color: filled ? Colors.white : _ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _driveNote() {
    return ValueListenableBuilder<String?>(
      valueListenable: DriveService.instance.email,
      builder: (context, email, _) {
        final connected = email != null;

        return Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            color: connected
                ? const Color(0xFFE8F6EA)
                : const Color(0xFFFFF4DC),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(
                connected
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_off_outlined,
                color: connected ? _green : const Color(0xFF8A5A00),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  connected
                      ? 'Receipts are saved to the Google Drive of $email.'
                      : 'Connect Google Drive to keep your receipt photos safe in your own Drive.',
                  style: const TextStyle(color: _ink, fontSize: 13.5),
                ),
              ),
              if (!connected)
                TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ProfileScreen()),
                    );
                  },
                  child: const Text('Connect'),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addPages(ImageSource source) async {
    final room = _maxPages - _pages.length;
    if (room <= 0) return;

    List<XFile> files;

    try {
      final picker = ImagePicker();

      if (source == ImageSource.gallery) {
        files = await picker.pickMultiImage(imageQuality: 85, maxWidth: 2000);
      } else {
        final f = await picker.pickImage(
          source: source,
          imageQuality: 85,
          maxWidth: 2000,
        );
        files = f == null ? [] : [f];
      }
    } catch (e) {
      debugPrint('Image picker failed: $e');
      if (mounted) _snack('Could not open the camera or gallery: $e');
      return;
    }

    if (files.isEmpty) return;

    final added = <_Page>[];

    for (final f in files.take(room)) {
      added.add(_Page(f, await f.readAsBytes()));
    }

    if (!mounted) return;

    setState(() => _pages.addAll(added));

    if (files.length > room) {
      _snack('Only $_maxPages pages are kept.');
    }
  }

  Future<void> _readReceipt() async {
    if (_pages.isEmpty || _scanning) return;

    setState(() {
      _scanning = true;
      _progress = 'Reading receipt…';
    });

    final texts = <String>[];

    if (!kIsWeb) {
      final recognizer = mlkit.TextRecognizer(
        script: mlkit.TextRecognitionScript.latin,
      );

      try {
        for (var i = 0; i < _pages.length; i++) {
          if (mounted) {
            setState(() {
              _progress = 'Reading page ${i + 1} of ${_pages.length}…';
            });
          }

          try {
            final result = await recognizer.processImage(
              mlkit.InputImage.fromFilePath(_pages[i].file.path),
            );
            texts.add(result.text);
          } catch (e) {
            debugPrint('Page ${i + 1} could not be read: $e');
            texts.add('');
          }
        }
      } finally {
        await recognizer.close();
      }
    }

    if (!mounted) return;

    final data = _parse(_mergePageTexts(texts));

    setState(() {
      _scanning = false;
      _found = data.found;
      _other = data.other;
      _filledFromReceipt = true;

      if (data.store != null) {
        _store = _stores.firstWhere((s) => s.name == data.store);
      }

      if (data.date != null) _date = data.date!;

      if (data.found.isNotEmpty) {
        _useDetected(data.found.first);
      }

      _tab = 0;
    });
  }

  String _mergePageTexts(List<String> texts) {
    String norm(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

    final merged = <String>[];
    var previousTail = <String>{};

    for (final text in texts) {
      final lines = text
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();

      var start = 0;

      while (start < lines.length &&
          previousTail.contains(norm(lines[start]))) {
        start++;
      }

      merged.addAll(lines.sublist(start));

      final tail = lines.length > 8 ? lines.sublist(lines.length - 8) : lines;

      previousTail = {for (final l in tail) norm(l)}..remove('');
    }

    return merged.join('\n');
  }

  void _useDetected(_Detected d) {
    _item = d.item;
    _priceController.text = d.price.toStringAsFixed(2);
  }

  Widget _receiptBanner() {
    final String message;

    if (_found.isNotEmpty) {
      message = 'Filled from your receipt. Check the details, then save.';
    } else if (_other.isNotEmpty) {
      message = 'None of your tracked items are on this receipt. Add one below, or enter the price yourself.';
    } else {
      message = 'Receipt attached. We could not read an item from it, so enter the price yourself.';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F6EA),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (_pages.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    _pages.first.bytes,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    cacheWidth: 150,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _pages.length > 1
                      ? '${_pages.length} pages. $message'
                      : message,
                  style: const TextStyle(color: _ink, fontSize: 13.5),
                ),
              ),
            ],
          ),
          if (_found.length > 1) ...[
            const SizedBox(height: 10),
            const Text(
              'Found on the receipt:',
              style: TextStyle(
                color: _ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final d in _found)
                  ActionChip(
                    label: Text(
                      '${d.item.name} · \$${d.price.toStringAsFixed(2)}',
                    ),
                    onPressed: () {
                      setState(() => _useDetected(d));
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _saveAll,
                icon: const Icon(Icons.done_all),
                label: Text('Save all ${_found.length} items'),
              ),
            ),
          ],
          if (_other.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'Not tracked yet (tap to add):',
              style: TextStyle(
                color: _ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final o in _other)
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 18),
                    label: Text('${o.name} · \$${o.price.toStringAsFixed(2)}'),
                    onPressed: () async {
                      final name = await _askItemName(initial: o.name);

                      if (name == null || !mounted) return;

                      await _createItem(name, price: o.price);
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _loadCustomItems() async {
    try {
      final custom = await PriceRepository.instance.loadItems();

      if (!mounted) return;

      setState(() {
        for (final c in custom) {
          if (_items.any((i) => i.name.toLowerCase() == c.name.toLowerCase())) {
            continue;
          }

          _items.add(
            TrackedItem(name: c.name, image: c.image ?? '', last: 0, change: 0),
          );
        }
      });
    } catch (e, stackTrace) {
      debugPrint('LOAD CUSTOM ITEMS ERROR: $e');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<String?> _askItemName({String initial = ''}) async {
    if (!mounted) return null;

    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ItemNameDialog(initial: initial),
    );
  }

  Future<void> _createItem(String name, {double? price}) async {
    final cleanName = name.trim();

    if (cleanName.length < 2) {
      _snack('Item name must contain at least 2 characters.');
      return;
    }

    try {
      debugPrint('STEP 1: Creating item: $cleanName');

      final record = await PriceRepository.instance.addItem(cleanName);

      debugPrint('STEP 2: Database item created: ${record.name}');

      if (!mounted) return;

      final index = _items.indexWhere(
        (i) => i.name.toLowerCase() == record.name.toLowerCase(),
      );

      final tracked = index >= 0
          ? _items[index]
          : TrackedItem(
              name: record.name,
              image: record.image ?? '',
              last: 0,
              change: 0,
            );

      final shown = price ?? tracked.last;

      setState(() {
        if (index < 0) {
          _items.add(tracked);
        }

        _item = tracked;
        _priceController.text = shown > 0 ? shown.toStringAsFixed(2) : '';
      });

      debugPrint('STEP 3: UI updated successfully');
    } catch (e, stackTrace) {
      debugPrint('CREATE ITEM ERROR: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        _snack('Could not add item: $e');
      }
    }
  }

  static const _skipWords = [
    'total',
    'subtotal',
    'sub total',
    'tax',
    'vat',
    'gst',
    'change',
    'cash',
    'card',
    'visa',
    'mastercard',
    'debit',
    'credit',
    'balance',
    'amount',
    'tender',
    'discount',
    'saving',
    'items sold',
    'thank',
    'receipt',
    'tel',
    'phone',
    'www',
    'invoice',
    'order',
    'transaction',
    'approved',
    'auth',
    'terminal',
    'cashier',
    'points',
  ];

  _ReceiptData _parse(String text) {
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final priceRe = RegExp(r'(\d{1,4}[.,]\d{2})(?!\d)');
    final dateRe = RegExp(r'\d{1,2}[/.\\-]\d{1,2}[/.\\-]\d{2,4}');

    double? lastPrice(String s) {
      final matches = priceRe.allMatches(s).toList();

      if (matches.isEmpty) return null;

      return double.tryParse(matches.last.group(1)!.replaceAll(',', '.'));
    }

    final found = <_Detected>[];
    final usedLines = <int>{};

    for (final item in _items) {
      final key = item.name.toLowerCase().split(RegExp(r'[\s(]')).first;

      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].toLowerCase().contains(key)) continue;

        final onLine = lastPrice(lines[i]);

        final price =
            onLine ?? (i + 1 < lines.length ? lastPrice(lines[i + 1]) : null);

        if (price != null && price > 0) {
          found.add(_Detected(item, price));
          usedLines.add(i);

          if (onLine == null) usedLines.add(i + 1);

          break;
        }
      }
    }

    final other = <_Other>[];

    for (var i = 0; i < lines.length && other.length < 8; i++) {
      if (usedLines.contains(i)) continue;

      final line = lines[i];
      final lower = line.toLowerCase();

      if (_skipWords.any(lower.contains)) continue;
      if (dateRe.hasMatch(line)) continue;

      final price = lastPrice(line);

      if (price == null || price <= 0) continue;

      final name = line
          .replaceAll(priceRe, '')
          .replaceAll(RegExp(r'[^A-Za-z0-9 \-&().%/]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      if (!RegExp(r'[A-Za-z]{3,}').hasMatch(name)) continue;

      if (other.any((o) => o.name.toLowerCase() == name.toLowerCase())) {
        continue;
      }

      other.add(_Other(name, price));
    }

    final lower = text.toLowerCase();
    String? store;

    for (final s in _stores) {
      final name = s.name.toLowerCase();

      if (lower.contains(name) || lower.contains(name.replaceAll(' ', ''))) {
        store = s.name;
        break;
      }
    }

    return _ReceiptData(found, other, store, _findDate(text));
  }

  DateTime? _findDate(String text) {
    final dateRe = RegExp(r'\d{1,2}[/.\\-]\d{1,2}[/.\\-]\d{2,4}');
    final match = dateRe.firstMatch(text);

    if (match == null) return null;

    final parts = match.group(0)!.split(RegExp(r'[/.\\-]'));

    final day = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    var year = int.tryParse(parts[2]);

    if (day == null || month == null || year == null) return null;

    if (year < 100) {
      year += year < 50 ? 2000 : 1900;
    }

    final date = DateTime(year, month, day);

    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }

    return date;
  }
}

/// Dedicated dialog widget: owns and disposes its own text controller.
class _ItemNameDialog extends StatefulWidget {
  final String initial;

  const _ItemNameDialog({required this.initial});

  @override
  State<_ItemNameDialog> createState() => _ItemNameDialogState();
}

class _ItemNameDialogState extends State<_ItemNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _cancel() {
    Navigator.of(context).pop();
  }

  void _add() {
    final name = _controller.text.trim();

    if (name.length < 2) return;

    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Track a new item'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'e.g. Bread 600g'),
        onSubmitted: (_) => _add(),
      ),
      actions: [
        TextButton(onPressed: _cancel, child: const Text('Cancel')),
        FilledButton(onPressed: _add, child: const Text('Add')),
      ],
    );
  }
}

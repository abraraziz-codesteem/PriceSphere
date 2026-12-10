import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/drive_service.dart';
import '../services/receipt_repository.dart';
import '../utils/format.dart';

const _bg = Color(0xFFFCFCFA);
const _ink = Color(0xFF14211B);
const _green = Color(0xFF1E7F4F);

class MyReceiptsScreen extends StatefulWidget {
  const MyReceiptsScreen({super.key});

  @override
  State<MyReceiptsScreen> createState() => _MyReceiptsScreenState();
}

class _MyReceiptsScreenState extends State<MyReceiptsScreen> {
  final _repo = ReceiptRepository.instance;

  @override
  void initState() {
    super.initState();
    _repo.load();
    _repo.uploadPending();
  }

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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(
                            Icons.chevron_left,
                            size: 34,
                            color: _ink,
                          ),
                        ),
                        const Expanded(
                          child: Center(
                            child: Text(
                              'My Receipts',
                              style: TextStyle(
                                color: _ink,
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: _repo,
                      builder: (context, _) {
                        final receipts = _repo.receipts;
                        if (receipts.isEmpty) return const _Empty();
                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          itemCount: receipts.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) => _ReceiptTile(
                            receipt: receipts[i],
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ReceiptDetailScreen(
                                  receiptId: receipts[i].id,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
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
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 60,
              color: Color(0xFFB3BDB7),
            ),
            SizedBox(height: 14),
            Text(
              'No receipts yet',
              style: TextStyle(
                color: _ink,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Scan a receipt from Add Price and it will show up here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF68737A), fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptTile extends StatelessWidget {
  const _ReceiptTile({required this.receipt, required this.onTap});

  final Receipt receipt;
  final VoidCallback onTap;

  Widget _thumb() {
    final page = receipt.pages.isEmpty ? null : receipt.pages.first;
    if (page != null && page.hasLocal && File(page.localPath).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          File(page.localPath),
          width: 56,
          height: 72,
          fit: BoxFit.cover,
          cacheWidth: 220,
        ),
      );
    }
    return Container(
      width: 56,
      height: 72,
      decoration: BoxDecoration(
        color: const Color(0xFFEFF3F0),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(Icons.receipt_long_outlined, color: Color(0xFF8A968F)),
    );
  }

  Widget _status() {
    if (receipt.allUploaded) {
      return const Icon(Icons.cloud_done_outlined, color: _green, size: 24);
    }
    if (DriveService.instance.isConnected) {
      return const Icon(
        Icons.cloud_upload_outlined,
        color: Color(0xFFE08A00),
        size: 24,
      );
    }
    return const Icon(
      Icons.cloud_off_outlined,
      color: Color(0xFF8A968F),
      size: 24,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = receipt.pages.length;
    final items = receipt.itemCount == 0
        ? 'No prices linked'
        : '${receipt.itemCount} ${receipt.itemCount == 1 ? 'item' : 'items'} · \$${receipt.total.toStringAsFixed(2)}';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEFEFEA)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                _thumb(),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        receipt.store,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatDate(receipt.date),
                        style: const TextStyle(
                          color: Color(0xFF52606D),
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        items,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF52606D),
                          fontSize: 13,
                        ),
                      ),
                      if (pages > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '$pages pages',
                            style: const TextStyle(
                              color: _green,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _status(),
                const Icon(Icons.chevron_right, size: 24, color: _ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ======================================================= receipt details
class ReceiptDetailScreen extends StatefulWidget {
  const ReceiptDetailScreen({super.key, required this.receiptId});

  final String receiptId;

  @override
  State<ReceiptDetailScreen> createState() => _ReceiptDetailScreenState();
}

class _ReceiptDetailScreenState extends State<ReceiptDetailScreen> {
  final _repo = ReceiptRepository.instance;
  List<ReceiptItem> _items = [];
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  Future<void> _loadItems() async {
    final items = await _repo.itemsFor(widget.receiptId);
    if (mounted) setState(() => _items = items);
  }

  Future<void> _openInDrive(Receipt receipt) async {
    final current = _page < receipt.pages.length ? receipt.pages[_page] : null;
    final id =
        current?.driveFileId ??
        receipt.pages.map((p) => p.driveFileId).whereType<String>().firstOrNull;
    if (id == null) return;
    try {
      await launchUrl(
        Uri.parse(ReceiptRepository.driveLink(id)),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open Google Drive')),
        );
      }
    }
  }

  Future<void> _delete(Receipt receipt) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this receipt?'),
        content: const Text(
          'The photos are removed from this phone. The prices you saved from '
          'it stay in your history, and copies already in Google Drive are not deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _repo.delete(receipt);
    if (mounted) Navigator.of(context).pop();
  }

  Widget _pageView(ReceiptPage page) {
    if (page.hasLocal && File(page.localPath).existsSync()) {
      return InteractiveViewer(
        minScale: 1,
        maxScale: 4,
        child: Image.file(File(page.localPath), fit: BoxFit.contain),
      );
    }
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_done_outlined, size: 48, color: _green),
          SizedBox(height: 8),
          Text(
            'This page is stored in Google Drive',
            style: TextStyle(color: _ink),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _repo,
      builder: (context, _) {
        final receipt = _repo.receipts
            .where((r) => r.id == widget.receiptId)
            .firstOrNull;
        if (receipt == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.of(context).maybePop();
          });
          return const Scaffold(backgroundColor: _bg);
        }

        final hasDrive = receipt.pages.any((p) => p.driveFileId != null);
        final total = _items.fold<double>(0, (sum, i) => sum + i.price);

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
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                        child: Row(
                          children: [
                            IconButton(
                              onPressed: () => Navigator.maybePop(context),
                              icon: const Icon(
                                Icons.chevron_left,
                                size: 34,
                                color: _ink,
                              ),
                            ),
                            Expanded(
                              child: Center(
                                child: Text(
                                  receipt.store,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => _delete(receipt),
                              icon: const Icon(
                                Icons.delete_outline,
                                color: _ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                formatDate(receipt.date),
                                style: const TextStyle(
                                  color: Color(0xFF52606D),
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                height: 380,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F3F1),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: receipt.pages.isEmpty
                                    ? const Center(child: Text('No photo'))
                                    : PageView.builder(
                                        itemCount: receipt.pages.length,
                                        onPageChanged: (i) =>
                                            setState(() => _page = i),
                                        itemBuilder: (_, i) =>
                                            _pageView(receipt.pages[i]),
                                      ),
                              ),
                              if (receipt.pages.length > 1)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Center(
                                    child: Text(
                                      'Page ${_page + 1} of ${receipt.pages.length}  ·  swipe for the next page',
                                      style: const TextStyle(
                                        color: Color(0xFF52606D),
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 16),
                              const Text(
                                'Prices saved from this receipt',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (_items.isEmpty)
                                const Text(
                                  'None',
                                  style: TextStyle(color: Color(0xFF68737A)),
                                )
                              else
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: const Color(0xFFEFEFEA),
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      for (final item in _items)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 10,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  item.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: _ink,
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                '\$${item.price.toStringAsFixed(2)}',
                                                style: const TextStyle(
                                                  color: _ink,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      const Divider(height: 1),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        child: Row(
                                          children: [
                                            const Expanded(
                                              child: Text(
                                                'Total of these items',
                                                style: TextStyle(
                                                  color: Color(0xFF52606D),
                                                ),
                                              ),
                                            ),
                                            Text(
                                              '\$${total.toStringAsFixed(2)}',
                                              style: const TextStyle(
                                                color: _ink,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                height: 50,
                                child: OutlinedButton.icon(
                                  onPressed: hasDrive
                                      ? () => _openInDrive(receipt)
                                      : null,
                                  icon: const Icon(Icons.open_in_new),
                                  label: Text(
                                    hasDrive
                                        ? 'Open in Google Drive'
                                        : 'Not in Google Drive yet',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

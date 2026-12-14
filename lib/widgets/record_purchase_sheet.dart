import 'package:material_ui/material_ui.dart';

import '../data/market_data.dart';
import '../services/price_repository.dart';
import '../services/settings_store.dart';
import 'ui_kit.dart';

Future<bool> showRecordPurchaseSheet(
  BuildContext context, {
  required String itemName,
  String? store,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _RecordPurchaseSheet(itemName: itemName, store: store),
  );
  return saved ?? false;
}

class _RecordPurchaseSheet extends StatefulWidget {
  const _RecordPurchaseSheet({required this.itemName, this.store});

  final String itemName;
  final String? store;

  @override
  State<_RecordPurchaseSheet> createState() => _RecordPurchaseSheetState();
}

class _RecordPurchaseSheetState extends State<_RecordPurchaseSheet> {
  final _price = TextEditingController();
  late String _store = widget.store != null && kMalls.contains(widget.store)
      ? widget.store!
      : kMalls.contains(SettingsStore.instance.defaultMall)
      ? SettingsStore.instance.defaultMall
      : kMalls.first;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final price = double.tryParse(_price.text.replaceAll(',', '.').trim());
    if (price == null || price <= 0) {
      setState(() => _error = 'Enter a price above 0.');
      return;
    }
    if (widget.itemName.trim().length > 120 || price > 10000000) {
      setState(
        () => _error = 'The product name or price is too large to save.',
      );
      return;
    }
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await PriceRepository.instance.add(
        PriceEntry(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          item: widget.itemName.trim(),
          price: price,
          store: _store,
          date: _date,
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save this purchase: $error';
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
              'Record purchase',
              style: const TextStyle(
                color: kInk,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(widget.itemName, style: const TextStyle(color: kMuted)),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _store,
              decoration: const InputDecoration(
                labelText: 'Store',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final mall in kMalls)
                  DropdownMenuItem(value: mall, child: Text(mall)),
              ],
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _store = value);
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _price,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                prefixText: '\$',
                labelText: 'Price paid per item',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today_outlined),
              title: const Text('Purchase date'),
              subtitle: Text('${_date.month}/${_date.day}/${_date.year}'),
              onTap: _saving ? null : _pickDate,
            ),
            const SizedBox(height: 8),
            Text(
              SettingsStore.instance.sharePurchaseHistory
                  ? 'This will be added to your history and shared for community price comparison.'
                  : 'This will be saved privately. Turn on Share purchase prices in Settings to include it in community comparisons.',
              style: const TextStyle(color: kMuted, fontSize: 12),
            ),
            const SizedBox(height: 14),
            GreenButton(
              label: _saving ? 'Saving…' : 'Save purchase',
              icon: Icons.receipt_long_outlined,
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}

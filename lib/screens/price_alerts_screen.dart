import 'package:material_ui/material_ui.dart';

import '../services/alert_repository.dart';
import '../services/price_repository.dart';
import '../utils/format.dart';
import '../widgets/alert_details_sheet.dart';
import '../widgets/ui_kit.dart';
import 'my_prices_screen.dart';

const _bg = Color(0xFFFCFCFA);
const _ink = Color(0xFF14211B);

class PriceAlertsScreen extends StatefulWidget {
  const PriceAlertsScreen({super.key});

  @override
  State<PriceAlertsScreen> createState() => _PriceAlertsScreenState();
}

class _PriceAlertsScreenState extends State<PriceAlertsScreen> {
  final _repo = AlertRepository.instance;

  @override
  void initState() {
    super.initState();
    _repo.load();
  }

  Widget _header(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
    child: Text(
      text,
      style: const TextStyle(
        color: _ink,
        fontSize: 16,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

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
                              'Price Alerts',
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
                        final alerts = _repo.alerts;
                        if (alerts.isEmpty) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(32),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.notifications_none_rounded,
                                    size: 60,
                                    color: Color(0xFFB3BDB7),
                                  ),
                                  SizedBox(height: 14),
                                  Text(
                                    'No price alerts yet',
                                    style: TextStyle(
                                      color: _ink,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'Pick an item and a target price. You will see it here as soon as a price you save reaches it.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xFF68737A),
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        final triggered = alerts
                            .where((a) => a.isTriggered)
                            .toList();
                        final active = alerts
                            .where((a) => !a.isTriggered)
                            .toList();
                        return ListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          children: [
                            if (triggered.isNotEmpty) ...[
                              _header('Reached your target'),
                              for (final a in triggered) _AlertTile(alert: a),
                            ],
                            if (active.isNotEmpty) ...[
                              _header('Watching'),
                              for (final a in active) _AlertTile(alert: a),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(32, 8, 32, 16),
                    child: Container(
                      height: 58,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(30),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF2FA354), Color(0xFF177A3A)],
                        ),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(30),
                          onTap: () => showCreateAlertSheet(context),
                          child: const Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.add, color: Colors.white, size: 26),
                                SizedBox(width: 8),
                                Text(
                                  'New Alert',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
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
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.alert});

  final PriceAlert alert;

  @override
  Widget build(BuildContext context) {
    final repo = AlertRepository.instance;
    final hit = alert.isTriggered;

    final subtitle = hit
        ? 'Reached \$${alert.triggeredPrice?.toStringAsFixed(2)} at ${alert.triggeredStore} · ${formatDate(alert.triggeredAt!)}'
        : 'Alert when it is \$${alert.targetPrice.toStringAsFixed(2)} or lower';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: hit ? const Color(0xFFBFE6C6) : const Color(0xFFEFEFEA),
          ),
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
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('price-alert-${alert.id}'),
            onTap: () => showAlertDetails(context, alert),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
              child: Row(
                children: [
                  ItemAvatar(name: alert.item, image: alert.image, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          alert.item,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: Color(0xFF52606D),
                            fontSize: 13,
                          ),
                        ),
                        if (hit)
                          Text(
                            'Target was \$${alert.targetPrice.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: Color(0xFF8A968F),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (hit)
                    TextButton(
                      onPressed: () => repo.rearm(alert.id),
                      child: const Text('Watch again'),
                    ),
                  IconButton(
                    tooltip: 'Delete alert',
                    onPressed: () => repo.delete(alert.id),
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Color(0xFF68737A),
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

/// Opens the "New price alert" sheet. [itemName] and [suggestedTarget] are
/// optional starting values (used by the Compare Prices screen).

Future<void> showCreateAlertSheet(
  BuildContext context, {
  String? itemName,
  String? image,
  double? suggestedTarget,
}) async {
  final messenger = ScaffoldMessenger.of(context);

  final custom = await PriceRepository.instance.loadItems();

  final images = <String, String>{
    for (final i in kDefaultTrackedItems) i.name: i.image,
    for (final c in custom) c.name: c.image ?? '',
  };

  if (itemName != null) {
    images.putIfAbsent(itemName, () => image ?? '');
  }

  if (!context.mounted || images.isEmpty) return;

  final result = await showModalBottomSheet<_AlertSheetResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _CreateAlertSheet(
      images: images,
      initialItem: itemName,
      suggestedTarget: suggestedTarget,
    ),
  );

  if (!context.mounted || result == null) return;

  messenger.showSnackBar(
    SnackBar(
      content: Text(
        'Alert set: ${result.item} at \$${result.target.toStringAsFixed(2)} or lower',
      ),
    ),
  );
}

class _AlertSheetResult {
  final String item;
  final double target;

  const _AlertSheetResult({required this.item, required this.target});
}

class _CreateAlertSheet extends StatefulWidget {
  final Map<String, String> images;
  final String? initialItem;
  final double? suggestedTarget;

  const _CreateAlertSheet({
    required this.images,
    this.initialItem,
    this.suggestedTarget,
  });

  @override
  State<_CreateAlertSheet> createState() => _CreateAlertSheetState();
}

class _CreateAlertSheetState extends State<_CreateAlertSheet> {
  late final TextEditingController _controller;
  late String _selected;

  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();

    _selected = widget.initialItem ?? widget.images.keys.first;

    _controller = TextEditingController(
      text: widget.suggestedTarget == null
          ? ''
          : widget.suggestedTarget!.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _createAlert() async {
    final target = double.tryParse(
      _controller.text.replaceAll(',', '.').trim(),
    );

    if (target == null || target <= 0) {
      setState(() => _error = 'Enter a price above 0');
      return;
    }

    if (_saving) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await AlertRepository.instance.create(
        item: _selected,
        image: widget.images[_selected],
        target: target,
      );

      if (!mounted) return;

      Navigator.pop(
        context,
        _AlertSheetResult(item: _selected, target: target),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _saving = false;
        _error = 'Could not create alert. Please try again.';
      });

      debugPrint('Create alert failed: $e');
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
            const Text(
              'New price alert',
              style: TextStyle(
                color: _ink,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Item',
              style: TextStyle(
                color: Color(0xFF52606D),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final name in widget.images.keys)
                  ChoiceChip(
                    label: Text(name),
                    selected: name == _selected,
                    onSelected: _saving
                        ? null
                        : (_) {
                            setState(() {
                              _selected = name;
                            });
                          },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Alert me when the price is this or lower',
              style: TextStyle(
                color: Color(0xFF52606D),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _controller,
              enabled: !_saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                prefixText: '\$',
                errorText: _error,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: _saving ? null : _createAlert,
                child: Text(_saving ? 'Saving...' : 'Set Alert'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

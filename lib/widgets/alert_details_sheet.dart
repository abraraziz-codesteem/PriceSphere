import 'package:material_ui/material_ui.dart' hide Thumb;

import '../data/catalog_helpers.dart';
import '../services/alert_repository.dart';
import '../services/market_repository.dart';
import '../utils/format.dart';
import 'ui_kit.dart';

/// Opens the details of a saved price alert.
/// Call it when an alert in the Price Alerts list is tapped:
/// `showAlertDetails(context, alert)`.
Future<void> showAlertDetails(BuildContext context, PriceAlert alert) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _AlertDetailsSheet(alert: alert, rootContext: context),
  );
}

class _AlertDetailsSheet extends StatelessWidget {
  const _AlertDetailsSheet({required this.alert, required this.rootContext});

  final PriceAlert alert;
  final BuildContext rootContext;

  Widget _line(String label, String value, {Color color = kInk}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: const TextStyle(color: kMuted, fontSize: 14),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: color,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _rearm(BuildContext sheetContext) async {
    final messenger = ScaffoldMessenger.of(rootContext);
    await AlertRepository.instance.rearm(alert.id);
    if (sheetContext.mounted) Navigator.of(sheetContext).pop();
    messenger.showSnackBar(
      SnackBar(content: Text('Watching ${alert.item} again')),
    );
  }

  Future<void> _delete(BuildContext sheetContext) async {
    final ok = await showDialog<bool>(
      context: sheetContext,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this alert?'),
        content: Text(
          'You will no longer be told when ${alert.item} reaches '
          '${money(alert.targetPrice)}.',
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
    final messenger = ScaffoldMessenger.of(rootContext);
    await AlertRepository.instance.delete(alert.id);
    if (sheetContext.mounted) Navigator.of(sheetContext).pop();
    messenger.showSnackBar(const SnackBar(content: Text('Alert deleted')));
  }

  @override
  Widget build(BuildContext context) {
    final triggered = alert.isTriggered;
    final product = findProductByName(alert.item);
    final best = product == null
        ? null
        : MarketRepository.instance.compare(product).best;

    var below = 0.0;
    if (triggered && alert.triggeredPrice != null) {
      below = alert.targetPrice - alert.triggeredPrice!;
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ItemAvatar(name: alert.item, image: alert.image, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    alert.item,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: kInk,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Pill(
                  triggered ? 'Reached' : 'Watching',
                  bg: triggered
                      ? const Color(0xFFE2F4E6)
                      : const Color(0xFFFFF4DC),
                  fg: triggered ? kGreen : const Color(0xFF8A5A00),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            _line('Your target price', money(alert.targetPrice)),
            _line('Alert created', formatDate(alert.createdAt)),
            if (triggered) ...[
              _line('Reached on', formatDate(alert.triggeredAt!)),
              if (alert.triggeredPrice != null)
                _line(
                  'Price found',
                  '${money(alert.triggeredPrice!)}'
                      '${alert.triggeredStore == null ? '' : ' at ${alert.triggeredStore}'}',
                  color: kGreen,
                ),
              if (alert.triggeredPrice != null)
                _line(
                  'Compared with your target',
                  below > 0
                      ? '${money(below)} below your target'
                      : 'Exactly your target',
                ),
            ] else
              _line(
                'Status',
                'Watching until a saved price is at or below your target',
              ),
            if (best != null && best.price != null) ...[
              const Divider(height: 1),
              _line(
                'Cheapest known now',
                '${money(best.price!)} at ${best.mall}',
              ),
              _line(
                'Compared with your target',
                best.price! <= alert.targetPrice
                    ? 'At or below your target'
                    : '${money(best.price! - alert.targetPrice)} above your target',
                color: best.price! <= alert.targetPrice
                    ? kGreen
                    : const Color(0xFFE08A00),
              ),
            ],
            const SizedBox(height: 16),
            if (triggered) ...[
              GreenButton(
                label: 'Watch again',
                icon: Icons.refresh,
                onPressed: () => _rearm(context),
              ),
              const SizedBox(height: 10),
            ],
            GreenButton(
              label: 'Delete alert',
              icon: Icons.delete_outline,
              outlined: true,
              onPressed: () => _delete(context),
            ),
          ],
        ),
      ),
    );
  }
}

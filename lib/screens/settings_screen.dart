import 'package:material_ui/material_ui.dart';

import '../data/market_data.dart';
import '../services/alert_repository.dart';
import '../services/app_database.dart';
import '../services/community_repository.dart';
import '../services/drive_service.dart';
import '../services/market_repository.dart';
import '../services/profile_repository.dart';
import '../services/receipt_repository.dart';
import '../services/settings_store.dart';
import '../widgets/ui_kit.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _s = SettingsStore.instance;

  Widget _row(
    String label,
    String value,
    VoidCallback? onTap, {
    Color color = kInk,
  }) {
    return SoftCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: kMuted, fontSize: 14),
            ),
          ),
          if (onTap != null) const Icon(Icons.chevron_right, color: kInk),
        ],
      ),
    );
  }

  Widget _heading(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Text(
      t,
      style: const TextStyle(
        color: kMuted,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Future<void> _edit(
    String title,
    String current,
    Future<void> Function(String) save, {
    TextInputType? keyboard,
  }) async {
    final v = await promptText(
      context,
      title: title,
      initial: current,
      keyboard: keyboard,
    );
    if (v != null) await save(v);
  }

  Future<void> _pickMall() async {
    final mall = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in kMalls)
              ListTile(
                leading: MallLogo(m, size: 32),
                title: Text(m),
                trailing: m == _s.defaultMall
                    ? const Icon(Icons.check, color: kGreen)
                    : null,
                onTap: () => Navigator.of(ctx).pop(m),
              ),
          ],
        ),
      ),
    );
    if (mall != null) await _s.setDefaultMall(mall);
  }

  Future<void> _wipe() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete all my data?'),
        content: const Text(
          'This removes your prices, items, receipts, alerts, shopping list and posts from this phone. '
          'Receipt photos already in Google Drive are not deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);

    try {
      for (final r in [...ReceiptRepository.instance.receipts]) {
        await ReceiptRepository.instance.delete(
          r,
        ); // also removes the photo files
      }
      final db = await AppDatabase.instance.database;
      for (final t in [
        'entries',
        'items',
        'alerts',
        'product_prices',
        'shopping_items',
        'posts',
      ]) {
        await db.delete(t);
      }
      // People you follow and your comments.
      await CommunityRepository.instance.clearAll();
      await Future.wait([
        ReceiptRepository.instance.load(),
        AlertRepository.instance.load(),
        MarketRepository.instance.load(),
        ShoppingRepository.instance.load(),
        PostRepository.instance.load(),
      ]);
      messenger.showSnackBar(const SnackBar(content: Text('All data deleted')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not delete: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScreenFrame(
      title: 'Settings',
      child: ListenableBuilder(
        listenable: _s,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
          children: [
            _heading('PROFILE'),
            // The name is the same one the Profile page, the Home greeting
            // and Community use.
            ValueListenableBuilder<ProfileData>(
              valueListenable: ProfileRepository.instance.profile,
              builder: (context, profile, _) => _row(
                'Name',
                profile.name,
                () => _edit(
                  'Your name',
                  profile.name,
                  (v) => ProfileRepository.instance.save(
                    name: v,
                    photo: profile.photo,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            // The email can be seen but not changed.
            _row('Email', _s.email, null),
            const Padding(
              padding: EdgeInsets.fromLTRB(6, 6, 6, 0),
              child: Text(
                "Your email can't be changed.",
                style: TextStyle(color: kMuted, fontSize: 12),
              ),
            ),
            _heading('SHOPPING'),
            _row('Default mall', _s.defaultMall, _pickMall),
            _heading('BACKUP'),
            ValueListenableBuilder<String?>(
              valueListenable: DriveService.instance.email,
              builder: (_, email, _) => _row(
                'Google Drive',
                email ?? 'Not connected (connect it in Profile)',
                null,
              ),
            ),
            _heading('ABOUT'),
            _row('PriceSphere', 'Version 1.0.0', null),
            const SizedBox(height: 8),
            _row('Delete all my data', '', _wipe, color: Colors.red),
          ],
        ),
      ),
    );
  }
}

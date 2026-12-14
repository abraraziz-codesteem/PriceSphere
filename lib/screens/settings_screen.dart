import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/market_data.dart';
import '../services/alert_repository.dart';
import '../services/app_database.dart';
import '../services/auth_service.dart';
import '../services/community_repository.dart';
import '../services/drive_service.dart';
import '../services/messaging_repository.dart';
import '../services/market_repository.dart';
import '../services/profile_repository.dart';
import '../services/receipt_repository.dart';
import '../services/shared_price_repository.dart';
import '../services/settings_store.dart';
import '../services/user_data_sync.dart';
import '../widgets/ui_kit.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _s = SettingsStore.instance;
  bool _deletingAccount = false;

  Widget _row(
    String label,
    String value,
    VoidCallback? onTap, {
    Color color = kInk,
    bool compactTrailingIcon = false,
  }) {
    return SoftCard(
      onTap: onTap,
      child: Row(
        children: [
          if (compactTrailingIcon)
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            )
          else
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
          if (!compactTrailingIcon)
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
          'This removes your prices, items, receipt records, alerts, shopping list and posts from this account and device. '
          'Receipt photos already stored in Google Drive are not deleted.',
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
      await _s.setSharePurchaseHistory(false);
      final uid = AuthService.instance.currentUser?.uid;
      if (uid != null) {
        await SharedPriceRepository.instance.deleteOwnedPrices(uid);
        await MessagingRepository.instance.deleteAuthoredMessages(uid);
      }
      await UserDataSync.instance.deleteAll();
      await ReceiptRepository.instance.load();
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

  Future<String?> _askForPassword() async {
    return showDialog<String>(
      context: context,
      builder: (_) => const _PasswordConfirmationDialog(),
    );
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Are you sure you want to sign out of PriceSphere?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await AuthService.instance.signOut();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not sign out: $error')));
      }
    }
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'This permanently deletes your sign-in account and its synced '
          'PriceSphere data. Receipt photos stored on this device or in Google '
          'Drive are not deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    String? password;
    if (AuthService.instance.requiresPasswordReauthentication) {
      password = await _askForPassword();
      if (password == null || password.isEmpty || !mounted) return;
    }

    setState(() => _deletingAccount = true);
    try {
      try {
        await AuthService.instance.deleteAccount(password: password);
      } on GoogleSignInException catch (error) {
        if (error.code != GoogleSignInExceptionCode.canceled && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Could not delete account: ${AuthService.messageFor(error)}',
              ),
            ),
          );
        }
      } on FirebaseAuthException catch (error) {
        if ((error.code != 'requires-recent-login' &&
                error.code != 'requires-password-confirmation') ||
            !AuthService.instance.requiresPasswordReauthentication) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Could not delete account: ${AuthService.messageFor(error)}',
                ),
              ),
            );
          }
          return;
        }

        final retryPassword = password ?? await _askForPassword();
        if (retryPassword == null || retryPassword.isEmpty || !mounted) return;
        try {
          await AuthService.instance.deleteAccount(password: retryPassword);
        } catch (retryError) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Could not delete account: ${AuthService.messageFor(retryError)}',
                ),
              ),
            );
          }
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Could not delete account: ${AuthService.messageFor(error)}',
              ),
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _deletingAccount = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ScreenFrame(
          title: 'Settings',
          child: ListenableBuilder(
            listenable: Listenable.merge([
              _s,
              UserDataSync.instance,
              SharedPriceRepository.instance,
            ]),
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
                    () => _edit('Your name', profile.name, (v) async {
                      await ProfileRepository.instance.save(
                        name: v,
                        photo: profile.photo,
                      );
                      await _s.setName(v.trim());
                    }),
                  ),
                ),
                const SizedBox(height: 8),
                // The email can be seen but not changed.
                _row(
                  'Email',
                  AuthService.instance.currentUser?.email ?? _s.email,
                  null,
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(6, 6, 6, 0),
                  child: Text(
                    "Your email can't be changed.",
                    style: TextStyle(color: kMuted, fontSize: 12),
                  ),
                ),
                _heading('SHOPPING'),
                _row('Default mall', _s.defaultMall, _pickMall),
                _heading('COMMUNITY'),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  title: const Text('Share purchase prices'),
                  subtitle: const Text(
                    'Share matching product, price, store, and purchase date '
                    'with signed-in users. Your name and receipt images are '
                    'not shared.',
                  ),
                  value: _s.sharePurchaseHistory,
                  onChanged: (enabled) async {
                    if (enabled) {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Share purchase prices?'),
                          content: const Text(
                            'Your matching purchase records (product, price, '
                            'store, and date) will be visible to signed-in '
                            'PriceSphere users. You can turn sharing off at '
                            'any time to remove them.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Share prices'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed != true) return;
                    }

                    try {
                      await _s.setSharePurchaseHistory(enabled);
                    } catch (error) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Could not update price sharing: $error',
                            ),
                          ),
                        );
                      }
                    }
                  },
                ),
                _heading('BACKUP'),
                ValueListenableBuilder<String?>(
                  valueListenable: DriveService.instance.email,
                  builder: (_, email, _) =>
                      _row('Google Drive', email ?? 'Not connected ', null),
                ),
                _heading('ABOUT'),
                if (_s.syncError != null ||
                    UserDataSync.instance.syncError != null ||
                    SharedPriceRepository.instance.syncError != null ||
                    UserDataSync.instance.isMigrating)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      UserDataSync.instance.isMigrating
                          ? 'Uploading existing data to Firebase…'
                          : 'Sync issue: ${SharedPriceRepository.instance.syncError ?? UserDataSync.instance.syncError ?? _s.syncError}',
                      style: TextStyle(
                        color: UserDataSync.instance.isMigrating
                            ? kMuted
                            : Colors.red,
                        fontSize: 13,
                      ),
                    ),
                  ),
                _row('PriceSphere', 'Version 1.0.0', null),
                const SizedBox(height: 8),
                _row('Delete all my data', '', _wipe, color: Colors.red),
                _heading('ACCOUNT'),
                _row('Sign out', '', _signOut, compactTrailingIcon: true),
                _row(
                  'Delete account',
                  '',
                  _deleteAccount,
                  color: Colors.red,
                  compactTrailingIcon: true,
                ),
              ],
            ),
          ),
        ),
        if (_deletingAccount) ...[
          const ModalBarrier(dismissible: false, color: Color(0x55000000)),
          const Center(
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Deleting account…'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PasswordConfirmationDialog extends StatefulWidget {
  const _PasswordConfirmationDialog();

  @override
  State<_PasswordConfirmationDialog> createState() =>
      _PasswordConfirmationDialogState();
}

class _PasswordConfirmationDialogState
    extends State<_PasswordConfirmationDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Confirm your password'),
    content: TextField(
      controller: _controller,
      obscureText: true,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Password'),
      onSubmitted: (value) => Navigator.of(context).pop(value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_controller.text),
        child: const Text('Continue'),
      ),
    ],
  );
}

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../services/market_repository.dart';
import 'settings_screen.dart';
import 'shopping_list_screen.dart';
import '../services/profile_repository.dart';
import 'edit_profile_screen.dart';
import '../services/alert_repository.dart';
import '../services/receipt_repository.dart';
import 'my_receipts_screen.dart';
import 'price_alerts_screen.dart';
import '../services/drive_service.dart';
import '../services/price_repository.dart';
import 'my_prices_screen.dart';

/// Profile screen (bottom bar tab).
/// Menu rows: My Receipts, Shopping List, Price Alerts, Settings.
class ProfileScreen extends StatefulWidget {
  final String userName;
  final String userEmail;
  final String avatarAsset; // your profile photo
  final int priceAlertCount; // sample value until alerts are built
  final int receiptCount; // sample value until receipts are built

  const ProfileScreen({
    super.key,
    this.userName = 'Alex Carter',
    this.userEmail = 'alex@pricesphere.com',
    this.avatarAsset = 'assets/images/profile.png',
    this.priceAlertCount = 3,
    this.receiptCount = 12,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _bg = Color(0xFFFCFCFA);
  static const _ink = Color(0xFF14211B);
  static const _green = Color(0xFF1E7F4F);
  bool _driveBusy = false;

  @override
  void initState() {
    super.initState();
    PriceRepository.instance.refreshReceiptCount();
    AlertRepository.instance.load();
    ShoppingRepository.instance.load();
  }

  Future<void> _toggleDrive() async {
    final service = DriveService.instance;

    if (service.isConnected) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Disconnect Google Drive?'),
          content: const Text(
            'New receipts will no longer be saved to your Drive. '
            'Receipts already in your Drive stay there.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Disconnect'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      setState(() => _driveBusy = true);
      await service.disconnect();
      ReceiptRepository.instance.uploadPending();
    } else {
      setState(() => _driveBusy = true);
      try {
        await service.connect();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
        }
      }
    }
    if (mounted) setState(() => _driveBusy = false);
  }

  Widget _driveRow() {
    return ValueListenableBuilder<String?>(
      valueListenable: DriveService.instance.email,
      builder: (context, email, _) {
        final connected = email != null;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DecoratedBox(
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
                onTap: _driveBusy ? null : _toggleDrive,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.cloud_outlined, size: 28, color: _ink),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Google Drive',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _ink,
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              connected ? email : 'Not connected',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF68737A),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_driveBusy)
                        const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      else
                        _pill(
                          connected ? 'Connected' : 'Connect',
                          bg: connected ? const Color(0xFFE2F4E6) : _green,
                          fg: connected ? _green : Colors.white,
                          maxWidth: 120,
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

  // ------------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.15,
      child: Scaffold(
        backgroundColor: _bg,
        body: Stack(
          children: [
            // Soft green circles in the top-right corner
            Positioned(
              top: -90,
              right: -70,
              child: Container(
                width: 260,
                height: 260,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFE9F8DF), Color(0xFFCDEFBB)],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                    child: Column(
                      children: [
                        const Text(
                          'Profile',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 22),
                        _header(),
                        const SizedBox(height: 24),
                        ValueListenableBuilder<int>(
                          valueListenable:
                              PriceRepository.instance.receiptCount,
                          builder: (context, count, _) => _row(
                            icon: Icons.assignment_turned_in_outlined,
                            title: 'My Receipts',
                            badge: count > 0 ? '$count' : null,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const MyReceiptsScreen(),
                                ),
                              );
                            },
                          ),
                        ),
                        _driveRow(),
                        ListenableBuilder(
                          listenable: ShoppingRepository.instance,
                          builder: (context, _) {
                            final open = ShoppingRepository.instance.openCount;
                            return _row(
                              icon: Icons.shopping_cart_outlined,
                              title: 'Shopping List',
                              badge: open > 0 ? '$open' : null,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ShoppingListScreen(),
                                ),
                              ),
                            );
                          },
                        ),
                        ValueListenableBuilder<int>(
                          valueListenable: AlertRepository.instance.activeCount,
                          builder: (context, count, _) => _row(
                            icon: Icons.notifications_none_rounded,
                            title: 'Price Alerts',
                            badge: count > 0 ? '$count' : null,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const PriceAlertsScreen(),
                                ),
                              );
                            },
                          ),
                        ),
                        _row(
                          icon: Icons.settings_outlined,
                          title: 'Settings',
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const SettingsScreen(),
                              ),
                            );
                            if (mounted) {
                              setState(() {}); // shows a changed name
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: 3, // Profile
          onTap: (i) {
            final nav = Navigator.of(context);
            if (i == 0) {
              nav.popUntil((route) => route.isFirst);
            } else if (i == 1) {
              nav.popUntil((route) => route.isFirst);
              nav.push(
                MaterialPageRoute(builder: (_) => const MyPricesScreen()),
              );
            } else if (i == 2) {
              nav.pushNamed('/community');
            }
          },
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          elevation: 12,
          selectedItemColor: _green,
          unselectedItemColor: const Color(0xFF2B2B2B),
          selectedFontSize: 12,
          unselectedFontSize: 12,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.signal_cellular_alt_rounded),
              label: 'My Prices',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.people_outline),
              label: 'Community',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------------- header

  Widget _header() {
    return LayoutBuilder(
      builder: (context, box) {
        final size = (box.maxWidth * 0.25).clamp(70.0, 110.0);

        return ValueListenableBuilder<ProfileData>(
          valueListenable: ProfileRepository.instance.profile,
          builder: (context, profile, _) {
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          EditProfileScreen(avatarAsset: widget.avatarAsset),
                    ),
                  );
                },
                child: Row(
                  children: [
                    Stack(
                      children: [
                        SizedBox(
                          width: size,
                          height: size,
                          child: ClipOval(
                            child: profile.photo != null
                                ? Image.memory(
                                    profile.photo!,
                                    width: size,
                                    height: size,
                                    fit: BoxFit.cover,
                                  )
                                : Image.asset(
                                    widget.avatarAsset,
                                    width: size,
                                    height: size,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) {
                                      return Container(
                                        color: const Color(0xFFE3F4D8),
                                        alignment: Alignment.center,
                                        child: Text(
                                          profile.initial,
                                          style: TextStyle(
                                            color: _green,
                                            fontSize: size * 0.45,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: _green,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 2.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.edit,
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                profile.name,
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              StreamBuilder<User?>(
                                stream: AuthService.instance.authStateChanges,
                                initialData: AuthService.instance.currentUser,
                                builder: (context, snapshot) => Text(
                                  snapshot.data?.email ??
                                      (snapshot.data == null
                                          ? widget.userEmail
                                          : ''),
                                  style: const TextStyle(
                                    color: Color(0xFF2B3A33),
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ------------------------------------------------------------- menu row
  Widget _row({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    String? badge, // count bubble, e.g. "12"
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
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
            child: LayoutBuilder(
              builder: (context, box) {
                // Very narrow window: drop the chevron, tighten spacing and
                // cap the badge so the title always keeps some room.
                final compact = box.maxWidth < 260;
                final badgeMax = compact ? box.maxWidth * 0.4 : 120.0;

                return Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 12 : 16,
                    vertical: 16,
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: compact ? 24 : 28, color: _ink),
                      SizedBox(width: compact ? 8 : 14),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        _pill(
                          badge,
                          bg: const Color(0xFFEFEFEA),
                          maxWidth: badgeMax,
                        ),
                      ],
                      if (!compact) ...[
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right, size: 26, color: _ink),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(
    String text, {
    required Color bg,
    Color fg = _ink,
    required double maxWidth,
  }) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: fg,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

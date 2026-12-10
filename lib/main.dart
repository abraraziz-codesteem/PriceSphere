import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'screens/community_screen.dart';
import 'screens/my_prices_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/profile_screen.dart';
import 'services/drive_service.dart';
import 'services/receipt_repository.dart';
import 'services/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SettingsStore.instance.load();
  // Silently reconnects Google Drive, then uploads waiting receipts.
  unawaited(
    DriveService.instance.restore().then(
      (_) => ReceiptRepository.instance.uploadPending(),
    ),
  );
  runApp(const PriceSphereApp());
}

class PriceSphereApp extends StatelessWidget {
  const PriceSphereApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PriceSphere',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, fontFamily: 'Roboto'),
      home: const OnboardingScreen(),
      routes: {
        '/community': (_) => const CommunityScreen(),
        '/my-prices': (_) => const MyPricesScreen(),
        '/profile': (_) => const ProfileScreen(),
      },
    );
  }
}

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';
import 'screens/auth_screen.dart';
import 'screens/community_screen.dart';
import 'screens/home_screen.dart';
import 'screens/my_prices_screen.dart';
import 'screens/profile_screen.dart';
import 'services/auth_service.dart';
import 'services/drive_service.dart';
import 'services/profile_repository.dart';
import 'services/receipt_repository.dart';
import 'services/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await ProfileRepository.instance.load();
  await SettingsStore.instance.load();
  // Silently reconnects Google Drive, then uploads waiting receipts.
  unawaited(
    DriveService.instance.restore().then(
      (_) => ReceiptRepository.instance.uploadPending(),
    ),
  );
  debugPrint('Firebase project: ${Firebase.app().options.projectId}');
  runApp(const PriceSphereApp());
}

class PriceSphereApp extends StatelessWidget {
  const PriceSphereApp({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService.instance.authStateChanges,
      initialData: AuthService.instance.currentUser,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return MaterialApp(
            home: Scaffold(
              body: Center(
                child: Text(
                  'Could not check your sign-in status: ${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const MaterialApp(
            home: Scaffold(body: Center(child: CircularProgressIndicator())),
          );
        }

        final user = snapshot.data;
        return MaterialApp(
          key: ValueKey(user?.uid ?? 'signed-out'),
          title: 'PriceSphere',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(useMaterial3: true, fontFamily: 'Roboto'),
          home: user == null ? const AuthScreen() : const HomeScreen(),
          routes: {
            '/community': (_) => const CommunityScreen(),
            '/my-prices': (_) => const MyPricesScreen(),
            '/profile': (_) => const ProfileScreen(),
          },
        );
      },
    );
  }
}

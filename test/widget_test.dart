import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:price_sphere_app/screens/add_price_screen.dart';
import 'package:price_sphere_app/screens/community_screen.dart';
import 'package:price_sphere_app/screens/edit_profile_screen.dart';
import 'package:price_sphere_app/screens/home_screen.dart';
import 'package:price_sphere_app/screens/my_prices_screen.dart';
import 'package:price_sphere_app/screens/onboarding_screen.dart';
import 'package:price_sphere_app/screens/price_alerts_screen.dart';
import 'package:price_sphere_app/data/catalog_helpers.dart';
import 'package:price_sphere_app/data/market_data.dart';
import 'package:price_sphere_app/services/alert_repository.dart';
import 'package:price_sphere_app/services/app_database.dart';
import 'package:price_sphere_app/services/market_repository.dart';
import 'package:price_sphere_app/services/profile_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as sqflite_ffi;

const _mobileViewports = [
  Size(320, 568),
  Size(360, 640),
  Size(390, 844),
  Size(430, 932),
];

Future<void> _waitForDatabaseCallbacks(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pump();
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    sqflite_ffi.sqfliteFfiInit();
    sqflite_ffi.databaseFactory = sqflite_ffi.databaseFactoryFfiNoIsolate;
  });

  test('beauty and audio product emojis are distinct', () {
    expect(emojiFor('Shampoo', categoryId: 'beauty'), '🧴');
    expect(emojiFor('Face Wash', categoryId: 'beauty'), '🫧');
    expect(emojiForProduct(kProductById['sony-xm5']!), '🎧');
    expect(emojiForProduct(kProductById['airpods-pro']!), '🎵');
    expect(emojiForProduct(kProductById['face-cream']!), '🫧');
  });

  testWidgets('desktop database initializes its FFI factory before opening', (
    tester,
  ) async {
    final database = await tester.runAsync(() => AppDatabase.instance.database);

    expect(database?.isOpen, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Amazon logo is bundled at the lowercase asset path', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Image(image: AssetImage('assets/logos/amazon.png')),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('onboarding fits compact and tall mobile viewports', (
    tester,
  ) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    for (final viewport in _mobileViewports) {
      tester.view
        ..physicalSize = viewport
        ..devicePixelRatio = 1;

      await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Viewport $viewport');
    }

    final getStartedButton = find.widgetWithText(ElevatedButton, 'Get Started');
    expect(932 - tester.getBottomRight(getStartedButton).dy, lessThan(110));
  });

  testWidgets('home fits compact and tall mobile viewports', (tester) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    for (final viewport in _mobileViewports) {
      tester.view
        ..physicalSize = viewport
        ..devicePixelRatio = 1;

      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Viewport $viewport');
    }

    final nextDealButton = find.byTooltip('Next deal');
    final homeTab = find.text('Home');
    expect(
      tester.getBottomRight(nextDealButton).dy,
      lessThan(tester.getTopLeft(homeTab).dy),
    );
  });

  testWidgets('home search finds and opens catalog products', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await _waitForDatabaseCallbacks(tester);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('home-product-search')),
      'airpods',
    );
    await tester.pumpAndSettle();

    final product = find.text('Apple AirPods Pro');
    expect(product, findsOneWidget);
    await tester.tap(product);
    await tester.pumpAndSettle();

    expect(find.text('Best price'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('edit profile shows its existing avatar image', (tester) async {
    final profile = ProfileRepository.instance;
    profile.profile.value = const ProfileData(name: 'Chris');
    addTearDown(() {
      profile.profile.value = const ProfileData(
        name: ProfileRepository.defaultName,
      );
    });

    await tester.pumpWidget(const MaterialApp(home: EditProfileScreen()));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('edit-profile-default-avatar')),
      findsOneWidget,
    );
    expect(find.text('C'), findsNothing);
  });

  testWidgets('home deal arrow cycles through three banner images', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Real deals shared by the community'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('deal-banner-headphones')),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byTooltip('Next deal'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Next deal'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.byKey(const ValueKey('deal-banner-headphones')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('deal-banner-beauty')), findsOneWidget);
    await tester.pumpAndSettle();

    for (final banner in ['sports', 'headphones']) {
      await tester.tap(find.byTooltip('Next deal'));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('deal-banner-$banner')), findsOneWidget);
      expect(find.text('Real deals shared by the community'), findsOneWidget);
    }

    await tester.tap(find.byTooltip('Next deal'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deal-banner-beauty')), findsOneWidget);
    expect(find.text('Sony WH-1000XM5 Headphones'), findsNothing);
  });

  testWidgets('Add Price TextField has MaterialLocalizations', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AddPriceScreen(
          items: [
            TrackedItem(
              name: 'Milk 1L',
              image: '',
              last: 1.95,
              change: 0,
              history: {},
            ),
          ],
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('My Prices insights shows tracked item summaries', (
    tester,
  ) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;

    await tester.pumpWidget(const MaterialApp(home: MyPricesScreen()));
    expect(find.text(r'Last: $1.95'), findsOneWidget);
    expect(find.text(r'Last: $3.49'), findsOneWidget);
    expect(find.text(r'Last: $6.99'), findsOneWidget);
    expect(find.text(r'Last: $349.99'), findsOneWidget);
    expect(find.text('+8.3%'), findsOneWidget);
    expect(find.text('+12.9%'), findsOneWidget);
    expect(find.text('+5.1%'), findsOneWidget);
    expect(find.text('−12.0%'), findsOneWidget);

    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();

    expect(find.text('My Price Insights'), findsOneWidget);
    expect(find.text('Price Changes (Your Items)'), findsOneWidget);
    expect(find.text('+14.2%'), findsOneWidget);
    expect(find.text('4 items'), findsOneWidget);
    expect(find.text('+18.6%'), findsOneWidget);
    expect(find.text('1 item'), findsOneWidget);
    expect(find.text('-12.0%'), findsOneWidget);
    expect(find.text('2 items'), findsOneWidget);
    expect(find.text('0.0%'), findsOneWidget);
    expect(find.text('Add Price'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('6M'));
    await tester.pumpAndSettle();
    expect(find.text('(last 6 months)'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('My Prices'), findsNWidgets(2));
    expect(find.text('Add Price'), findsOneWidget);
  });

  testWidgets('tapping Milk opens its price history page', (tester) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;

    await tester.pumpWidget(const MaterialApp(home: MyPricesScreen()));
    expect(tester.takeException(), isNull, reason: 'My Prices item list');
    await tester.tap(find.text('Milk 1L'));
    await tester.pumpAndSettle();

    expect(find.text('My History'), findsOneWidget);
    expect(find.text('+62.5%'), findsOneWidget);
    expect(find.text('Your purchase prices (per 1L)'), findsOneWidget);
    expect(find.text('2021'), findsNWidgets(2));
    expect(find.text('2025'), findsNWidgets(2));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Market Prices'));
    await tester.pumpAndSettle();
    expect(find.text('Compare Prices'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('My History'), findsOneWidget);
  });

  testWidgets('Community shows deal feed and category filters', (tester) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;

    await tester.pumpWidget(
      MaterialApp(
        home: const CommunityScreen(),
        routes: {
          '/my-prices': (_) => const Scaffold(body: Text('My Prices route')),
          '/profile': (_) => const Scaffold(body: Text('Profile route')),
        },
      ),
    );
    await _waitForDatabaseCallbacks(tester);
    await tester.pumpAndSettle();

    expect(find.text('Community'), findsNWidgets(2));
    expect(find.text('Deals'), findsOneWidget);
    expect(find.textContaining('Found this at Walmart'), findsOneWidget);
    expect(find.textContaining('Sony WH-1000XM5'), findsOneWidget);
    expect(find.textContaining('Milk 1L is \$1.89'), findsOneWidget);
    expect(find.text('142'), findsOneWidget);
    expect(find.text('28'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('community-avatar-emma-headphones')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('community-avatar-james-milk')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Discussions'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Has anyone found a good deal'), findsOneWidget);
    final authorPosition = tester.getTopLeft(find.text('Emma R.'));
    final categoryPosition = tester.getTopLeft(find.text('Electronics').last);
    expect(categoryPosition.dy, closeTo(authorPosition.dy, 8));
    expect(categoryPosition.dx, greaterThan(authorPosition.dx));

    await tester.tap(find.text('My Prices').last);
    await tester.pumpAndSettle();
    expect(find.text('My Prices route'), findsOneWidget);
  });

  testWidgets('Home Community tab opens the Community screen', (tester) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;

    await tester.pumpWidget(
      MaterialApp(
        home: const HomeScreen(),
        routes: {
          '/community': (_) => const CommunityScreen(),
          '/my-prices': (_) => const Scaffold(body: Text('My Prices route')),
          '/profile': (_) => const Scaffold(body: Text('Profile route')),
        },
      ),
    );
    await tester.tap(find.text('Community').last);
    await tester.pumpAndSettle();
    await _waitForDatabaseCallbacks(tester);

    expect(find.textContaining('Found this at Walmart'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('own community posts show the saved profile avatar', (
    tester,
  ) async {
    late String ownPostId;
    await tester.runAsync(() async {
      await PostRepository.instance.create(
        kind: 'deal',
        categoryId: 'electronics',
        message: 'Testing my community profile photo',
      );
      ownPostId = PostRepository.instance.posts.first.id;
    });
    addTearDown(() async {
      await tester.runAsync(() => PostRepository.instance.delete(ownPostId));
    });

    await tester.pumpWidget(const MaterialApp(home: CommunityScreen()));
    await _waitForDatabaseCallbacks(tester);
    await tester.pumpAndSettle();

    final avatar = find.byKey(ValueKey('community-avatar-$ownPostId'));
    await tester.scrollUntilVisible(
      avatar,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(avatar, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a price alert shows its saved details', (tester) async {
    late String alertId;
    await tester.runAsync(() async {
      await AlertRepository.instance.create(
        item: 'Milk 1L',
        image: 'assets/images/milk.png',
        target: 1.50,
      );
      alertId = AlertRepository.instance.alerts.first.id;
    });
    addTearDown(() async {
      await tester.runAsync(() => AlertRepository.instance.delete(alertId));
    });

    await tester.pumpWidget(const MaterialApp(home: PriceAlertsScreen()));
    await _waitForDatabaseCallbacks(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey('price-alert-$alertId')));
    await tester.pumpAndSettle();

    expect(find.text('Your target price'), findsOneWidget);
    expect(find.text('Alert created'), findsOneWidget);
    expect(find.text('Cheapest known now'), findsOneWidget);
  });
}

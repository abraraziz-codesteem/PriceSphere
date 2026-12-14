import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:price_sphere_app/screens/add_price_screen.dart';
import 'package:price_sphere_app/screens/auth_screen.dart';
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
import 'package:price_sphere_app/services/community_repository.dart';
import 'package:price_sphere_app/services/market_repository.dart';
import 'package:price_sphere_app/services/price_repository.dart';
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

class _MemoryCommentStore implements CommunityCommentStore {
  _MemoryCommentStore(this._comments);

  final List<PostComment> _comments;
  final StreamController<List<PostComment>> _changes =
      StreamController<List<PostComment>>.broadcast(sync: true);

  @override
  final ValueNotifier<String?> commentSyncError = ValueNotifier<String?>(null);

  @override
  Stream<List<PostComment>> watchSharedComments(String postId) =>
      Stream<List<PostComment>>.multi((controller) {
        controller.add(List.unmodifiable(_comments));
        final subscription = _changes.stream.listen(
          controller.add,
          onError: controller.addError,
        );
        controller.onCancel = subscription.cancel;
      }, isBroadcast: true);

  @override
  String newCommentId(String postId) => 'new-comment';

  @override
  Future<void> addComment(PostComment comment) async {
    _comments.add(comment);
    _changes.add(List.unmodifiable(_comments));
  }

  Future<void> dispose() async {
    await _changes.close();
    commentSyncError.dispose();
  }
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

  test('catalog search returns matching products cheapest first', () {
    final results = MarketRepository.instance.searchProducts('air');
    final prices = results.map(
      (result) => result.best?.price ?? double.infinity,
    );
    final sortedPrices = [...prices]..sort();

    expect(results, isNotEmpty);
    expect(
      results.every(
        (result) => result.product.name.toLowerCase().contains('air'),
      ),
      isTrue,
    );
    expect(prices, orderedEquals(sortedPrices));
    expect(MarketRepository.instance.searchProducts('not-a-product'), isEmpty);
    expect(MarketRepository.instance.searchProducts('  '), isEmpty);
  });

  testWidgets('desktop database initializes its FFI factory before opening', (
    tester,
  ) async {
    final database = await tester.runAsync(() => AppDatabase.instance.database);

    expect(database?.isOpen, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('stale sync acknowledgements preserve newer local operations', (
    tester,
  ) async {
    const uid = 'sync-ledger-test';
    await tester.runAsync(() async {
      await AppDatabase.instance.savePendingUserData(
        uid: uid,
        collection: 'items',
        documentId: 'item-1',
        operation: 'upsert',
        payloadJson: '{"id":"item-1","name":"First"}',
      );
      await AppDatabase.instance.savePendingUserData(
        uid: uid,
        collection: 'items',
        documentId: 'item-1',
        operation: 'delete',
      );
      await AppDatabase.instance.clearPendingUserData(
        uid: uid,
        collection: 'items',
        documentId: 'item-1',
        operation: 'upsert',
        payloadJson: '{"id":"item-1","name":"First"}',
      );

      final pending = await AppDatabase.instance.pendingUserData(
        uid: uid,
        collection: 'items',
      );
      expect(pending.single['operation'], 'delete');

      await AppDatabase.instance.clearPendingUserData(
        uid: uid,
        collection: 'items',
        documentId: 'item-1',
        operation: 'delete',
      );
    });
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('community comment sheet shows and adds shared comments', (
    tester,
  ) async {
    final comments = _MemoryCommentStore([
      PostComment(
        id: 'existing',
        postId: 'post',
        author: 'Sam',
        text: 'Existing comment',
        createdAt: DateTime.now(),
      ),
    ]);
    addTearDown(comments.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommunityCommentsSheet(
            postId: 'post',
            authorName: 'Alex C.',
            repository: comments,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Comments (1)'), findsOneWidget);
    expect(find.text('Existing comment'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'My new comment');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Comments (2)'), findsOneWidget);
    expect(find.text('My new comment'), findsOneWidget);
    expect(find.text('Alex C.'), findsOneWidget);
  });

  testWidgets('community feed comment count increases for new comments', (
    tester,
  ) async {
    final comments = _MemoryCommentStore([]);
    addTearDown(comments.dispose);
    var opened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommunityCommentCount(
            postId: 'post',
            initialCount: 28,
            repository: comments,
            onTap: () => opened = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('28'), findsOneWidget);

    await comments.addComment(
      PostComment(
        id: 'new',
        postId: 'post',
        author: 'Alex C.',
        text: 'A new comment',
        createdAt: DateTime.now(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('29'), findsOneWidget);
    await tester.tap(find.byType(CommunityCommentCount));
    expect(opened, isTrue);
  });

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

  testWidgets('account creation requires a name before submission', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('New to PriceSphere? Create an account'),
      200,
      scrollable: scrollable,
    );
    await tester.tap(find.text('New to PriceSphere? Create an account'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Create account'),
      200,
      scrollable: scrollable,
    );
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your name.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Google sign-in button displays the Google brand icon', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is FaIcon &&
            widget.icon?.codePoint == FontAwesomeIcons.google.codePoint,
      ),
      findsOneWidget,
    );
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
              history: [],
            ),
          ],
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('My Prices shows only saved price history, including catalog', (
    tester,
  ) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;

    final idPrefix = DateTime.now().microsecondsSinceEpoch.toString();
    addTearDown(
      () => tester.runAsync(() async {
        await PriceRepository.instance.delete('${idPrefix}_old');
        await PriceRepository.instance.delete('${idPrefix}_new');
        final catalogPrice = MarketRepository.instance
            .userPrices('airpods-pro')
            .where((price) => price.price == 189.99)
            .firstOrNull;
        if (catalogPrice != null) {
          await MarketRepository.instance.deletePrice(catalogPrice);
        }
      }),
    );
    await tester.runAsync(() async {
      await PriceRepository.instance.add(
        PriceEntry(
          id: '${idPrefix}_old',
          item: 'Milk 1L',
          price: 2.50,
          store: 'Target',
          date: DateTime(2024, 3, 10),
        ),
      );
      await PriceRepository.instance.add(
        PriceEntry(
          id: '${idPrefix}_new',
          item: 'Milk 1L',
          price: 3.00,
          store: 'Walmart',
          date: DateTime(2025, 6, 12),
        ),
      );
      await MarketRepository.instance.addPrice('airpods-pro', 'Amazon', 189.99);
    });

    await tester.runAsync(
      () => tester.pumpWidget(const MaterialApp(home: MyPricesScreen())),
    );
    await _waitForDatabaseCallbacks(tester);
    await tester.pumpAndSettle();

    expect(find.text('Milk 1L'), findsOneWidget);
    expect(find.text(r'Last: $3.00'), findsOneWidget);
    expect(find.text('Apple AirPods Pro'), findsOneWidget);
    expect(find.text(r'Last: $189.99'), findsOneWidget);
    expect(find.text('Eggs (12)'), findsNothing);

    final milk = find.ancestor(
      of: find.text('Milk 1L'),
      matching: find.byType(InkWell),
    );
    await tester.tap(milk.first);
    await tester.pumpAndSettle();
    expect(find.text(r'$3.00'), findsWidgets);
    expect(find.text('Your recorded prices'), findsOneWidget);
    expect(find.text('3/10'), findsOneWidget);
    expect(find.text('6/12'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apple AirPods Pro'));
    await tester.pumpAndSettle();
    expect(find.text('Your recorded prices'), findsOneWidget);
    expect(find.text('No price history available yet'), findsNothing);
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
  });

  testWidgets('My Prices does not show products with sample prices', (
    tester,
  ) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;

    await tester.runAsync(
      () => tester.pumpWidget(const MaterialApp(home: MyPricesScreen())),
    );
    await _waitForDatabaseCallbacks(tester);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'No saved prices yet. Add a price from a product category to start your history.',
      ),
      findsOneWidget,
    );
    expect(find.text('Milk 1L'), findsNothing);
    expect(tester.takeException(), isNull);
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

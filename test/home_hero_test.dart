import 'package:active_ecommerce_flutter/data_model/hero_product.dart';
import 'package:active_ecommerce_flutter/data_model/slider_response.dart';
import 'package:active_ecommerce_flutter/ui_elements/home_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpHero(
  WidgetTester tester, {
  HeroProduct? product,
  List<AIZSlider> banners = const [],
  bool signedIn = false,
  bool reducedMotion = false,
  Locale locale = const Locale('en'),
  VoidCallback? onPrimaryAction,
  VoidCallback? onVideo,
  ValueChanged<HeroProduct>? onProductTap,
  ValueChanged<String?>? onBannerTap,
}) async {
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: locale,
    home: Scaffold(
      body: Builder(builder: (context) {
        return MediaQuery(
          data:
              MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
          child: SingleChildScrollView(
            child: BidPointsHomeHero(
              product: product,
              banners: banners,
              isLoggedIn: signedIn,
              onPrimaryAction: onPrimaryAction ?? () {},
              onVideo: onVideo ?? () {},
              onProductTap: onProductTap ?? (_) {},
              onBannerTap: onBannerTap ?? (_) {},
            ),
          ),
        );
      }),
    ),
  ));
  await tester.pump();
}

void main() {
  testWidgets('demo starts at sample price; bid, pause and resume work',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var registrations = 0;
    var videos = 0;
    await pumpHero(
      tester,
      locale: const Locale('es'),
      onPrimaryAction: () => registrations++,
      onVideo: () => videos++,
    );

    expect(
        find.bySemanticsLabel(RegExp('Carta coleccionable')), findsOneWidget);
    expect(find.text('00:08'), findsOneWidget);
    expect(find.text(r'$14.80'), findsOneWidget);
    expect(find.text(r'$28,000 MXN'), findsOneWidget);
    await tester.tap(find.text(r'Pujar +$0.01'));
    await tester.pump();
    expect(find.text(r'$14.81'), findsOneWidget);
    expect(find.text('00:10'), findsOneWidget);

    await tester.tap(find.byTooltip('Pausar demostración de subasta'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('00:10'), findsOneWidget);
    await tester.tap(find.byTooltip('Reanudar demostración de subasta'));
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('00:10'), findsOneWidget);
    expect(find.text(r'$14.82'), findsOneWidget);

    final registration = find.text('Crear cuenta');
    await tester.ensureVisible(registration);
    await tester.tap(registration);
    final video = find.text('Ver cómo funciona');
    await tester.ensureVisible(video);
    await tester.tap(video);
    expect(registrations, 1);
    expect(videos, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the demo opens the carousel; banners keep their links',
      (tester) async {
    const link = '/auction-products';
    String? openedLink;
    await pumpHero(
      tester,
      banners: [
        AIZSlider(photo: 'https://example.test/banner.webp', url: link)
      ],
      reducedMotion: true,
      onBannerTap: (url) => openedLink = url,
    );
    expect(find.byTooltip('Resume auction demo'), findsOneWidget);
    final art = find.bySemanticsLabel(RegExp('Collectible card'));
    expect(art, findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('00:08'), findsOneWidget);

    // Swipe the art itself to the next slide; the demo controls stay in place.
    final slideCenter = tester.getCenter(art);
    await tester.flingFrom(slideCenter, const Offset(-150, 0), 1000);
    await tester.pumpAndSettle();
    await tester.tapAt(slideCenter);
    expect(openedLink, link);
    expect(tester.takeException(), isNull);
  });

  testWidgets('featured panels show prices and actions for each product state',
      (tester) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final cases = [
      (true, now - 60, now + 90000, 'Live auction', 'CURRENT BID', 'Bid Now'),
      (true, now - 60, now + 600, 'Ending soon', 'CURRENT BID', 'Bid Now'),
      (true, now + 600, now + 1800, 'Upcoming', 'STARTING BID', 'View auction'),
      (true, now - 120, now - 60, 'Featured', 'PRICE', 'View Product'),
      (false, 0, 0, 'Featured', 'PRICE', 'View Product'),
    ];

    for (final (auction, start, end, status, priceLabel, action) in cases) {
      final product = HeroProduct.fromJson({
        'id': 7,
        'slug': 'test-phone',
        'name': 'Test Phone',
        'auction_product': auction ? 1 : 0,
        'auction_start_date': start,
        'auction_end_date': end,
        'price_formatted': r'$25.10',
        'retail_value_formatted': r'$10,000.00',
      });
      HeroProduct? openedProduct;
      var explored = false;
      await pumpHero(
        tester,
        product: product,
        signedIn: true,
        onPrimaryAction: () => explored = true,
        onProductTap: (value) => openedProduct = value,
      );

      expect(find.text(status), findsOneWidget);
      expect(find.text(priceLabel), findsOneWidget);
      expect(find.text(r'$25.10'), findsOneWidget);
      expect(find.text(r'$10,000.00'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator),
          end > now ? findsOneWidget : findsNothing);
      expect(find.text('Demo'), findsNothing);
      await tester.tap(find.text(action));
      expect(openedProduct, same(product));

      final explore = find.text('Explore auctions');
      await tester.ensureVisible(explore);
      await tester.tap(explore);
      expect(explored, isTrue);
      expect(tester.takeException(), isNull);
    }
  });
}

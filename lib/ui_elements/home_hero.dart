import 'dart:async';
import 'dart:math' as math;

import 'package:active_ecommerce_flutter/data_model/hero_product.dart';
import 'package:active_ecommerce_flutter/data_model/slider_response.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

class BidPointsHomeHero extends StatelessWidget {
  const BidPointsHomeHero({
    super.key,
    required this.product,
    required this.banners,
    required this.isLoggedIn,
    required this.onPrimaryAction,
    required this.onVideo,
    required this.onProductTap,
    required this.onBannerTap,
  });

  final HeroProduct? product;
  final List<AIZSlider> banners;
  final bool isLoggedIn;
  final VoidCallback onPrimaryAction;
  final VoidCallback onVideo;
  final ValueChanged<HeroProduct> onProductTap;
  final ValueChanged<String?> onBannerTap;

  static const _artwork = 'assets/bidpoints-home-hero.webp';

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final stacked = width <= 800;
      final padding = (width * .03).clamp(18.0, 42.0);
      final gap = (width * .03).clamp(20.0, 44.0);
      final visual = _buildVisual(context, stacked ? 110 : 140);
      final copy = _buildCopy(loc, width, stacked ? width - 2 * padding : null);

      return Center(
        child: Container(
          width: math.min(1436.0, width),
          margin: const EdgeInsets.only(bottom: 16),
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            gradient: const RadialGradient(
              center: Alignment(-.5, -.5),
              radius: .95,
              colors: [Color(0xff174563), Color(0xff0b2037)],
            ),
            borderRadius: BorderRadius.vertical(
              top: stacked ? Radius.zero : const Radius.circular(22),
              bottom: const Radius.circular(22),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stacked) ...[
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 580),
                    child: visual,
                  ),
                ),
                SizedBox(height: gap),
                copy,
              ] else
                Row(children: [
                  Expanded(child: visual),
                  SizedBox(width: gap),
                  Expanded(child: copy),
                ]),
              const SizedBox(height: 20),
              _buildTrustRow(loc, compact: width <= 480),
            ],
          ),
        ),
      );
    });
  }

  Widget _buildVisual(BuildContext context, double clockSize) {
    final loc = AppLocalizations.of(context)!;
    final featured = product;
    final artwork = Image.asset(_artwork,
        fit: BoxFit.cover, semanticLabel: loc.bp_hero_artwork);
    final thumbnail = featured?.thumbnailImage;
    final slides = [
      if (featured == null)
        artwork
      else
        InkWell(
          onTap: () => onProductTap(featured),
          child: thumbnail == null || thumbnail.isEmpty
              ? artwork
              : Padding(
                  padding: const EdgeInsets.all(6),
                  child: Image.network(thumbnail,
                      fit: BoxFit.contain,
                      semanticLabel: featured.name,
                      errorBuilder: (_, __, ___) => artwork),
                ),
        ),
      for (final banner in banners)
        if (banner.photo?.isNotEmpty == true)
          InkWell(
            onTap: banner.url?.isNotEmpty == true
                ? () => onBannerTap(banner.url)
                : null,
            child: Image.network(banner.photo!,
                fit: BoxFit.contain,
                semanticLabel: loc.bp_hero_promotion,
                errorBuilder: (_, __, ___) => artwork),
          ),
    ];

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xff45627b)),
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff193d59), Color(0xff0b2037)],
        ),
      ),
      child: Stack(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            flex: 65,
            child: AspectRatio(
              aspectRatio: 582 / 570,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  colors: [Colors.black, Colors.transparent],
                  stops: [.92, 1],
                ).createShader(bounds),
                child: slides.length == 1
                    ? slides.first
                    : CarouselSlider(
                        key: ValueKey((featured?.id, slides.length)),
                        items: slides.map((slide) {
                          return SizedBox.expand(child: slide);
                        }).toList(),
                        options: CarouselOptions(
                          aspectRatio: 582 / 570,
                          viewportFraction: 1,
                          autoPlay: !MediaQuery.of(context).disableAnimations,
                          autoPlayInterval: const Duration(seconds: 5),
                        ),
                      ),
              ),
            ),
          ),
          Expanded(
            flex: 35,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 10, 8, 10),
              child: featured == null
                  ? _DemoAuctionPanel(clockSize: clockSize)
                  : _FeaturedProductPanel(
                      product: featured,
                      clockSize: clockSize,
                      onTap: () => onProductTap(featured),
                    ),
            ),
          ),
        ]),
        if (featured == null)
          Positioned(
            top: 10,
            left: 10,
            child: _StatusPill(loc.bp_hero_demo, const Color(0xff74e4da)),
          ),
      ]),
    );
  }

  Widget _buildCopy(AppLocalizations loc, double width, double? stackedWidth) {
    final headlineSize = (width * .034).clamp(27.0, 53.0);
    final headline = TextStyle(
      fontSize: headlineSize,
      height: 1.08,
      fontWeight: FontWeight.w900,
      letterSpacing: -.035 * headlineSize,
      color: Colors.white,
    );
    final actionShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(999),
    );
    const actionPadding = EdgeInsets.symmetric(horizontal: 17, vertical: 12);
    const actionSize = Size(0, 48);
    const actionText = TextStyle(fontSize: 13, fontWeight: FontWeight.w800);
    const actionGap = 10.0;
    final actionWidth = stackedWidth != null && stackedWidth >= 370
        ? (stackedWidth - actionGap) / 2
        : stackedWidth;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xff163e62),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            child: Text(loc.bp_hero_eyebrow,
                style: const TextStyle(
                    color: Color(0xffc5e8f5),
                    fontWeight: FontWeight.w700,
                    fontSize: 13)),
          ),
        ),
        const SizedBox(height: 15),
        Text(loc.bp_hero_line1.toUpperCase(), style: headline),
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => const LinearGradient(
            colors: [Color(0xff52e2cf), Color(0xff54a9e6)],
          ).createShader(bounds),
          child: Text(loc.bp_hero_line2.toUpperCase(), style: headline),
        ),
        const SizedBox(height: 12),
        Text(loc.bp_hero_description,
            style: TextStyle(
              color: const Color(0xffdce8f3),
              fontSize: (width * .015).clamp(14.0, 18.0),
              height: 1.55,
            )),
        const SizedBox(height: 18),
        Wrap(spacing: actionGap, runSpacing: actionGap, children: [
          SizedBox(
            width: actionWidth,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: const LinearGradient(
                  colors: [Color(0xff46e3c8), Color(0xff289fdb)],
                ),
              ),
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xff09283e),
                  padding: actionPadding,
                  minimumSize: actionSize,
                  shape: actionShape,
                  textStyle: actionText,
                ),
                onPressed: onPrimaryAction,
                child:
                    Text(isLoggedIn ? loc.bp_hero_explore : loc.create_account),
              ),
            ),
          ),
          SizedBox(
            width: actionWidth,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Color(0xff668297)),
                padding: actionPadding,
                minimumSize: actionSize,
                shape: actionShape,
                textStyle: actionText,
              ),
              onPressed: onVideo,
              icon: const Icon(Icons.play_arrow, size: 16),
              label: Text(loc.bp_hero_video_cta),
            ),
          ),
        ]),
      ],
    );
  }

  Widget _buildTrustRow(AppLocalizations loc, {required bool compact}) {
    final items = [
      (Icons.monetization_on_outlined, loc.bp_hero_real_prices),
      (Icons.credit_card, loc.bp_hero_stripe),
      (Icons.inventory_2_outlined, loc.bp_hero_delivery),
    ];
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final (icon, label) in items)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: const Color(0xff79cbd0), size: compact ? 15 : 22),
            SizedBox(width: compact ? 3 : 6),
            Flexible(
              child: Text(label,
                  style: TextStyle(
                      color: const Color(0xffd6e9f2),
                      fontSize: compact ? 9 : 13)),
            ),
          ]),
      ],
    );
  }
}

class _DemoAuctionPanel extends StatefulWidget {
  const _DemoAuctionPanel({required this.clockSize});

  final double clockSize;

  @override
  State<_DemoAuctionPanel> createState() => _DemoAuctionPanelState();
}

class _DemoAuctionPanelState extends State<_DemoAuctionPanel> {
  static const _countdownLength = 10;
  int _remaining = 8;
  int _cents = 1480;
  bool? _userPaused;
  late final Timer _timer;

  bool get _paused => _userPaused ?? MediaQuery.of(context).disableAnimations;
  String get _price => '\$${(_cents / 100).toStringAsFixed(2)}';

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (_paused ||
          !TickerMode.of(context) ||
          (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
        return;
      }
      if (_remaining <= 1) {
        _placeBid();
      } else {
        setState(() => _remaining--);
      }
    });
  }

  void _placeBid() {
    setState(() {
      _cents++;
      _remaining = _countdownLength;
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Align(
        alignment: Alignment.centerRight,
        child: IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          color: const Color(0xffc5e7ed),
          iconSize: 14,
          tooltip: _paused ? loc.bp_hero_resume : loc.bp_hero_pause,
          onPressed: () => setState(() => _userPaused = !_paused),
          icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
        ),
      ),
      _AuctionClock(
        size: widget.clockSize,
        progress: _remaining / _countdownLength,
        label: '00:${_remaining.toString().padLeft(2, '0')}',
        demo: true,
      ),
      const SizedBox(height: 5),
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          _HeroPrice(_price),
          const Text('MXN',
              style: TextStyle(color: Colors.white, fontSize: 10)),
        ],
      ),
      const SizedBox(height: 5),
      const _ReferencePrice(r'$28,000 MXN'),
      const SizedBox(height: 5),
      OutlinedButton(
        style: _panelButtonStyle,
        onPressed: () {
          _placeBid();
          SemanticsService.announce(
            loc.bp_hero_demo_bid_result('$_price MXN'),
            Directionality.of(context),
          );
        },
        child: Text(loc.bp_hero_demo_bid, textAlign: TextAlign.center),
      ),
    ]);
  }
}

class _FeaturedProductPanel extends StatefulWidget {
  const _FeaturedProductPanel({
    required this.product,
    required this.clockSize,
    required this.onTap,
  });

  final HeroProduct product;
  final double clockSize;
  final VoidCallback onTap;

  @override
  State<_FeaturedProductPanel> createState() => _FeaturedProductPanelState();
}

class _FeaturedProductPanelState extends State<_FeaturedProductPanel> {
  Timer? _timer;

  int get _now => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  int _remaining(int now) {
    final product = widget.product;
    if (!product.isAuction) return 0;
    final start = product.auctionStartDate;
    final end = product.auctionEndDate;
    if (start > now) return end == 0 || end > start ? start - now : 0;
    return start > 0 ? math.max(0, end - now) : 0;
  }

  @override
  void initState() {
    super.initState();
    _scheduleClock();
  }

  @override
  void didUpdateWidget(covariant _FeaturedProductPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.product != oldWidget.product) _scheduleClock();
  }

  void _scheduleClock() {
    _timer?.cancel();
    if (_remaining(_now) == 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {});
      if (_remaining(_now) == 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatCountdown(int seconds) {
    final days = seconds ~/ 86400;
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    final hours = twoDigits((seconds ~/ 3600) % 24);
    final minutes = twoDigits((seconds ~/ 60) % 60);
    if (days > 0) return '${days}d $hours:$minutes';
    return '$hours:$minutes:${twoDigits(seconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final product = widget.product;
    final now = _now;
    final remaining = _remaining(now);
    final upcoming = remaining > 0 && product.auctionStartDate > now;
    final live = remaining > 0 && !upcoming;
    final endingSoon = live && remaining <= 86400;
    final (status, color) = switch ((upcoming, endingSoon, live)) {
      (true, _, _) => (loc.bp_hero_upcoming, const Color(0xffffd479)),
      (_, true, _) => (loc.bp_hero_ending_soon, const Color(0xffff9290)),
      (_, _, true) => (loc.bp_hero_live_auction, const Color(0xff74e4da)),
      _ => (loc.bp_hero_featured, const Color(0xffa9c9ff)),
    };
    final price = (upcoming ? null : product.currentBidFormatted) ??
        product.priceFormatted ??
        '\$${product.price.toStringAsFixed(2)}';
    final retail = product.retailValueFormatted;
    final caption = upcoming
        ? loc.bp_hero_starting_bid
        : (live ? loc.bp_hero_current_bid : loc.price_ucf);
    final action = upcoming
        ? loc.bp_hero_view_auction
        : (live ? loc.bid_now : loc.view_product_ucf);

    return Column(mainAxisSize: MainAxisSize.min, children: [
      _StatusPill(status, color),
      if (remaining > 0) ...[
        const SizedBox(height: 4),
        _AuctionClock(
          size: widget.clockSize,
          progress: math.min(remaining / 3600, 1.0),
          label:
              '${upcoming ? loc.starts_in : loc.bp_hero_ends_in}\n${_formatCountdown(remaining)}',
        ),
      ],
      if (product.name?.isNotEmpty == true) ...[
        const SizedBox(height: 4),
        InkWell(
          onTap: widget.onTap,
          child: Text(product.name!,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700)),
        ),
      ],
      const SizedBox(height: 4),
      _HeroPrice(price),
      Text(caption.toUpperCase(),
          textAlign: TextAlign.center,
          style: const TextStyle(
              color: Color(0xffa0b6c8), fontSize: 9, letterSpacing: .4)),
      if (retail != null && retail.isNotEmpty) ...[
        const SizedBox(height: 4),
        _ReferencePrice(retail),
      ],
      const SizedBox(height: 4),
      OutlinedButton(
        style: _panelButtonStyle,
        onPressed: widget.onTap,
        child: Text(action, textAlign: TextAlign.center),
      ),
    ]);
  }
}

final _panelButtonStyle = OutlinedButton.styleFrom(
  foregroundColor: const Color(0xffc5e7ed),
  side: const BorderSide(color: Color(0xff4d7187)),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  minimumSize: const Size(0, 28),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
  textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
);

class _AuctionClock extends StatelessWidget {
  const _AuctionClock({
    required this.size,
    required this.progress,
    required this.label,
    this.demo = false,
  });

  final double size;
  final double progress;
  final String label;
  final bool demo;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(fit: StackFit.expand, children: [
          Padding(
            padding: const EdgeInsets.all(7),
            child: ExcludeSemantics(
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: 5,
                color: const Color(0xffff6767),
                backgroundColor: const Color(0xff29465c),
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: const Color(0xffff9290),
                      fontSize: demo ? 19 : 10,
                      fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xff0b2037),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          textAlign: TextAlign.center,
          style: TextStyle(
              color: color, fontSize: 10, fontWeight: FontWeight.w800)),
    );
  }
}

class _HeroPrice extends StatelessWidget {
  const _HeroPrice(this.amount);

  final String amount;

  @override
  Widget build(BuildContext context) {
    return Text(amount,
        textAlign: TextAlign.center,
        style: const TextStyle(
            color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700));
  }
}

class _ReferencePrice extends StatelessWidget {
  const _ReferencePrice(this.amount);

  final String amount;

  @override
  Widget build(BuildContext context) {
    return Text(amount,
        textAlign: TextAlign.center,
        style: const TextStyle(
            color: Color(0xffa0b6c8),
            fontSize: 12,
            decoration: TextDecoration.lineThrough));
  }
}

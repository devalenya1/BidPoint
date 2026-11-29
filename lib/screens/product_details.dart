import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:active_ecommerce_flutter/app_config.dart';
import 'package:active_ecommerce_flutter/screens/common_webview_screen.dart';
import 'package:active_ecommerce_flutter/custom/toast_component.dart';
import 'package:active_ecommerce_flutter/data_model/product_details_response.dart';
import 'package:active_ecommerce_flutter/helpers/format_helper.dart';
import 'package:active_ecommerce_flutter/helpers/shared_value_helper.dart';
import 'package:active_ecommerce_flutter/helpers/shimmer_helper.dart';
import 'package:active_ecommerce_flutter/my_theme.dart';
import 'package:active_ecommerce_flutter/repositories/chat_repository.dart';
import 'package:active_ecommerce_flutter/repositories/product_repository.dart';
import 'package:active_ecommerce_flutter/repositories/profile_repository.dart';
import 'package:active_ecommerce_flutter/screens/activity_page.dart';
import 'package:active_ecommerce_flutter/screens/chat.dart';
import 'package:active_ecommerce_flutter/screens/login.dart';
import 'package:active_ecommerce_flutter/services/pusher_service.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:http/http.dart' as http;
import 'package:photo_view/photo_view.dart';
import 'package:share_plus/share_plus.dart';

import '../data_model/auction_models.dart';
import '../data_model/user_info_response.dart';

class ProductDetails extends StatefulWidget {
  final String slug;
  ProductDetails({Key? key, required this.slug}) : super(key: key);

  @override
  _ProductDetailsState createState() => _ProductDetailsState();
}

class _ProductDetailsState extends State<ProductDetails>
    with TickerProviderStateMixin {
  // =========================
  // DATA
  // =========================
  DetailedProduct? _product;
  UserInformation? _userInfo;
  List<String> _productImages = [];
  List<Comment> _comments = [];
  List<Review> _reviews = [];
  List<BidHistory> _bidHistory = [];
  int _currentImageIndex = 0;
  double _selectedRating = 0;

  // =========================
  // STATE
  // =========================
  bool _isLoading = true;
  bool _isProcessing = false;
  bool _isPolling = false;
  bool _isBuyNowLoading = false;
  bool _isInWishlist = false;
  bool _showMoreMenu = false;
  bool _isSendingMessage = false;
  bool _showWinnerModal = false;
  bool _winnerModalShown = false;
  bool _isEndingSoon = false;
  bool _userInteractedWithComments = false;
  bool _isAtBottom = true;

  // =========================
  // PUSHER (REALTIME)
  // =========================
  StreamSubscription<Map<String, dynamic>>? _bidSubscription;
  StreamSubscription<Map<String, dynamic>>? _commentSubscription;
  StreamSubscription<Map<String, dynamic>>? _balanceSubscription;
  StreamSubscription<String>? _subscribedSubscription;
  final Set<int> _seenBidIds = {};
  final Set<int> _seenCommentIds = {};

  // =========================
  // TIMER / AUCTION STATE
  // =========================
  Timer? _countdownTimer;
  Timer? _upcomingTimer;
  Timer? _bellTimer;
  Duration _timeLeft = Duration.zero;
  Duration _timeUntilStart = Duration.zero;
  String _auctionStatus = "live"; // "live" | "upcoming" | "ended"
  int _endingSeconds = 10;
  DateTime? _auctionEndDateTime;
  DateTime? _auctionStartDateTime;

  // =========================
  // BID
  // =========================
  double _currentHighestBid = 0;
  double _minNextBidNow = 0;
  double _startingBid = 0;
  double _pointPerBid = 0;
  double _pointPerBidCustom = 0;
  int _totalBids = 0;
  String _highestBidder = '';
  double _rating = 0;
  int _reviewsCount = 0;
  bool? _myStatus;
  bool _userHasBid = false;

  // points balance
  int _pointBalance = 0;
  bool _isPointBalanceLoading = true;

  // Buy Now
  int _buyNow = 0;
  String _buyNowLink = '';
  String _payLink = '';

  // Winner
  Winner? _winnerData;

  // Controllers
  final TextEditingController _commentController = TextEditingController();
  final TextEditingController _bidController = TextEditingController();
  final TextEditingController _reviewController = TextEditingController();
  final ScrollController _commentsScrollController = ScrollController();
  final ScrollController _mainScrollController = ScrollController();
  final GlobalKey<RefreshIndicatorState> _refreshKey =
      GlobalKey<RefreshIndicatorState>();

  // Animations
  late AnimationController _blinkController;
  late AnimationController _countdownCircleController;

  // Slide to bid
  double _slideOffset = 0;
  double _thumbStartX = 0;
  bool _isDragging = false;
  static const double _thumbSize = 43;

  // Audio
  final AudioPlayer _audioPlayer = AudioPlayer();
  final AudioPlayer _bellPlayer = AudioPlayer();
  bool _bellSoundPlayed = false;

  // Repositories
  final ProductRepository _productRepository = ProductRepository();
  final ProfileRepository _profileRepository = ProfileRepository();

  // Responsive
  double _screenWidth = 0;

  @override
  void initState() {
    super.initState();

    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);

    _countdownCircleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );

    _commentsScrollController.addListener(_onCommentsScroll);

    final prefsBalance =
        int.tryParse(points_balance.$ ?? '0') ??
        double.tryParse(points_balance.$ ?? '0')?.toInt() ??
        0;
    _pointBalance = prefsBalance;
    _isPointBalanceLoading = false;

    _fetchAllData();
    _fetchUserInfo();
    _fetchPointBalance();
    _listenToPusher();
  }

  @override
  void dispose() {
    _blinkController.dispose();
    _countdownCircleController.dispose();
    _countdownTimer?.cancel();
    _upcomingTimer?.cancel();
    _bellTimer?.cancel();
    _bidSubscription?.cancel();
    _commentSubscription?.cancel();
    _balanceSubscription?.cancel();
    _subscribedSubscription?.cancel();

    final productId = _product?.id ?? 0;
    if (productId > 0) {
      PusherService.instance.unsubscribeProduct(productId);
    }

    _commentController.dispose();
    _bidController.dispose();
    _reviewController.dispose();
    _commentsScrollController.dispose();
    _mainScrollController.dispose();
    _audioPlayer.dispose();
    _bellPlayer.dispose();
    ToastComponent.tickSoundPlaying = false;
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _screenWidth = MediaQuery.of(context).size.width;
  }

  // ============================================================
  // ROBUST SERVER DATE PARSER
  // ============================================================
  /// Accepts unix seconds, unix millis, unix micros, unix nanos,
  /// ISO strings, and "YYYY-MM-DD HH:mm:ss".
  /// Always returns LOCAL time.
  DateTime? _parseServerDate(dynamic raw) {
    if (raw == null) return null;
    try {
      if (raw is DateTime) return raw.toLocal();

      int? n;
      if (raw is int) {
        n = raw;
      } else if (raw is num) {
        n = raw.toInt();
      } else {
        final s = raw.toString().trim();
        if (s.isEmpty) return null;
        if (RegExp(r'^\d+$').hasMatch(s)) {
          n = int.tryParse(s);
          if (n == null) return null;
        } else {
          final normalized = s.contains(' ') && !s.contains('T')
              ? s.replaceFirst(' ', 'T')
              : s;
          return DateTime.parse(normalized).toLocal();
        }
      }

      if (n == null || n <= 0) return null;

      // Detect precision by magnitude:
      //   seconds ~ 1e9    -> *1000
      //   millis  ~ 1e12
      //   micros  ~ 1e15   -> /1000
      //   nanos   ~ 1e18   -> /1e6
      int millis;
      if (n < 100000000000) {
        millis = n * 1000;
      } else if (n < 100000000000000) {
        millis = n;
      } else if (n < 100000000000000000) {
        millis = n ~/ 1000;
      } else {
        millis = n ~/ 1000000;
      }

      return DateTime.fromMillisecondsSinceEpoch(millis).toLocal();
    } catch (_) {
      return null;
    }
  }

  double _parseAmount(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    final cleaned = value
        .toString()
        .replaceAll(',', '')
        .replaceAll(RegExp(r'[^0-9.\-]'), '');
    return double.tryParse(cleaned) ?? 0;
  }

  // ============================================================
  // FETCHING
  // ============================================================

  Future<void> _fetchAllData() async {
    setState(() => _isLoading = true);

    try {
      final productData =
          await _productRepository.getProductDetails(slug: widget.slug);

      if (productData.detailedProducts != null &&
          productData.detailedProducts!.isNotEmpty) {
        _product = productData.detailedProducts![0];
        _productImages = _product!.getAllImageUrls();
        if (_currentImageIndex >= _productImages.length) {
          _currentImageIndex = 0;
        }

        _startingBid = _parseAmount(_product!.startingBid);
        _currentHighestBid = max(
          _startingBid,
          _parseAmount(_product!.highestBid),
        );
        _totalBids = _product!.totalBids ?? 0;
        _highestBidder = _product!.lastBidderName ?? '';
        // Render the working values returned with the product immediately.
        // Polling can still replace them with newer server values later.
        _pointPerBid = (_product!.pointPerBid ?? 0).toDouble();
        _pointPerBidCustom =
            (_product!.pointPerBidCustom ?? 0).toDouble();
        _reviewsCount = _product!.ratingCount ?? 0;
        _rating = (_product!.rating ?? 0).toDouble();
        _endingSeconds = _product!.swipeLeft ?? 10;
        _myStatus = _product!.myStatus;
        _userHasBid = _product!.userHasBid ?? false;
        _buyNow = _product!.buyNow ?? 0;
        // Buy Now is only for live auctions and uses its own link.
        _buyNowLink = _product!.buyNowLink ?? '';
        _payLink = _product!.payLink ?? '';
        _minNextBidNow = _currentHighestBid + 0.01;

        _determineAuctionStatus();

        if (mounted) setState(() => _isLoading = false);

        // Join the live auction channel of this product.
        _subscribeToProductChannel();
      }

      await _fetchComments();
      await _fetchReviews();
      await _fetchBidHistory();
      await _fetchWishlistStatus();
      await _fetchPointBalance();

      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      print('Error fetching data: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _determineAuctionStatus() {
    if (_product == null) return;

    _auctionStartDateTime = _parseServerDate(_product!.auctionStartDate);
    _auctionEndDateTime = _parseServerDate(_product!.auctionEndDate) ??
        _product!.getAuctionEndDateTime();

    final now = DateTime.now();
    final isUpcoming =
        _product?.upcomingStatus?.trim().toLowerCase() == "upcoming" ||
        (_auctionStartDateTime != null &&
            _auctionStartDateTime!.isAfter(now));

    if (isUpcoming) {
      _auctionStatus = "upcoming";
      _startUpcomingTimer();
      return;
    }

    final isEnded = _product?.isAuctionEnded == true ||
        (_auctionEndDateTime != null &&
            !_auctionEndDateTime!.isAfter(now));

    if (isEnded) {
      _auctionStatus = "ended";
      _timeLeft = Duration.zero;
      return;
    }

    _auctionStatus = "live";

    // Prefer our own parser on the raw end date, because the server
    // sends epoch seconds (e.g. 1790488740) and the data-model parser
    // may not handle that format.
    final endTime = _auctionEndDateTime;

    if (endTime != null) {
      _auctionEndDateTime = endTime;
      final left = endTime.difference(DateTime.now());
      if (left.isNegative) {
        _auctionStatus = "ended";
        _timeLeft = Duration.zero;
      } else {
        _timeLeft = left;
        _startCountdown(endTime);
      }
    }
  }

  Future<void> _fetchComments() async {
    try {
      // The realtime snapshot is used instead of the plain comments endpoint
      // because it carries the "offers" flag of every bid. Without that flag
      // the bid bubbles would be rendered as ordinary chat messages.
      final response = await _productRepository.getRealtimeSnapshot(
        _product?.id ?? 0,
      );
      final comments = response.comments;
      if (response.success == true && comments != null) {
        _applyComments(comments);
        return;
      }
    } catch (e) {
      print('Error fetching comments (snapshot): $e');
    }

    // Fallback, so the chat is never empty when the snapshot is not
    // reachable.
    try {
      final response =
          await _productRepository.getProductComments(_product?.id ?? 0);
      if (response.success == true && response.comments != null) {
        _applyComments(response.comments!);
      }
    } catch (e) {
      print('Error fetching comments: $e');
    }
  }

  void _applyComments(List<Comment> comments) {
    if (!mounted) return;

    setState(() {
      _comments = comments.reversed.toList();
      for (final c in _comments) {
        final id = c.id;
        if (id != null) _seenCommentIds.add(id);
      }
      _isAtBottom = true;
      _userInteractedWithComments = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  Future<void> _fetchReviews() async {
    try {
      final response =
          await _productRepository.getProductReviews(_product?.id ?? 0);
      if (response.success == true && response.reviews != null) {
        setState(() {
          _reviews = response.reviews!;
          _reviewsCount = _reviews.length;
        });
      }
    } catch (e) {
      print('Error fetching reviews: $e');
    }
  }

  Future<void> _fetchBidHistory() async {
    try {
      final response =
          await _productRepository.getProductBidHistory(_product?.id ?? 0);
      if (response.success == true && response.bids != null) {
        setState(() => _bidHistory = response.bids!);
      }
    } catch (e) {
      print('Error fetching bid history: $e');
    }
  }

  Future<void> _fetchWishlistStatus() async {
    if (!is_logged_in.$ || _product == null) return;
    try {
      final result =
          await _productRepository.getWishlistStatus(_product!.id ?? 0);
      if (result['success'] == true) {
        setState(() => _isInWishlist = result['isInWishlist'] ?? false);
      }
    } catch (e) {
      print('Error fetching wishlist: $e');
    }
  }

  Future<void> _fetchUserInfo() async {
    if (!is_logged_in.$) return;
    try {
      final response = await _profileRepository.getUserInfoResponse();
      if (response.success == true &&
          response.data != null &&
          response.data!.isNotEmpty) {
        setState(() => _userInfo = response.data![0]);
        // The private channel can only be joined once the user id is known.
        PusherService.instance.subscribeUserChannel();
      }
    } catch (e) {
      print('Error fetching user info: $e');
    }
  }

  Future<void> _fetchPointBalance({bool silent = false}) async {
    if (!is_logged_in.$) {
      if (mounted) setState(() => _isPointBalanceLoading = false);
      return;
    }
    try {
      final response = await _profileRepository.getUserInfoResponse();
      int? newBalance;

      if (response.success == true &&
          response.data != null &&
          response.data!.isNotEmpty) {
        final u = response.data![0];
        _userInfo = u;
        final bal = u.balance;
        if (bal != null) {
          newBalance = (bal is num) ? bal.toInt() : int.tryParse('$bal');
        }
      }

      if (newBalance == null) {
        final stored = int.tryParse(points_balance.$ ?? '');
        if (stored != null) newBalance = stored;
      }

      if (newBalance != null && newBalance >= 0) {
        // Some refresh responses briefly report zero before the real balance
        // is available. Keep the last known positive value instead of making
        // the wallet flash to zero and back again.
        if (newBalance == 0 && _pointBalance > 0) {
          if (mounted && _isPointBalanceLoading) {
            setState(() => _isPointBalanceLoading = false);
          }
          return;
        }

        final balanceChanged = newBalance != _pointBalance;
        if (mounted && (balanceChanged || _isPointBalanceLoading)) {
          setState(() {
            _pointBalance = newBalance!;
            _isPointBalanceLoading = false;
          });
        }
        final fromServer = response.success == true &&
            response.data != null &&
            response.data!.isNotEmpty &&
            response.data![0].balance != null;
        if (fromServer && balanceChanged) {
          points_balance.$ = newBalance.toString();
          points_balance.save();
        }
      } else if (mounted) {
        setState(() => _isPointBalanceLoading = false);
      }
    } catch (e) {
      print('Error fetching point balance: $e');
      if (mounted) setState(() => _isPointBalanceLoading = false);
    }
  }

  void _applyBalanceFromPoll(PollDataResponse response) {
    final b = response.balance;
    if (b == null || b < 0) return;
    if (b == 0 && _pointBalance > 0) return;
    if (b == _pointBalance) return;
    _pointBalance = b;
    _isPointBalanceLoading = false;
    points_balance.$ = b.toString();
    points_balance.save();
  }

  // ============================================================
  // PUSHER (REALTIME)
  // ============================================================

  /// Starts listening to the Pusher streams.
  ///
  /// The live auction data no longer comes from a 2 second polling loop, it is
  /// pushed through the `product.{id}` channel exactly like on the web.
  void _listenToPusher() {
    _bidSubscription = PusherService.instance.onBid.listen(_handleRealtimeBid);
    _commentSubscription =
        PusherService.instance.onComment.listen(_handleRealtimeComment);
    _balanceSubscription =
        PusherService.instance.onBalance.listen(_handleRealtimeBalance);
    _subscribedSubscription = PusherService.instance.onSubscriptionSucceeded
        .listen(_handleSubscriptionSucceeded);

    PusherService.instance.subscribeUserChannel();
  }

  Future<void> _subscribeToProductChannel() async {
    final productId = _product?.id ?? 0;
    if (productId <= 0) return;

    final isNewSubscription =
        await PusherService.instance.subscribeProduct(productId);

    // When the channel was already joined (for example by a card on the home
    // screen) no "subscription succeeded" event arrives, so the authoritative
    // state is requested right away.
    if (!isNewSubscription) {
      _fetchRealtimeSnapshot();
    }
  }

  void _handleSubscriptionSucceeded(String channelName) {
    final productId = _product?.id ?? 0;
    if (productId <= 0) return;

    if (channelName == 'product.$productId') {
      // Recover everything that was missed while the websocket was down.
      _fetchRealtimeSnapshot();
    }
  }

  /// One authoritative snapshot of the auction, requested once after the
  /// subscription succeeded and again after every reconnect.
  Future<void> _fetchRealtimeSnapshot() async {
    final productId = _product?.id ?? 0;
    if (productId <= 0 || _isPolling) return;

    _isPolling = true;

    try {
      final response =
          await _productRepository.getRealtimeSnapshot(productId);
      if (response.success != true || !mounted) return;
      _applyRealtimeSnapshot(response);
    } catch (e) {
      print('Realtime snapshot error: $e');
    } finally {
      _isPolling = false;
    }
  }

  void _applyRealtimeSnapshot(PollDataResponse response) {
    setState(() {
      _applyBalanceFromPoll(response);

      if (response.myStatus != null) {
        _myStatus = response.myStatus;
        _userHasBid = true;
      } else {
        _myStatus = null;
        _userHasBid = response.userHasBid ?? false;
      }

      if (response.startingBid != null) _startingBid = response.startingBid!;

      if (response.highestBid != null) {
        _currentHighestBid = response.highestBid!;
      }

      if (response.totalBids != null) _totalBids = response.totalBids!;
      if (response.lastBidderName != null &&
          response.lastBidderName!.isNotEmpty) {
        _highestBidder = response.lastBidderName!;
      }
      if (response.pointPerBid != null) _pointPerBid = response.pointPerBid!;
      if (response.pointPerBidCustom != null) {
        _pointPerBidCustom = response.pointPerBidCustom!;
      }
      if (response.buyNow != null) _buyNow = response.buyNow!;
      _buyNowLink = response.buyNowLink ?? '';
      if (response.payLink?.isNotEmpty == true) {
        _payLink = response.payLink!;
      }

      _minNextBidNow = _currentHighestBid + 0.01;

      // Status change handling
      if (response.upcomingStatus != null) {
        final newStatus = response.upcomingStatus!.trim().toLowerCase();
        if (_auctionStatus != newStatus) {
          _auctionStatus = newStatus;
          if (newStatus == "upcoming") {
            final parsedStartDate =
                _parseServerDate(response.auctionStartDate);
            if (parsedStartDate != null) {
              _auctionStartDateTime = parsedStartDate;
            }
            _startUpcomingTimer();
            _countdownTimer?.cancel();
          } else if (newStatus == "live") {
            _upcomingTimer?.cancel();
            final remainingSeconds = response.remainingSeconds;
            final endTime =
                remainingSeconds != null && remainingSeconds >= 0
                    ? DateTime.now()
                        .add(Duration(seconds: remainingSeconds))
                    : _parseServerDate(response.auctionEndDate);
            if (endTime != null) {
              _auctionEndDateTime = endTime;
              final left = endTime.difference(DateTime.now());
              if (left.isNegative) {
                _auctionStatus = "ended";
                _timeLeft = Duration.zero;
              } else {
                _timeLeft = left;
                _startCountdown(endTime);
              }
            }
          } else if (newStatus == "ended") {
            _timeLeft = Duration.zero;
            _auctionEndDateTime = null;
            _isEndingSoon = false;
            _bellSoundPlayed = false;
            _countdownTimer?.cancel();
            _upcomingTimer?.cancel();
            _countdownCircleController.stop();
            _bellPlayer.stop();
            ToastComponent.tickSoundPlaying = false;
          }
        }
      }

      // Keep the local countdown synchronized without recreating it for
      // insignificant network/rounding differences on every poll.
      if (_auctionStatus == "live") {
        final remainingSeconds = response.remainingSeconds;
        final newEnd = remainingSeconds != null && remainingSeconds >= 0
            ? DateTime.now().add(Duration(seconds: remainingSeconds))
            : _parseServerDate(response.auctionEndDate);
        if (newEnd != null) {
          // remaining_seconds is rounded and the request itself has some
          // latency. A wider tolerance prevents the local 1-second timer
          // from being cancelled and recreated by every 2-second poll.
          final changed = _auctionEndDateTime == null ||
              newEnd
                      .difference(_auctionEndDateTime!)
                      .inMilliseconds
                      .abs() >
                  5000;
          if (changed) {
            _auctionEndDateTime = newEnd;
            final left = newEnd.difference(DateTime.now());
            if (left.isNegative) {
              _auctionStatus = "ended";
              _timeLeft = Duration.zero;
              _countdownTimer?.cancel();
            } else {
              _timeLeft = left;
              _startCountdown(newEnd);
            }
          }
        }
      }

      if (response.auctionEnded == true) {
        _auctionStatus = "ended";
        _timeLeft = Duration.zero;
        _auctionEndDateTime = null;
        _isEndingSoon = false;
        _bellSoundPlayed = false;
        _countdownTimer?.cancel();
        _countdownCircleController.stop();
        _bellPlayer.stop();
        ToastComponent.tickSoundPlaying = false;
      }

      if (response.rating != null) _rating = response.rating!;
      if (response.reviewsCount != null) _reviewsCount = response.reviewsCount!;

      if (response.comments != null && response.comments!.isNotEmpty) {
        _comments = response.comments!.reversed.toList();
        if (_isAtBottom && !_userInteractedWithComments) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _scrollToBottom());
        }
      }

      if (response.reviews != null && response.reviews!.isNotEmpty) {
        _reviews = response.reviews!;
        _reviewsCount = _reviews.length;
      }

      if (response.bidHistory != null && response.bidHistory!.isNotEmpty) {
        _bidHistory = response.bidHistory!.map((item) {
          return BidHistory(
            userId: item.userId,
            userName: item.userName,
            amount: item.amount,
            createdAt: item.createdAt,
          );
        }).toList();
      }
    });

    if (response.balance == null || response.balance! <= 0) {
      _fetchPointBalance(silent: true);
    }

    if (response.auctionEnded == true &&
        response.winner != null &&
        !_winnerModalShown) {
      _winnerData = response.winner;
      _winnerModalShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showWinnerModalDialog();
      });
    }
  }

  // ============================================================
  // REALTIME EVENT HANDLERS
  // ============================================================

  /// A new bid was placed on this product.
  void _handleRealtimeBid(Map<String, dynamic> data) {
    if (!mounted) return;

    final productId = _toInt(data['product_id']);
    if (productId != null && productId != (_product?.id ?? -1)) return;

    // The same bid can be delivered twice, once with the response of the
    // placement request and once through the Pusher channel.
    final bidId = _toInt(data['bid_id']);
    if (bidId != null && !_seenBidIds.add(bidId)) return;

    final bidAmount = _toDouble(data['bid_amount']);
    final highestBid = _toDouble(data['highest_bid']) ?? bidAmount;
    final totalBids = _toInt(data['total_bids']);
    final bidderId = _toInt(data['bidder_id']);
    final bidderName = data['bidder_name']?.toString();
    final bidderAvatar = data['bidder_avatar']?.toString();
    final commentId = _toInt(data['comment_id']);
    final timeExtended = data['time_extended'] == true;
    final endTimestamp = _toInt(data['auction_end_date']);
    final bidTime = data['bid_time']?.toString();

    final isMyBid = bidderId != null && bidderId == (user_id.$ ?? 0);
    final previousHighest = _currentHighestBid;

    setState(() {
      if (highestBid != null && highestBid > _currentHighestBid) {
        _currentHighestBid = highestBid;
      }
      if (totalBids != null) _totalBids = totalBids;
      if (bidderName != null && bidderName.isNotEmpty) {
        _highestBidder = bidderName;
      }

      if (bidderId != null) {
        if (isMyBid) {
          _userHasBid = true;
          _myStatus = true;
        } else if (_userHasBid) {
          _myStatus = false;
        }
      }

      _minNextBidNow = _currentHighestBid + 0.01;

      // The bid is also rendered inside the chat as an offer.
      if (commentId != null && bidAmount != null) {
        if (_seenCommentIds.add(commentId)) {
          _comments = [
            ..._comments,
            Comment(
              id: commentId,
              userId: bidderId,
              userName: bidderName,
              userAvatar: bidderAvatar,
              comment: bidAmount.toString(),
              offers: 1,
              createdAt: bidTime,
            ),
          ];
        }
      }

      // Keep the bid history in sync.
      if (bidAmount != null) {
        _bidHistory = [
          BidHistory(
            id: _toInt(data['bid_id']),
            userId: bidderId,
            userName: bidderName,
            amount: bidAmount,
            createdAt: bidTime,
          ),
          ..._bidHistory,
        ];
      }

      // The auction was extended because the bid came in during the last
      // seconds.
      if (timeExtended && endTimestamp != null && endTimestamp > 0) {
        final newEnd = DateTime.fromMillisecondsSinceEpoch(endTimestamp * 1000);
        _auctionEndDateTime = newEnd;
        final left = newEnd.difference(DateTime.now());
        if (left.isNegative) {
          _auctionStatus = "ended";
          _timeLeft = Duration.zero;
        } else {
          _timeLeft = left;
          _startCountdown(newEnd);
        }
      }
    });

    if (highestBid != null && highestBid > previousHighest) {
      _playBidNotificationSound();
    }

    if (_isAtBottom && !_userInteractedWithComments) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }
  }

  /// A new chat message was written on this product.
  void _handleRealtimeComment(Map<String, dynamic> data) {
    if (!mounted) return;

    final productId = _toInt(data['product_id']);
    if (productId != null && productId != (_product?.id ?? -1)) return;

    _appendComment(Comment.fromJson(data));
  }

  /// Adds a comment to the chat, ignoring duplicates.
  void _appendComment(Comment comment) {
    if (!mounted) return;

    final id = comment.id;
    if (id != null && !_seenCommentIds.add(id)) return;

    setState(() {
      _comments = [..._comments, comment];
    });

    if (_isAtBottom && !_userInteractedWithComments) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }
  }

  /// The point balance of the signed in user changed.
  void _handleRealtimeBalance(Map<String, dynamic> data) {
    _applyRealtimeBalance(
      _toDouble(data['balance']),
      pointPerBid: _toDouble(data['point_per_bid']),
      pointPerBidCustom: _toDouble(data['point_per_bid_custom']),
    );
  }

  /// Writes a new point balance into the state and into the shared value so
  /// every screen of the app shows the same number.
  void _applyRealtimeBalance(
    double? balance, {
    double? pointPerBid,
    double? pointPerBidCustom,
  }) {
    if (!mounted) return;
    if (balance == null || balance < 0) return;

    // Some refresh responses briefly report zero before the real balance is
    // available. Keep the last known positive value instead of making the
    // wallet flash to zero and back again.
    if (balance == 0 && _pointBalance > 0) return;

    setState(() {
      _pointBalance = balance.toInt();
      _isPointBalanceLoading = false;
      if (pointPerBid != null) _pointPerBid = pointPerBid;
      if (pointPerBidCustom != null) _pointPerBidCustom = pointPerBidCustom;
    });

    points_balance.$ = balance.toInt().toString();
    points_balance.save();
  }

  int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().trim());
  }

  // ============================================================
  // TIMERS
  // ============================================================
  void _startCountdown(DateTime endTime) {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final remaining = endTime.difference(DateTime.now());
      if (remaining.isNegative || remaining.inSeconds <= 0) {
        timer.cancel();
        setState(() {
          _timeLeft = Duration.zero;
          _auctionStatus = "ended";
          _isEndingSoon = false;
          _bellSoundPlayed = false;
        });
        _countdownCircleController.stop();
        _bellPlayer.stop();
        ToastComponent.tickSoundPlaying = false;
        // The auction is over, ask the server who won.
        _fetchRealtimeSnapshot();
        return;
      }

      final seconds = remaining.inSeconds;
      final shouldEnd = seconds > 0 && seconds <= _endingSeconds;

      if (shouldEnd != _isEndingSoon) {
        setState(() => _isEndingSoon = shouldEnd);
        if (shouldEnd && !_bellSoundPlayed) {
          _bellSoundPlayed = true;
          _playBell();
          _countdownCircleController.repeat();
        } else if (!shouldEnd) {
          _bellSoundPlayed = false;
          _countdownCircleController.stop();
          _bellPlayer.stop();
          ToastComponent.tickSoundPlaying = false;
        }
      }

      if (mounted) {
        setState(() => _timeLeft = remaining);
      }
    });
  }

  void _startUpcomingTimer() {
    _upcomingTimer?.cancel();
    final start = _auctionStartDateTime ??
        _parseServerDate(_product?.auctionStartDate) ??
        _product?.getAuctionStartDateTime();
    if (start == null) return;

    _auctionStartDateTime = start;

    _tickUpcoming(start);
    _upcomingTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _tickUpcoming(start),
    );
  }

  void _tickUpcoming(DateTime start) {
    if (!mounted) return;
    final remaining = start.difference(DateTime.now());
    if (remaining.isNegative) {
      _upcomingTimer?.cancel();
      setState(() {
        _timeUntilStart = Duration.zero;
        _auctionStatus = "live";
      });
      final endTime = _auctionEndDateTime ??
          _parseServerDate(_product?.auctionEndDate) ??
          _product!.getAuctionEndDateTime();
      if (endTime != null) {
        _auctionEndDateTime = endTime;
        _startCountdown(endTime);
      }
      return;
    }
    if (mounted) setState(() => _timeUntilStart = remaining);
  }

  Future<void> _playBell() async {
    try {
      await _bellPlayer.stop();
      await _bellPlayer.setReleaseMode(ReleaseMode.release);
      await _bellPlayer.play(
        AssetSource('sounds/bell1.mp3'),
        mode: PlayerMode.lowLatency,
        volume: 0.85,
      );
      ToastComponent.tickSoundPlaying = true;
    } catch (_) {}
  }

  Future<void> _playBidNotificationSound() async {
    try {
      await _audioPlayer.stop();
      await _audioPlayer.play(
        AssetSource('sounds/bid_notification.wav'),
        mode: PlayerMode.lowLatency,
      );
    } catch (_) {}
  }

  // ============================================================
  // COMMENTS SCROLL
  // ============================================================
  void _onCommentsScroll() {
    if (!_commentsScrollController.hasClients) return;
    final max = _commentsScrollController.position.maxScrollExtent;
    final cur = _commentsScrollController.position.pixels;
    final atBottom = cur >= max - 30;
    if (atBottom != _isAtBottom) setState(() => _isAtBottom = atBottom);
    if (!atBottom && cur < max - 80) {
      _userInteractedWithComments = true;
    } else if (atBottom) {
      _userInteractedWithComments = false;
    }
  }

  void _scrollToBottom() {
    if (_commentsScrollController.hasClients &&
        _isAtBottom &&
        !_userInteractedWithComments) {
      _commentsScrollController.animateTo(
        _commentsScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  // ============================================================
  // ACTIONS
  // ============================================================
  Future<void> _placeBidNow() async {
    if (!is_logged_in.$) return _showLoginRequired();
    if (_isProcessing) return;
    if (_auctionStatus != "live") {
      ToastComponent.showWarning(
          AppLocalizations.of(context)!.auction_not_active);
      return;
    }
    final amount = _minNextBidNow;
    setState(() => _isProcessing = true);

    try {
      final response = await _productRepository.placeBid(
        (_product!.id ?? 0).toString(),
        amount.toString(),
        type: "quick",
      );

      if (!mounted) return;
      setState(() => _isProcessing = false);

      if (response.success == true) {
        // The server calculates the quick bid as the current highest bid
        // + 0.01, so the amount it confirms is the one that was placed.
        final placedAmount = response.current_highest ?? amount;

        if (response.timeExtended == true && response.newEndDate != null) {
          ToastComponent.showSuccess(response.message ??
              AppLocalizations.of(context)!.auction_time_extended);
          final newEnd = _parseServerDate(response.newEndDate);
          if (newEnd != null) {
            _auctionEndDateTime = newEnd;
            _startCountdown(newEnd);
          }
        } else {
          ToastComponent.showSuccess(
              response.message ??
                  '${AppLocalizations.of(context)!.bid_placed} ${_formatPrice(placedAmount)}');
        }

        // The live state now arrives through Pusher, the response only
        // confirms what already happened.
        if (response.realtime != null) {
          _handleRealtimeBid(response.realtime!);
        }
        _applyRealtimeBalance(
          response.remaining_balance,
          pointPerBid: response.point_per_bid,
          pointPerBidCustom: response.point_per_bid_custom,
        );
      } else {
        ToastComponent.showError(response.message ??
            AppLocalizations.of(context)!.something_went_wrong);
      }
    } catch (_) {
      if (mounted) setState(() => _isProcessing = false);
      ToastComponent.showError(AppLocalizations.of(context)!.error_placing_bid);
    }
  }

  Future<void> _submitCustomBid() async {
    if (!is_logged_in.$) return _showLoginRequired();
    if (_isProcessing) return;
    if (_auctionStatus != "live") {
      ToastComponent.showWarning(
          AppLocalizations.of(context)!.auction_not_active);
      return;
    }
    final amount = double.tryParse(_bidController.text);
    if (amount == null || amount < _minNextBidNow) {
      ToastComponent.showWarning(
          '${AppLocalizations.of(context)!.bid_must_be_at_least} ${_formatPrice(_minNextBidNow)}');
      return;
    }

    setState(() => _isProcessing = true);
    try {
      final response = await _productRepository.placeBid(
        (_product!.id ?? 0).toString(),
        amount.toString(),
        type: "custom",
      );

      if (!mounted) return;
      setState(() => _isProcessing = false);

      if (response.success == true) {
        _bidController.clear();
        ToastComponent.showSuccess(
            response.message ?? AppLocalizations.of(context)!.bid_placed);

        if (response.realtime != null) {
          _handleRealtimeBid(response.realtime!);
        }
        _applyRealtimeBalance(
          response.remaining_balance,
          pointPerBid: response.point_per_bid,
          pointPerBidCustom: response.point_per_bid_custom,
        );
      } else {
        ToastComponent.showError(response.message ??
            AppLocalizations.of(context)!.error_placing_bid);
      }
    } catch (_) {
      if (mounted) setState(() => _isProcessing = false);
      ToastComponent.showError(AppLocalizations.of(context)!.error_placing_bid);
    }
  }

  Future<void> _sendComment() async {
    if (!is_logged_in.$) return _showLoginRequired();
    if (_isProcessing) return;

    final text = _commentController.text.trim();
    if (text.isEmpty) {
      ToastComponent.showWarning(
          AppLocalizations.of(context)!.please_enter_comment);
      return;
    }

    setState(() => _isProcessing = true);
    try {
      final response =
          await _productRepository.addProductComment(_product!.id ?? 0, text);
      if (!mounted) return;
      setState(() => _isProcessing = false);

      if (response.success == true) {
        _commentController.clear();
        // The new comment is pushed through Pusher, the response is only used
        // to show it right away.
        if (response.comment != null) {
          _appendComment(response.comment!);
        }
        ToastComponent.showSuccess(
            AppLocalizations.of(context)!.comment_added);
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      } else {
        ToastComponent.showError(response.message ??
            AppLocalizations.of(context)!.error_adding_comment);
      }
    } catch (_) {
      if (mounted) setState(() => _isProcessing = false);
      ToastComponent.showError(
          AppLocalizations.of(context)!.error_adding_comment);
    }
  }

  Future<void> _submitReview() async {
    if (!is_logged_in.$) return _showLoginRequired();
    if (_isProcessing) return;
    if (_selectedRating == 0) {
      ToastComponent.showWarning(
          AppLocalizations.of(context)!.please_select_rating);
      return;
    }
    if (_reviewController.text.trim().isEmpty) {
      ToastComponent.showWarning(
          AppLocalizations.of(context)!.please_write_review);
      return;
    }

    setState(() => _isProcessing = true);
    try {
      final response = await _productRepository.addProductReview(
          _product!.id ?? 0, _selectedRating.toInt(), _reviewController.text);
      if (!mounted) return;
      setState(() => _isProcessing = false);

      if (response.success == true) {
        ToastComponent.showSuccess(
            AppLocalizations.of(context)!.review_submitted);
        _selectedRating = 0;
        _reviewController.clear();
        Navigator.pop(context);
        await _fetchReviews();
        _fetchRealtimeSnapshot();
      } else {
        ToastComponent.showError(response.message ??
            AppLocalizations.of(context)!.error_submitting_review);
      }
    } catch (_) {
      if (mounted) setState(() => _isProcessing = false);
      ToastComponent.showError(
          AppLocalizations.of(context)!.error_submitting_review);
    }
  }

  Future<void> _toggleWishlist() async {
    if (!is_logged_in.$) return _showLoginRequired();
    if (_isProcessing) return;

    final wasIn = _isInWishlist;
    setState(() {
      _isProcessing = true;
      _isInWishlist = !wasIn;
    });

    try {
      WishlistResponse response;
      if (wasIn) {
        response =
            await _productRepository.removeFromWishlist(_product!.id ?? 0);
      } else {
        response = await _productRepository.addToWishlist(_product!.id ?? 0);
      }

      if (response.success == true) {
        ToastComponent.showSuccess(
            wasIn
                ? AppLocalizations.of(context)!.removed_from_wishlist
                : AppLocalizations.of(context)!.added_to_wishlist);
        await _fetchWishlistStatus();
      } else {
        setState(() => _isInWishlist = wasIn);
        ToastComponent.showError(
            AppLocalizations.of(context)!.wishlist_update_failed);
      }
    } catch (_) {
      setState(() => _isInWishlist = wasIn);
      ToastComponent.showError(
          AppLocalizations.of(context)!.wishlist_update_failed);
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _contactSeller() async {
    if (!is_logged_in.$) return _showLoginRequired();
    if (_isProcessing) return;

    setState(() => _isProcessing = true);
    try {
      final response =
          await _productRepository.contactSeller(_product!.id ?? 0);
      if (!mounted) return;
      setState(() => _isProcessing = false);

      if (response['success'] == true) {
        ToastComponent.showSuccess(response['message'] ??
            AppLocalizations.of(context)!.message_sent_to_seller);
        final data = response['data'] ?? {};
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => Chat(
                  conversation_id: response['conversation_id'],
                  messenger_name: data['seller_name'] ??
                      AppLocalizations.of(context)!.seller,
                  messenger_title:
                      data['product_name'] ?? _product?.name ?? '',
                  messenger_image: data['seller_avatar'] ?? '',
                ),
              ),
            );
          }
        });
      } else {
        ToastComponent.showError(response['message'] ??
            AppLocalizations.of(context)!.failed_to_contact_seller);
      }
    } catch (_) {
      if (mounted) setState(() => _isProcessing = false);
      ToastComponent.showError(
          AppLocalizations.of(context)!.error_contacting_seller);
    }
  }

  void _onBuyNowPressed() async {
    if (_isBuyNowLoading) return;
    if (_buyNowLink.isEmpty) {
      ToastComponent.showWarning(
          AppLocalizations.of(context)!.payment_link_unavailable);
      return;
    }

    setState(() => _isBuyNowLoading = true);
    try {
      await _productRepository.trackBuyNowClick(_product?.id ?? 0);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => CommonWebviewScreen(
            page_name: AppLocalizations.of(context)!.buy_now_ucf,
            url: _buyNowLink,
          ),
        ),
      );
    } catch (_) {
      ToastComponent.showError(
          AppLocalizations.of(context)!.failed_to_open_payment);
    } finally {
      if (mounted) setState(() => _isBuyNowLoading = false);
    }
  }

  void _showLoginRequired() {
    ToastComponent.showWarning(
        AppLocalizations.of(context)!.please_login_to_continue);
    Navigator.push(context, MaterialPageRoute(builder: (_) => Login()));
  }

  // ============================================================
  // FORMATTING
  // ============================================================
  String _formatPrice(double amount) => FormatHelper.formatPrice(amount);

  String _formatTimeLeft(Duration d) {
    if (d.isNegative) d = Duration.zero;

    final days = d.inDays;
    final h = d.inHours.remainder(24);
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);

    final hh = h.toString().padLeft(2, '0');
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');

    if (days > 0) {
      return '${days}d ${hh}h';
    }
    if (d.inHours > 0) {
      return '${hh}h ${mm}m';
    }
    return '${mm}m ${ss}s';
  }

  String _formatDateTime(String? dateTime) {
    if (dateTime == null || dateTime.trim().isEmpty) return '';
    try {
      final d = DateTime.parse(dateTime);
      return '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}/${d.year} · '
          '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}:${d.second.toString().padLeft(2, '0')}';
    } catch (_) {
      return dateTime;
    }
  }

  String _formatPointCost(double value) {
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
  }

  String _videoIdFromUrl(String url) {
    try {
      final reg = RegExp(
          r'(?:youtube\.com\/(?:[^\/]+\/.+\/|(?:v|e(?:mbed)?)\/|.*[?&]v=)|youtu\.be\/)([^"&?\/\s]{11})');
      final m = reg.firstMatch(url);
      return m?.group(1) ?? '';
    } catch (_) {
      return '';
    }
  }

  // ============================================================
  // BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    if (_isLoading || _product == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFf5f9fd),
        body: _buildShimmer(),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFf5f9fd),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          key: _refreshKey,
          onRefresh: _fetchAllData,
          color: MyTheme.accent_color,
          child: CustomScrollView(
            controller: _mainScrollController,
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _buildTopBar()),
              SliverToBoxAdapter(child: _buildStage()),
              SliverToBoxAdapter(child: _buildPhotoRail()),
              SliverToBoxAdapter(child: _buildSummary()),
              SliverToBoxAdapter(child: _buildHowItWorks()),
              if (_buyNow == 1 && _auctionStatus == "live")
                SliverToBoxAdapter(child: _buildBuyNowCard()),
              SliverToBoxAdapter(child: SizedBox(height: 110.h)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildBidDock(),
    );
  }

  // ============================================================
  // TOP BAR
  // ============================================================
  Widget _buildTopBar() {
    return Container(
      height: 60.h,
      color: Colors.white,
      padding: EdgeInsets.symmetric(horizontal: 9.w),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE4EDF6))),
      ),
      child: Row(
        children: [
          Image.asset(
            'assets/app_logo.png',
            height: 36.h,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Text(
              'Logo',
              style: TextStyle(
                  fontSize: 14.5.sp,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1),
            ),
          ),
          const Spacer(),
          if (is_logged_in.$)
            Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
              decoration: BoxDecoration(
                color: const Color(0xFFecfcfa),
                borderRadius: BorderRadius.circular(30.r),
                border: Border.all(color: const Color(0xFFb8ecea)),
              ),
              child: _isPointBalanceLoading
                  ? SizedBox(
                      width: 12.w,
                      height: 12.w,
                      child: const CircularProgressIndicator(
                          strokeWidth: 1.5, color: Color(0xFF007d7f)),
                    )
                  : Text(
                      '✦ $_pointBalance ${AppLocalizations.of(context)!.points_ucf}',
                      style: TextStyle(
                        fontSize: 9.5.sp,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF007d7f),
                      ),
                    ),
            ),
          SizedBox(width: 6.w),
          GestureDetector(
            onTap: () =>
                is_logged_in.$ ? Navigator.pop(context) : _showLoginRequired(),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 6.h),
              decoration: BoxDecoration(
                color: const Color(0xFFedf6ff),
                borderRadius: BorderRadius.circular(13.r),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    is_logged_in.$ ? Icons.arrow_back : Icons.login,
                    size: 14.sp,
                    color: const Color(0xFF1870d5),
                  ),
                  SizedBox(width: 3.w),
                  Text(
                    is_logged_in.$
                        ? AppLocalizations.of(context)!.exit_ucf ?? 'Exit'
                        : AppLocalizations.of(context)!.login_ucf,
                    style: TextStyle(
                      fontSize: 9.5.sp,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1870d5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // STAGE
  // ============================================================
  Widget _buildStage() {
    final isMobile = _screenWidth < 800;
    final double stageHeight = isMobile
        ? max(600.0, _screenWidth * 1.15)
        : min(_screenWidth * 0.85, 780.0);

    final bottomPad = 13.h + MediaQuery.of(context).padding.bottom;

    return Container(
      margin: EdgeInsets.zero,
      height: stageHeight,
      decoration: const BoxDecoration(
        color: Colors.white,
        // image: DecorationImage(
        //   image: AssetImage('assets/image-background.png'),
        //   fit: BoxFit.cover,
        // ),
      ),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          // ── Main image — contained on the white photo background
          Positioned.fill(
            child: _productImages.isEmpty
                ? const Icon(Icons.image, color: Colors.white54, size: 60)
                : Image.network(
                    _productImages[_currentImageIndex],
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.contain,
                    alignment: Alignment.center,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.image, color: Colors.white54, size: 60),
                  ),
          ),

          // ── Gradient overlay
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x85051629),
                      Colors.transparent,
                      Colors.transparent,
                      Color(0x94051425),
                      Color(0xF7051121),
                    ],
                    stops: [0.0, 0.22, 0.4, 0.65, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // ── Chat overlay
          Positioned(
            left: 13.w,
            right: 13.w,
            bottom: bottomPad,
            height: min(stageHeight * 0.42, 320.0),
            child: _buildChatOverlay(),
          ),

          // ── Floating icons (top-right)
          Positioned(
            top: 13.h,
            right: 13.w,
            child: _buildActionCircles(),
          ),

          // ── Status badge (top-left)
          Positioned(
            top: 13.h,
            left: 13.w,
            child: _buildStatusBadge(),
          ),

          if (_isEndingSoon && _auctionStatus == 'live')
            Positioned.fill(
              child: IgnorePointer(child: _buildCircularCountdown()),
            ),

          // ── More menu (highest z)
          if (_showMoreMenu)
            Positioned(
              top: 60.h,
              right: 9.w,
              child: Material(
                color: Colors.transparent,
                elevation: 24,
                shadowColor: Colors.black54,
                child: _buildMoreMenu(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCircularCountdown() {
    if (_endingSeconds <= 0) {
      return const SizedBox.shrink();
    }

    final remaining = max(0, _timeLeft.inSeconds);
    final progress = (remaining / _endingSeconds).clamp(0.0, 1.0);
    final size = min(200.0, _screenWidth * .5);
    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: progress.toDouble(),
                strokeWidth: 8,
                backgroundColor: const Color(0x2E102C4C),
                color: remaining <= 5
                    ? const Color(0xFFFF4444)
                    : const Color(0xFFFF9800),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$remaining',
                  style: TextStyle(
                    color: const Color(0xFF102C4C),
                    fontSize:
                        max(0.0, min(40.sp, _screenWidth * .08) - 1.5.sp),
                    fontWeight: FontWeight.w800,
                    shadows: const [
                      Shadow(color: Colors.white, blurRadius: 4),
                    ],
                  ),
                ),
                Text(
                  AppLocalizations.of(context)!.seconds_left_short,
                  style: TextStyle(
                    color: const Color(0xCC102C4C),
                    fontSize:
                        max(0.0, min(12.sp, _screenWidth * .02) - 1.5.sp),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge() {
    String label;
    Color bg;
    Color border;

    if (_auctionStatus == "ended") {
      label = AppLocalizations.of(context)!.status_ended_ucf;
      bg = const Color(0xB80B2038);
      border = const Color(0x3BFFFFFF);
    } else if (_auctionStatus == "upcoming") {
      label = AppLocalizations.of(context)!.status_upcoming_ucf;
      bg = const Color(0xB80B2038);
      border = const Color(0x3BFFFFFF);
    } else if (_userHasBid && _myStatus != null) {
      final winning = _myStatus == true;
      label = winning
          ? AppLocalizations.of(context)!.status_winning_ucf
          : AppLocalizations.of(context)!.status_outbid_ucf;
      bg = winning ? const Color(0xEB047E60) : const Color(0xEDAC2848);
      border = winning ? const Color(0xFF62F3C8) : const Color(0xFFFFB3C2);
    } else {
      label = AppLocalizations.of(context)!.status_live_ucf;
      bg = const Color(0xB80B2038);
      border = const Color(0x3BFFFFFF);
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 13.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(100.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9.w,
            height: 9.w,
            decoration: const BoxDecoration(
              color: Color(0xFF9EFFD6),
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(width: 8.w),
          Text(
            label,
            style: TextStyle(
              color: Colors.white,
              fontSize: 11.5.sp,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCircles() {
    return Column(
      children: [
        _actionCircle(
          icon: Icons.more_vert,
          onTap: () => setState(() => _showMoreMenu = !_showMoreMenu),
        ),
        SizedBox(height: 10.h),
        _actionCircle(
          icon: Icons.share_outlined,
          onTap: () {
            Share.share(_product?.link ?? AppConfig.RAW_BASE_URL);
          },
        ),
        if (_product?.hasVideos == true) ...[
          SizedBox(height: 10.h),
          _actionCircle(
            icon: Icons.play_arrow_rounded,
            onTap: _openVideoModal,
          ),
        ],
        SizedBox(height: 10.h),
        _actionCircle(
          icon: Icons.history,
          onTap: _openBidHistoryModal,
        ),
      ],
    );
  }

  Widget _actionCircle({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 48.w,
        height: 48.w,
        decoration: BoxDecoration(
          color: const Color(0xB5071D35),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0x75FFFFFF)),
        ),
        child: Icon(icon, color: Colors.white, size: 22.sp),
      ),
    );
  }

  Widget _buildMoreMenu() {
    return Container(
      width: 236.w,
      padding: EdgeInsets.all(7.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17.r),
        border: Border.all(color: const Color(0xFFE0EDF7)),
        boxShadow: const [
          BoxShadow(
              color: Color(0x66000000), blurRadius: 44, offset: Offset(0, 16)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => setState(() => _showMoreMenu = false),
            child: Container(
              margin: EdgeInsets.only(bottom: 5.h),
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: const Color(0xFFEDF7FC),
                borderRadius: BorderRadius.circular(11.r),
              ),
              child: Row(
                children: [
                  Text(
                    AppLocalizations.of(context)!.options_ucf,
                    style: TextStyle(
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF102C4C)),
                  ),
                  const Spacer(),
                  Container(
                    width: 28.w,
                    height: 28.w,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(9.r),
                    ),
                    child: Icon(Icons.close,
                        size: 18.sp, color: const Color(0xFF102C4C)),
                  ),
                ],
              ),
            ),
          ),
          _moreMenuItem(
            icon: Icons.info_outline,
            label: AppLocalizations.of(context)!.information_ucf,
            onTap: () {
              setState(() => _showMoreMenu = false);
              _showInformationModal();
            },
          ),
          _moreMenuItem(
            icon: _isInWishlist ? Icons.favorite : Icons.favorite_border,
            label: _isInWishlist
                ? AppLocalizations.of(context)!.remove_from_favorites
                : AppLocalizations.of(context)!.add_to_favorites,
            onTap: () {
              setState(() => _showMoreMenu = false);
              _toggleWishlist();
            },
          ),
          _moreMenuItem(
            icon: Icons.mail_outline,
            label: AppLocalizations.of(context)!.contact_seller,
            onTap: () {
              setState(() => _showMoreMenu = false);
              _contactSeller();
            },
          ),
        ],
      ),
    );
  }

  Widget _moreMenuItem(
      {required IconData icon,
      required String label,
      required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 13.h),
        child: Row(
          children: [
            Icon(icon, size: 18.sp, color: const Color(0xFF102C4C)),
            SizedBox(width: 10.w),
            Text(
              label,
              style: TextStyle(
                  fontSize: 12.5.sp,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF102C4C)),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // CHAT OVERLAY (full width + safe area)
  // ============================================================
  Widget _buildChatOverlay() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.max,
      children: [
        Expanded(
          child: _comments.isEmpty
              ? const SizedBox.shrink()
              : ListView.builder(
                  controller: _commentsScrollController,
                  padding: EdgeInsets.zero,
                  itemCount: _comments.length,
                  itemBuilder: (context, i) {
                    final c = _comments[i];
                    if (c.isOffer) return _buildOfferComment(c);
                    final hasAvatar = c.userAvatar?.trim().isNotEmpty == true;
                    final userName = c.userName?.trim() ?? '';
                    return Padding(
                      padding: EdgeInsets.only(bottom: 6.h),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (hasAvatar)
                            ClipOval(
                              child: Image.network(
                                c.userAvatar!,
                                width: 28.w,
                                height: 28.w,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const SizedBox(),
                              ),
                            ),
                          if (!hasAvatar)
                            CircleAvatar(
                              radius: 14.w,
                              backgroundColor: const Color(0xFF7BE8E9),
                              child: Text(
                                userName.isNotEmpty
                                    ? userName[0].toUpperCase()
                                    : 'U',
                                style: TextStyle(
                                  color: const Color(0xFF102C4C),
                                  fontSize: 10.5.sp,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          SizedBox(width: 6.w),
                          Flexible(
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                  horizontal: 10.w, vertical: 7.h),
                              decoration: BoxDecoration(
                                color: const Color(0xB507192A),
                                borderRadius: BorderRadius.circular(13.r),
                                border:
                                    Border.all(color: const Color(0x18FFFFFF)),
                              ),
                              child: RichText(
                                text: TextSpan(
                                  style: TextStyle(
                                    fontSize: 10.5.sp,
                                    color: Colors.white,
                                    height: 1.4,
                                  ),
                                  children: [
                                    TextSpan(
                                      text: '${c.userName ?? 'User'}: ',
                                      style: const TextStyle(
                                          color: Color(0xFF7BE8E9),
                                          fontWeight: FontWeight.w700),
                                    ),
                                    TextSpan(text: c.comment ?? ''),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        SizedBox(height: 8.h),
        Padding(
          padding: EdgeInsets.only(bottom: 4.h),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 14.w),
                  height: 44.h,
                  decoration: BoxDecoration(
                    color: const Color(0xC906172E),
                    borderRadius: BorderRadius.circular(22.r),
                    border: Border.all(color: const Color(0x47FFFFFF)),
                  ),
                  child: TextField(
                    controller: _commentController,
                    style: TextStyle(color: Colors.white, fontSize: 11.5.sp),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 12.h),
                      hintText: AppLocalizations.of(context)!.type_in_chat_ucf,
                      hintStyle: TextStyle(
                          color: const Color(0xFFD1DBE6), fontSize: 11.5.sp),
                    ),
                    onSubmitted: (_) => _sendComment(),
                  ),
                ),
              ),
              SizedBox(width: 8.w),
              GestureDetector(
                onTap: _isProcessing ? null : _sendComment,
                child: Container(
                  width: 44.w,
                  height: 44.w,
                  decoration: const BoxDecoration(
                    color: Color(0xFF0ABFC4),
                    shape: BoxShape.circle,
                  ),
                  child: _isProcessing
                      ? Padding(
                          padding: EdgeInsets.all(10.w),
                          child: const CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : Icon(Icons.send_rounded,
                          color: const Color(0xFF05394B), size: 20.sp),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOfferComment(Comment comment) {
    final userName = comment.userName?.trim();
    final amount = double.tryParse(
          (comment.comment ?? '').replaceAll(',', ''),
        ) ??
        0;

    return Padding(
      padding: EdgeInsets.only(left: 35.w, bottom: 8.h),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 8.h),
          decoration: BoxDecoration(
            color: const Color(0xD90A5546),
            borderRadius: BorderRadius.circular(13.r),
            border: Border.all(color: const Color(0x25FFFFFF)),
          ),
          child: RichText(
            text: TextSpan(
              style: TextStyle(
                color: const Color(0xFFA4FFF2),
                fontSize: 12.5.sp,
                height: 1.45,
              ),
              children: [
                const TextSpan(text: '✦ '),
                TextSpan(
                  text: userName?.isNotEmpty == true ? userName : 'User',
                  style: const TextStyle(
                    color: Color(0xFF7BE8E9),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(
                  text:
                      ' ${AppLocalizations.of(context)!.placed_a_bid_of} ${_formatPrice(amount)}',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // PHOTO RAIL
  // ============================================================
  Widget _buildPhotoRail() {
    if (_productImages.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 9.w, vertical: 9.h),
      padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 9.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: const Color(0xFFE4EDF6)),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0B15365A), blurRadius: 25, offset: Offset(0, 8)),
        ],
      ),
      child: Row(
        children: [
          Text(
            AppLocalizations.of(context)!.product_photos_ucf,
            style: TextStyle(
              fontSize: 9.5.sp,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF102C4C),
            ),
          ),
          SizedBox(width: 9.w),
          GestureDetector(
            onTap: () => _openPhotoViewer(_currentImageIndex),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF7FB),
                borderRadius: BorderRadius.circular(12.r),
                border: Border.all(color: const Color(0xFFC8E6F1)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.search,
                      size: 13.sp, color: const Color(0xFF087E99)),
                  SizedBox(width: 4.w),
                  Text(
                    AppLocalizations.of(context)!.view_photos_ucf ??
                        AppLocalizations.of(context)!.view_photos,
                    style: TextStyle(
                        fontSize: 9.5.sp,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF087E99)),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(width: 9.w),
          Expanded(
            child: SizedBox(
              height: 58.h,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _productImages.length,
                separatorBuilder: (_, __) => SizedBox(width: 9.w),
                itemBuilder: (context, index) {
                  final active = index == _currentImageIndex;
                  return GestureDetector(
                    onTap: () => setState(() => _currentImageIndex = index),
                    child: Container(
                      width: 53.w,
                      height: 58.h,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(
                          color: active
                              ? const Color(0xFF0ABFC4)
                              : const Color(0xFFE0EAF2),
                          width: active ? 3 : 2,
                        ),
                        color: Colors.white,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.network(
                        _productImages[index],
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                            Icons.image_outlined,
                            color: Colors.grey,
                            size: 22),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SizedBox(width: 6.w),
          Text(
            '${_currentImageIndex + 1} / ${_productImages.length}',
            style: TextStyle(
              fontSize: 8.5.sp,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF637A92),
            ),
          ),
        ],
      ),
    );
  }

  void _openPhotoViewer(int index) {
    if (_productImages.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          backgroundColor: Colors.white,
          body: SafeArea(
            child: Column(
              children: [
                Container(
                  height: 56.h,
                  padding: EdgeInsets.symmetric(horizontal: 16.w),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: Color(0xFFE4EDF6))),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '${index + 1} / ${_productImages.length}',
                        style: TextStyle(
                            fontSize: 12.5.sp,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF102C4C)),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => Navigator.pop(ctx),
                        child: Container(
                          width: 40.w,
                          height: 40.w,
                          decoration: const BoxDecoration(
                            color: Color(0xFFEDF4FB),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.close,
                              size: 23.sp, color: const Color(0xFF102C4C)),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: PageController(initialPage: index),
                    itemCount: _productImages.length,
                    itemBuilder: (_, i) => Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          'assets/image-background.png',
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.high,
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment.center,
                              radius: .70,
                              colors: [
                                Color(0xB8FFFFFF),
                                Color(0x7AF6FCFF),
                                Color(0x2ED8F5FF),
                                Color(0x00FFFFFF),
                              ],
                              stops: [.20, .20, .42, 1],
                            ),
                          ),
                        ),
                        PhotoView(
                          imageProvider: NetworkImage(_productImages[i]),
                          backgroundDecoration: const BoxDecoration(
                            color: Colors.transparent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // SUMMARY — timer / price / leader
  // ============================================================
  Widget _buildSummary() {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 9.w, vertical: 9.h),
      padding: EdgeInsets.all(9.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: const Color(0xFFE4EDF6)),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0B15365A), blurRadius: 25, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _product?.name ?? '',
            style: TextStyle(
              fontSize: 18.5.sp,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF102C4C),
              letterSpacing: -0.5,
              height: 1.2,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: 9.h),
          Row(
            children: [
              Expanded(child: _metricTimer()),
              SizedBox(width: 6.w),
              Expanded(child: _metricPrice()),
              SizedBox(width: 6.w),
              Expanded(child: _metricLeader()),
            ],
          ),
        ],
      ),
    );
  }

  // ═══ Left-aligned metric box — label AND value start at the left ═══
  Widget _metricBox({
    required String label,
    required Widget child,
    Color? bgColor,
    Color? labelColor,
    Color? valueColor,
  }) {
    return Container(
      padding: EdgeInsets.all(8.w),
      decoration: BoxDecoration(
        color: bgColor ?? const Color(0xFFF1F7FB),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: const Color(0xFFDCEAF5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            textAlign: TextAlign.left,
            style: TextStyle(
              fontSize: 7.5.sp,
              fontWeight: FontWeight.w600,
              color: labelColor ?? const Color(0xFF637A92),
              height: 1.3,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: 2.h),
          DefaultTextStyle(
            style: TextStyle(
              fontSize: 12.5.sp,
              fontWeight: FontWeight.w900,
              color: valueColor ?? const Color(0xFF102C4C),
              fontFeatures: const [ui.FontFeature.tabularFigures()],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.left,
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _metricTimer() {
    String label;
    String value;
    Color? valColor;

    if (_auctionStatus == "upcoming") {
      label = '⏱ ${AppLocalizations.of(context)!.starts_in_upper}';
      value = _formatTimeLeft(_timeUntilStart);
    } else if (_auctionStatus == "ended") {
      label = '⏱ ${AppLocalizations.of(context)!.ended_upper}';
      value = '—';
    } else {
      label = '⏱ ${AppLocalizations.of(context)!.time_left_upper}';
      value = _formatTimeLeft(_timeLeft);
      if (_isEndingSoon) valColor = const Color(0xFFDC3545);
    }

    final timerText = Text(
      value,
      textAlign: TextAlign.left,
      style: TextStyle(color: valColor ?? const Color(0xFF008E9D)),
    );
    return _metricBox(
      label: label,
      child: _isEndingSoon
          ? FadeTransition(
              opacity: Tween<double>(begin: 1, end: .55).animate(
                _blinkController,
              ),
              child: timerText,
            )
          : timerText,
      valueColor: valColor ?? const Color(0xFF008E9D),
    );
  }

  Widget _metricPrice() {
    return _metricBox(
      label: AppLocalizations.of(context)!.current_bid_upper,
      child: Text(
        _formatPrice(
            _auctionStatus == "upcoming" ? _startingBid : _currentHighestBid),
        textAlign: TextAlign.left,
      ),
    );
  }

  Widget _metricLeader() {
    final display = _highestBidder.isEmpty
        ? '—'
        : (_highestBidder.length > 7
            ? '${_highestBidder.substring(0, 7)}...'
            : _highestBidder);
    return _metricBox(
      label: AppLocalizations.of(context)!.latest_bid_upper,
      child: Text(display, textAlign: TextAlign.left),
    );
  }

  // ============================================================
  // HOW IT WORKS
  // ============================================================
  Widget _buildHowItWorks() {
    final isMobile = _screenWidth < 700;
    final steps = [
      {
        'num': '1',
        'icon': '☝️',
        'title': AppLocalizations.of(context)!.how_step1_title,
        'desc': AppLocalizations.of(context)!.how_step1_desc,
      },
      {
        'num': '2',
        'icon': '⏱️',
        'title': AppLocalizations.of(context)!.how_step2_title,
        'desc': AppLocalizations.of(context)!.how_step2_desc,
      },
      {
        'num': '3',
        'icon': '🏆',
        'title': AppLocalizations.of(context)!.how_step3_title,
        'desc': AppLocalizations.of(context)!.how_step3_desc,
      },
    ];

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 9.w, vertical: 9.h),
      padding: EdgeInsets.all(9.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: const Color(0xFFE4EDF6)),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0B15365A), blurRadius: 25, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context)!.how_title,
            style: TextStyle(
              fontSize: 19.5.sp,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF102C4C),
              letterSpacing: -0.45,
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            AppLocalizations.of(context)!.how_subtitle,
            style: TextStyle(fontSize: 9.sp, color: const Color(0xFF637A92)),
          ),
          SizedBox(height: 19.h),
          if (isMobile)
            Column(
              children: steps.map((s) {
                return Padding(
                  padding: EdgeInsets.symmetric(vertical: 11.h),
                  child: _howStep(s, showBorder: false),
                );
              }).toList(),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: steps.asMap().entries.map((e) {
                final isLast = e.key == steps.length - 1;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: isLast ? 0 : 13.w),
                    child: _howStep(e.value, showBorder: !isLast),
                  ),
                );
              }).toList(),
            ),
          SizedBox(height: 16.h),
          Divider(color: const Color(0xFFE4EDF6)),
          SizedBox(height: 12.h),
          Text(
            AppLocalizations.of(context)!.how_note1,
            style: TextStyle(
                fontSize: 10.5.sp,
                color: const Color(0xFF637A92),
                height: 1.5),
          ),
          SizedBox(height: 8.h),
          Text(
            AppLocalizations.of(context)!.how_note2,
            style: TextStyle(
                fontSize: 10.5.sp,
                color: const Color(0xFF637A92),
                height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _howStep(Map<String, String> s, {required bool showBorder}) {
    return Container(
      padding: EdgeInsets.only(right: showBorder ? 9.w : 0),
      decoration: showBorder
          ? const BoxDecoration(
              border: Border(right: BorderSide(color: Color(0xFFE4EDF6))))
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 25.w,
            height: 25.w,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Color(0xFF1870D5), Color(0xFF0ABFC4)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              s['num']!,
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w800),
            ),
          ),
          SizedBox(width: 9.w),
          Text(s['icon']!, style: TextStyle(fontSize: 21.5.sp, height: 1.15)),
          SizedBox(width: 9.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s['title']!,
                  style: TextStyle(
                      fontSize: 10.5.sp,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF102C4C),
                      height: 1.35),
                ),
                SizedBox(height: 5.h),
                Text(
                  s['desc']!,
                  style: TextStyle(
                      fontSize: 9.5.sp,
                      color: const Color(0xFF637A92),
                      height: 1.48),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BUY NOW
  // ============================================================
  Widget _buildBuyNowCard({bool inModal = false}) {
    final loc = AppLocalizations.of(context)!;
    final compact = _screenWidth < 600;
    final icon = Container(
      width: compact ? 38.w : 42.w,
      height: compact ? 38.w : 42.w,
      decoration: BoxDecoration(
        color: const Color(0xFFE8F8FA),
        borderRadius: BorderRadius.circular(13.r),
      ),
      alignment: Alignment.center,
      child: Icon(Icons.open_in_new_rounded,
          color: const Color(0xFF008FA5), size: 22.sp),
    );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          loc.buy_now_ucf,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13.5.sp,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF102C4C),
          ),
        ),
        SizedBox(height: 4.h),
        Text(
          loc.buy_now_subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 9.5.sp, color: const Color(0xFF637A92)),
        ),
      ],
    );
    final button = GestureDetector(
      onTap: _isBuyNowLoading ? null : _onBuyNowPressed,
      child: Container(
        width: compact ? double.infinity : null,
        constraints: BoxConstraints(minHeight: 43.h),
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: const Color(0xFFE9F8FB),
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(color: const Color(0xFFC9EDF1)),
        ),
        alignment: Alignment.center,
        child: _isBuyNowLoading
            ? SizedBox(
                width: 14.w,
                height: 14.w,
                child: const CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFF00869C),
                ),
              )
            : Text(
                loc.buy_now_ucf,
                style: TextStyle(
                  fontSize: 10.5.sp,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF00869C),
                ),
              ),
      ),
    );
    final card = Container(
      width: double.infinity,
      padding: compact
          ? EdgeInsets.all(13.w)
          : EdgeInsets.symmetric(horizontal: 16.w, vertical: 15.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: const Color(0xFFDCECF3)),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0B102C4C), blurRadius: 16, offset: Offset(0, 5)),
        ],
      ),
      child: compact
          ? Column(
              children: [
                Row(children: [icon, SizedBox(width: 12.w), Expanded(child: copy)]),
                SizedBox(height: 12.h),
                button,
              ],
            )
          : Row(
              children: [
                icon,
                SizedBox(width: 12.w),
                Expanded(child: copy),
                SizedBox(width: 12.w),
                button,
              ],
            ),
    );

    if (inModal) return card;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 16.w : 18.w,
        compact ? 16.h : 18.h,
        compact ? 16.w : 18.w,
        compact ? 22.h : 24.h,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: card,
        ),
      ),
    );
  }

  // ============================================================
  // NOTIFY ME (UPCOMING AUCTIONS)
  // ============================================================
  Future<void> _notifyMe() async {
    if (!is_logged_in.$) {
      _showLoginRequired();
      return;
    }
    final productId = _product?.id;
    if (productId == null) return;

    final loc = AppLocalizations.of(context);
    try {
      final response =
          await _productRepository.notifyMeForAuction(productId);
      if (response['success'] == true) {
        ToastComponent.showSuccess(
          response['message'] ??
              (loc?.notify_me_success_ucf ??
                  'You will be notified when this auction starts!'),
        );
      } else {
        ToastComponent.showError(
          response['message'] ??
              (loc?.failed_to_set_notification_ucf ??
                  'Failed to set notification'),
        );
      }
    } catch (_) {
      ToastComponent.showError(
        loc?.error_setting_notification_ucf ?? 'Error setting notification',
      );
    }
  }

  // ============================================================
  // BID DOCK
  // ============================================================
  Widget _buildBidDock() {
    final loc = AppLocalizations.of(context)!;
    final isLive = _auctionStatus == "live";
    final sliderEnabled = isLive;
    final customEnabled = isLive;

    // The winner gets a direct pay action instead of the disabled "Ended" dock.
    if (_auctionStatus == 'ended' && _isLoggedInWinner()) {
      return SafeArea(
        top: false,
        child: Container(
          padding: EdgeInsets.fromLTRB(9.w, 9.h, 9.w, 9.h),
          decoration: const BoxDecoration(
            color: Color(0xEDFFFFFF),
            border: Border(top: BorderSide(color: Color(0xFFDCEAF5))),
            boxShadow: [
              BoxShadow(
                  color: Color(0x1715365A),
                  blurRadius: 35,
                  offset: Offset(0, -12)),
            ],
          ),
          child: SizedBox(
            height: 56.h,
            child: ElevatedButton(
              onPressed: () => _openWinnerPayAction(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: MyTheme.accent_color,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(17.r)),
              ),
              child: Text(
                _payLink.isNotEmpty ? loc.pay_receive : loc.purchases_ucf,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.5.sp,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final inactiveText = _auctionStatus == 'upcoming'
        ? loc.notify_me_when_starts_ucf
        : loc.ended_ucf;
    final sliderText = !isLive
        ? inactiveText
        : '${loc.slide_to_bid_ucf} - '
            '${_formatPointCost(_pointPerBid)} ${loc.points_plural_ucf}';
    final customText = !isLive
        ? inactiveText
        : '${loc.manual_bid_ucf}';

    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.fromLTRB(9.w, 9.h, 9.w, 9.h),
        decoration: const BoxDecoration(
          color: Color(0xEDFFFFFF),
          border: Border(top: BorderSide(color: Color(0xFFDCEAF5))),
          boxShadow: [
            BoxShadow(
                color: Color(0x1715365A),
                blurRadius: 35,
                offset: Offset(0, -12)),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final thumbWidth = _thumbSize.w;
                  final maxOffset =
                      (constraints.maxWidth - thumbWidth - 10.w)
                          .clamp(0.0, double.infinity)
                          .toDouble();

                  return GestureDetector(
                    onTap: (!isLive && _auctionStatus == 'upcoming')
                        ? _notifyMe
                        : null,
                    onHorizontalDragStart: sliderEnabled
                        ? (details) {
                            setState(() {
                              _thumbStartX = details.localPosition.dx;
                              _isDragging = true;
                            });
                          }
                        : null,
                    onHorizontalDragUpdate: sliderEnabled
                        ? (details) {
                            if (!_isDragging) return;
                            final distance =
                                details.localPosition.dx - _thumbStartX;
                            setState(() {
                              _slideOffset = distance
                                  .clamp(0.0, maxOffset)
                                  .toDouble();
                            });
                          }
                        : null,
                    onHorizontalDragCancel: sliderEnabled
                        ? () {
                            setState(() {
                              _isDragging = false;
                              _slideOffset = 0;
                            });
                          }
                        : null,
                    onHorizontalDragEnd: sliderEnabled
                        ? (_) {
                            if (!_isDragging) return;
                            _isDragging = false;
                            final shouldBid =
                                _slideOffset > maxOffset * 0.75;
                            setState(() => _slideOffset =
                                shouldBid ? maxOffset : 0);
                            Future.delayed(
                              Duration(
                                  milliseconds: shouldBid ? 200 : 300),
                              () {
                                if (mounted) {
                                  setState(() => _slideOffset = 0);
                                }
                              },
                            );
                            if (shouldBid) _placeBidNow();
                          }
                        : null,
                    child: Opacity(
                      opacity: (_auctionStatus == 'upcoming') ? 1.0 : (sliderEnabled ? 1.0 : 0.5),
                      child: Container(
                        height: 56.h,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF0BBDBD), Color(0xFF1870D5)],
                          ),
                          borderRadius: BorderRadius.circular(17.r),
                          border: Border.all(color: const Color(0xFF65E6E1)),
                        ),
                        child: Stack(
                          children: [
                            if (_slideOffset > 0)
                              Positioned(
                                left: 0,
                                top: 0,
                                bottom: 0,
                                width: _slideOffset + thumbWidth,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.27),
                                    borderRadius: BorderRadius.circular(17.r),
                                  ),
                                ),
                              ),
                            Positioned(
                              left: 5.w + thumbWidth + 6.w,
                              right: 8.w,
                              top: 0,
                              bottom: 0,
                              child: Center(
                                child: Text(
                                  sliderText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5.sp,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 5.w + _slideOffset,
                              top: 5.h,
                              child: Container(
                                width: thumbWidth,
                                height: 43.h,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(13.r),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x4D123A57),
                                      blurRadius: 14,
                                      offset: Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: _isProcessing
                                    ? Padding(
                                        padding: EdgeInsets.all(12.w),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: MyTheme.accent_color,
                                        ),
                                      )
                                    : Icon(
                                        Icons.chevron_right,
                                        size: 23.sp,
                                        color: const Color(0xFF1870D5),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(width: 8.w),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: _screenWidth * .47),
              child: GestureDetector(
                onTap: customEnabled ? _showBidInputDialog : null,
                child: Opacity(
                  opacity: customEnabled ? 1.0 : 0.5,
                  child: Container(
                    height: 56.h,
                    padding: EdgeInsets.symmetric(horizontal: 10.w),
                    decoration: BoxDecoration(
                      color: const Color(0xEDFFFFFF),
                      borderRadius: BorderRadius.circular(17.r),
                      border: Border.all(color: const Color(0x80FFFFFF)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '▦',
                          style: TextStyle(
                            fontSize: 15.5.sp,
                            color: const Color(0xFF1163A8),
                          ),
                        ),
                        SizedBox(width: 5.w),
                        Flexible(
                          child: Text(
                            customText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5.sp,
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFF1163A8),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // INFORMATION MODAL
  // ============================================================
  void _showInformationModal() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25.r)),
        child: Container(
          constraints: BoxConstraints(maxHeight: _screenWidth * 1.5),
          padding: EdgeInsets.all(20.w),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppLocalizations.of(ctx)!.auction_information,
                      style: TextStyle(
                          fontSize: 18.5.sp, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, size: 22.sp),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              Text(
                AppLocalizations.of(ctx)!.auction_details_description,
                style:
                    TextStyle(fontSize: 11.5.sp, color: const Color(0xFF637A92)),
              ),
              SizedBox(height: 12.h),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                              child: _infoTile(
                                  AppLocalizations.of(ctx)!.starting_bid,
                                  _formatPrice(_startingBid))),
                          SizedBox(width: 8.w),
                          Expanded(
                              child: _infoTile(
                                  AppLocalizations.of(ctx)!.bidders,
                                  '$_totalBids')),
                        ],
                      ),
                      SizedBox(height: 8.h),
                      Row(
                        children: [
                          Expanded(
                              child: _infoTile(
                                  AppLocalizations.of(ctx)!.highest_bidder,
                                  _highestBidder)),
                          SizedBox(width: 8.w),
                          Expanded(
                              child: _infoTile(
                                  AppLocalizations.of(ctx)!.next_bid,
                                  _formatPrice(_minNextBidNow))),
                        ],
                      ),
                      SizedBox(height: 12.h),
                      Container(
                        padding: EdgeInsets.all(15.w),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F8FC),
                          borderRadius: BorderRadius.circular(15.r),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLocalizations.of(ctx)!.product_description_ucf,
                              style: TextStyle(
                                  fontSize: 12.5.sp,
                                  fontWeight: FontWeight.w800),
                            ),
                            SizedBox(height: 8.h),
                            Html(
                              data: _product?.description ?? '',
                              style: {
                                "body": Style(
                                  margin: Margins.zero,
                                  padding: HtmlPaddings.zero,
                                  fontSize: FontSize(11.5.sp),
                                ),
                              },
                            ),
                            SizedBox(height: 8.h),
                            Text(
                              AppLocalizations.of(ctx)!.product_materials_note,
                              style: TextStyle(
                                  fontSize: 9.5.sp,
                                  color: const Color(0xFF637A92)),
                            ),
                          ],
                        ),
                      ),
                      if (_buyNow == 1 && _auctionStatus == "live") ...[
                        SizedBox(height: 12.h),
                        _buildBuyNowCard(inModal: true),
                      ],
                    ],
                  ),
                ),
              ),
              SizedBox(height: 12.h),
              Container(
                width: double.infinity,
                padding: EdgeInsets.only(top: 12.h),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Color(0xFFE4EDF6))),
                ),
                child: GestureDetector(
                  onTap: () => Navigator.pop(ctx),
                  child: Container(
                    padding: EdgeInsets.symmetric(vertical: 14.h),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDF4FB),
                      borderRadius: BorderRadius.circular(13.r),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      AppLocalizations.of(context)!.close_ucf,
                      style: TextStyle(
                          fontSize: 12.5.sp,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF102C4C)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoTile(String label, String value) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: 15.h, horizontal: 9.w),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F8FC),
        borderRadius: BorderRadius.circular(15.r),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10.5.sp, color: const Color(0xFF637A92)),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 6.h),
          Text(
            value,
            style: TextStyle(
                fontSize: 16.5.sp,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF102C4C)),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BID INPUT DIALOG
  // ============================================================
  void _showBidInputDialog() {
    final loc = AppLocalizations.of(context)!;
    if (_auctionStatus != "live") {
      ToastComponent.showWarning(loc.auction_not_active);
      return;
    }
    _bidController.text = _minNextBidNow.toStringAsFixed(2);

    showDialog(
      context: context,
      barrierColor: const Color(0x9C06152C),
      builder: (ctx) => Dialog(
        insetPadding: EdgeInsets.all(16.w),
        backgroundColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(25.r),
        ),
        child: Container(
          width: min(_screenWidth - 32.w, 480.0),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height - 32.h,
          ),
          padding: EdgeInsets.fromLTRB(20.w, 24.h, 20.w, 18.h),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(25.r),
            boxShadow: const [
              BoxShadow(
                color: Color(0x5506172D),
                blurRadius: 90,
                offset: Offset(0, 30),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(top: 4.h, right: 8.w),
                        child: Text(
                          loc.your_bid_ucf,
                          style: TextStyle(
                            fontSize: 20.5.sp,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF102C4C),
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 40.w,
                      height: 40.w,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF7FB),
                        borderRadius: BorderRadius.circular(13.r),
                        border: Border.all(color: const Color(0xFFD9E8F1)),
                      ),
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: Icon(Icons.close, size: 20.sp),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 8.h),
                Text(
                  '${loc.enter_amount_higher_current_bid} '
                  '${loc.each_bid_costs} '
                  '${_formatPointCost(_pointPerBidCustom)} '
                  '${loc.points_plural_ucf}.',
                  style: TextStyle(
                    fontSize: 12.5.sp,
                    color: const Color(0xFF637A92),
                  ),
                ),
                SizedBox(height: 12.h),
                TextField(
                  controller: _bidController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: TextStyle(
                    fontSize: 18.5.sp,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF102C4C),
                  ),
                  decoration: InputDecoration(
                    enabledBorder: OutlineInputBorder(
                      borderSide: const BorderSide(
                        color: Color(0xFFDCEAF6),
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: const BorderSide(
                        color: Color(0xFF0ABFC4),
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 14.w,
                      vertical: 14.h,
                    ),
                  ),
                ),
                SizedBox(height: 12.h),
                Container(
                  padding: EdgeInsets.only(top: 12.h),
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: Color(0xFFE4EDF6)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.symmetric(vertical: 14.h),
                            backgroundColor: const Color(0xFFEDF4FB),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13.r),
                            ),
                          ),
                          child: Text(
                            loc.close_ucf,
                            style: TextStyle(
                              fontSize: 12.5.sp,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF102C4C),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFF0ABFC4),
                                Color(0xFF1870D5),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(13.r),
                          ),
                          child: TextButton(
                            onPressed: _isProcessing
                                ? null
                                : () {
                                    Navigator.pop(ctx);
                                    _submitCustomBid();
                                  },
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.symmetric(vertical: 14.h),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13.r),
                              ),
                            ),
                            child: Text(
                              loc.confirm_bid_ucf,
                              style: TextStyle(
                                fontSize: 12.5.sp,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // VIDEO
  // ============================================================
  void _openVideoModal() {
    final links = _product?.getVideoLinks() ?? const <String>[];
    final url = links.isEmpty ? '' : links.first;
    if (url.isEmpty) {
      ToastComponent.showInfo(
          AppLocalizations.of(context)!.no_video_available_ucf);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CommonWebviewScreen(
          page_name: AppLocalizations.of(context)!.product_video_ucf,
          url: url,
        ),
      ),
    );
  }

  // ============================================================
  // BID HISTORY
  // ============================================================
  void _openBidHistoryModal() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24.r)),
        child: Container(
          constraints: BoxConstraints(maxHeight: _screenWidth * 1.4),
          padding: EdgeInsets.all(20.w),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context)!.bid_history_ucf,
                      style: TextStyle(
                          fontSize: 18.5.sp, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, size: 22.sp),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              Text(
                '$_totalBids ${_totalBids == 1 ? AppLocalizations.of(context)!.bid_singular_ucf : AppLocalizations.of(context)!.bids_plural_ucf} · ${AppLocalizations.of(context)!.newest_first_ucf}',
                style:
                    TextStyle(fontSize: 10.5.sp, color: const Color(0xFF637A92)),
              ),
              SizedBox(height: 12.h),
              Flexible(
                child: _bidHistory.isEmpty
                    ? Padding(
                        padding: EdgeInsets.symmetric(vertical: 30.h),
                        child: Center(
                          child: Text(
                            AppLocalizations.of(context)!.no_bids_yet_ucf,
                            style: TextStyle(
                                fontSize: 12.5.sp,
                                color: const Color(0xFF637A92)),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _bidHistory.length,
                        separatorBuilder: (_, __) =>
                            Divider(color: const Color(0xFFE6EFF6), height: 1),
                        itemBuilder: (_, i) {
                          final b = _bidHistory[i];
                          return Padding(
                            padding: EdgeInsets.symmetric(vertical: 10.h),
                            child: Row(
                              children: [
                                Text(
                                  '#${(_bidHistory.length - i).toString().padLeft(2, '0')}',
                                  style: TextStyle(
                                      fontSize: 9.5.sp,
                                      color: const Color(0xFF94A5B7)),
                                ),
                                SizedBox(width: 10.w),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        b.userName ??
                                            AppLocalizations.of(context)!
                                                .user_ucf,
                                        style: TextStyle(
                                            fontSize: 12.5.sp,
                                            fontWeight: FontWeight.w700),
                                      ),
                                      Text(
                                        _formatDateTime(b.createdAt),
                                        style: TextStyle(
                                            fontSize: 9.5.sp,
                                            color: const Color(0xFF637A92)),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  _formatPrice(b.amount ?? 0),
                                  style: TextStyle(
                                      fontSize: 12.5.sp,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF007E94)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // WINNER
  // ============================================================
  bool _isLoggedInWinner() {
    if (!is_logged_in.$) return false;
    final uid = _userInfo?.id;
    if (uid == null) return false;
    if (_winnerData != null && _winnerData!.userId == uid) return true;
    return _myStatus == true;
  }

  void _openWinnerPayAction(BuildContext ctx) {
    if (_payLink.isNotEmpty) {
      Navigator.push(
        ctx,
        MaterialPageRoute(
          builder: (_) => CommonWebviewScreen(
            url: _payLink,
            page_name: AppLocalizations.of(ctx)!.pay_for,
          ),
        ),
      );
    } else {
      Navigator.push(
        ctx,
        MaterialPageRoute(
          builder: (_) => const ActivityPage(initialTabIndex: 1),
        ),
      );
    }
  }

  void _showWinnerModalDialog() {
    if (_winnerData == null) return;

    _playBell();

    if (is_logged_in.$ && _winnerData?.userId == _userInfo?.id) {
      _productRepository.sendWinnerNotification(
        _product?.id ?? 0,
        _winnerData?.userId ?? 0,
        _winnerData?.amount ?? 0,
      );
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: EdgeInsets.all(24.w),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [Color(0xFF667EEA), Color(0xFF764BA2)]),
            borderRadius: BorderRadius.circular(32.r),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('🏆', style: TextStyle(fontSize: 46.5.sp)),
              SizedBox(height: 8.h),
              Text(
                AppLocalizations.of(context)!.auction_ended_exclamation,
                style: TextStyle(
                    fontSize: 20.5.sp,
                    fontWeight: FontWeight.w800,
                    color: Colors.white),
              ),
              SizedBox(height: 12.h),
              CircleAvatar(
                radius: 50.w,
                backgroundImage: NetworkImage(_winnerData!.avatar ?? ''),
                child: _winnerData!.avatar == null
                    ? Icon(Icons.person, size: 40.sp)
                    : null,
              ),
              SizedBox(height: 10.h),
              Text(
                _winnerData!.userName ??
                    AppLocalizations.of(context)!.winner_ucf,
                style: TextStyle(
                    fontSize: 16.5.sp,
                    fontWeight: FontWeight.w800,
                    color: Colors.white),
              ),
              SizedBox(height: 6.h),
              Text(
                _formatPrice(_winnerData!.amount ?? 0),
                style: TextStyle(
                    fontSize: 20.5.sp,
                    fontWeight: FontWeight.w800,
                    color: Colors.amber),
              ),
              SizedBox(height: 12.h),
              Text(
                AppLocalizations.of(context)!.congratulations_to_winner,
                style: TextStyle(fontSize: 11.5.sp, color: Colors.white70),
              ),
              if (_isLoggedInWinner()) ...[
                SizedBox(height: 16.h),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    setState(() => _winnerModalShown = true);
                    _openWinnerPayAction(ctx);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30.r)),
                    padding: EdgeInsets.symmetric(
                        horizontal: 24.w, vertical: 12.h),
                  ),
                  child: Text(
                    _payLink.isNotEmpty
                        ? AppLocalizations.of(ctx)!.pay_receive
                        : AppLocalizations.of(ctx)!.purchases_ucf,
                    style: TextStyle(
                        fontSize: 12.5.sp,
                        fontWeight: FontWeight.w800,
                        color: MyTheme.accent_color),
                  ),
                ),
                SizedBox(height: 8.h),
              ],
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  setState(() => _winnerModalShown = true);
                  _fetchRealtimeSnapshot();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30.r)),
                  padding:
                      EdgeInsets.symmetric(horizontal: 24.w, vertical: 12.h),
                ),
                child: Text(
                  AppLocalizations.of(context)!.close_ucf,
                  style: TextStyle(
                      fontSize: 12.5.sp,
                      fontWeight: FontWeight.w800,
                      color: MyTheme.accent_color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // SHIMMER
  // ============================================================
  Widget _buildShimmer() {
    return SingleChildScrollView(
      child: Column(
        children: [
          ShimmerHelper().buildBasicShimmer(height: 600.h),
          SizedBox(height: 10.h),
          Padding(
            padding: EdgeInsets.all(16.w),
            child: Column(
              children: [
                ShimmerHelper()
                    .buildBasicShimmer(height: 30.h, width: double.infinity),
                SizedBox(height: 10.h),
                ShimmerHelper().buildBasicShimmer(height: 20.h, width: 150.w),
                SizedBox(height: 10.h),
                ShimmerHelper().buildBasicShimmer(height: 60.h),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

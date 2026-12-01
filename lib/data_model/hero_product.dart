/// Product featured inside the home hero.
///
/// Returned by `GET /api/v2/home/hero-product`, which picks the product with
/// the same priority as the website: latest hot auction, else ending soon,
/// else latest upcoming auction, else newest product. `null` means the hero
/// has no product to show (the website then falls back to its demo auction).
class HeroProduct {
  HeroProduct({
    this.id,
    this.slug,
    this.name,
    this.thumbnailImage,
    this.auctionStartDate = 0,
    this.auctionEndDate = 0,
    this.heroStatus,
    this.isLive = false,
    this.isUpcoming = false,
    this.priceFormatted,
    this.retailValueFormatted,
    this.price = 0,
    this.pointPerBid = 0,
    this.isAuction = false,
  });

  final int? id;
  final String? slug;
  final String? name;
  final String? thumbnailImage;

  /// Unix timestamps (seconds).
  final int auctionStartDate;
  final int auctionEndDate;

  /// One of: hot, ending, upcoming, ended, product.
  final String? heroStatus;
  final bool isLive;
  final bool isUpcoming;

  /// Already formatted with the store currency on the server.
  final String? priceFormatted;
  final String? retailValueFormatted;

  final double price;
  final int pointPerBid;
  final bool isAuction;

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? 0}') ?? 0;
  }

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? 0}') ?? 0;
  }

  factory HeroProduct.fromJson(Map<String, dynamic> json) => HeroProduct(
        id: json['id'] == null ? null : _toInt(json['id']),
        slug: json['slug']?.toString(),
        name: json['name']?.toString(),
        thumbnailImage: json['thumbnail_image']?.toString(),
        auctionStartDate: _toInt(json['auction_start_date']),
        auctionEndDate: _toInt(json['auction_end_date']),
        heroStatus: json['hero_status']?.toString(),
        isLive: json['is_live'] == true,
        isUpcoming: json['is_upcoming'] == true,
        priceFormatted: json['price_formatted']?.toString(),
        retailValueFormatted: json['retail_value_formatted']?.toString(),
        price: _toDouble(json['main_price']),
        pointPerBid: _toInt(json['point_per_bid']),
        isAuction: _toInt(json['auction_product']) == 1,
      );
}

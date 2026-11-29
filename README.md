# BidPoint — Mobile App

Flutter mobile application for **BidPoint**, a live auction platform based in Mexico.

The app connects to the BidPoint Laravel API and supports real-time auctions, point-based bidding, wishlists, referrals, notifications, and winner payments.

## Project details

- **App name:** BidPoint
- **Backend:** `https://bidpoint.mx`
- **API base URL:** `https://bidpoint.mx/api/v2`
- **Default language:** Spanish (`es`)
- **Supported locales:** English (`en`), Spanish (`es`), Arabic (`ar`)
- **Flutter package:** `active_ecommerce_flutter`
- **Version:** `4.6.1+0`

## Main features

- Live, upcoming, ended, hot, and ending-soon auctions
- Slide-to-bid and manual/custom bidding using points
- Real-time bid, comment, and balance updates through Pusher
- Dynamic point-per-bid cost from the server (including daily increment/custom multiplier settings)
- Notify Me for upcoming auctions and live start countdowns
- Winner popup with direct payment link or Activity → Purchases fallback
- Activity tabs: Bids, Purchases, Favorites (In Progress, Completed, Ended)
- Wishlist / favorites with add/remove sync
- Points balance, point history, cash earnings, referrals, withdrawals
- User notification settings (New bid, Outbid, Auction Won, Point deduction, Chat, etc.)
- In-app and push notifications

## Configuration

API and branding settings are in `lib/app_config.dart`:

- `DOMAIN_PATH` — `bidpoint.mx`
- `API_ENDPATH` — `api/v2`
- `BASE_URL` — full API base URL
- `default_language` — `es`
- `app_name` — `BidPoint`

Localization files are in `lib/l10n/`:

- `app_en.arb` — English (template)
- `app_es.arb` — Spanish
- `app_ar.arb` — Arabic

Any new user-facing string must be added to the ARB files and accessed through `AppLocalizations`.

## Getting started

```bash
flutter pub get
flutter run
```

Build a release APK:

```bash
flutter build apk --release
```

## Repository

This repository contains only the mobile app. The Laravel web/API application is maintained separately.

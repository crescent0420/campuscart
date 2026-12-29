# Test map

Which tests cover each story and rule from [requirements.md](requirements.md). Written by `test/test_map_test.dart`, which fails when a story has no browser test, a rule has no backend test, or this page is out of date.

| ID | Browser tests, in `e2e/` | App tests, in `test/` | Backend tests, in `supabase/tests/` |
| --- | --- | --- | --- |
| V1 | `account.spec.js` | `guest_test.dart` |  |
| V2 | `account.spec.js` | `guest_test.dart` |  |
| U1 | `account.spec.js` | `guest_test.dart`, `member_test.dart` |  |
| U2 | `account.spec.js` | `member_test.dart`, `photo_test.dart` | `090_emails.test.sql` |
| U3 | `account.spec.js` | `fits_everyone_test.dart`, `words_test.dart` | `090_emails.test.sql`, `emails.test.mjs` |
| P1 | `account.spec.js`, `market.spec.js` | `guest_test.dart` |  |
| P2 | `market.spec.js` | `guest_test.dart`, `member_test.dart` |  |
| P3 | `market.spec.js` | `member_test.dart` |  |
| P4 | `market.spec.js` | `member_test.dart` |  |
| P5 | `market.spec.js` | `member_test.dart` |  |
| P6 | `market.spec.js` | `member_test.dart` |  |
| S1 | `market.spec.js` | `member_test.dart`, `photo_test.dart` |  |
| S2 | `market.spec.js` | `member_test.dart` |  |
| S3 | `market.spec.js` | `member_test.dart` |  |
| S4 | `market.spec.js` | `member_test.dart` |  |
| S5 | `market.spec.js` | `member_test.dart` |  |
| S6 | `market.spec.js` | `member_test.dart` |  |
| M1 | `safety.spec.js` | `member_test.dart` |  |
| A1 | `safety.spec.js` | `admin_test.dart` |  |
| A2 | `safety.spec.js` | `admin_test.dart` | `070_backend.test.sql` |
| A3 | `safety.spec.js` | `admin_test.dart` |  |
| A4 | `safety.spec.js` | `admin_test.dart` | `070_backend.test.sql` |
| B1 | `account.spec.js` | `guest_test.dart` | `010_joining.test.sql`, `070_backend.test.sql` |
| B2 |  |  | `010_joining.test.sql` |
| B3 | `account.spec.js` | `guest_test.dart`, `member_test.dart`, `photo_test.dart` | `020_listings.test.sql` |
| B4 | `market.spec.js` | `member_test.dart` | `020_listings.test.sql`, `030_offers_and_sales.test.sql` |
| B5 |  | `member_test.dart` | `020_listings.test.sql` |
| B6 |  |  | `020_listings.test.sql` |
| B7 |  | `format_test.dart`, `member_test.dart` | `020_listings.test.sql`, `070_backend.test.sql` |
| B8 |  | `format_test.dart`, `member_test.dart` | `030_offers_and_sales.test.sql`, `070_backend.test.sql` |
| B9 | `market.spec.js` |  | `030_offers_and_sales.test.sql` |
| B10 |  | `admin_test.dart` | `030_offers_and_sales.test.sql`, `070_backend.test.sql` |
| B11 |  | `member_test.dart` | `030_offers_and_sales.test.sql` |
| B12 | `market.spec.js` | `guest_test.dart` | `010_joining.test.sql`, `030_offers_and_sales.test.sql` |
| B13 | `account.spec.js` |  | `080_privacy_and_time.test.sql`, `090_emails.test.sql`, `emails.test.mjs` |
| B14 | `safety.spec.js` | `member_test.dart` | `040_chat_and_blocks.test.sql` |
| B15 | `safety.spec.js` | `member_test.dart` | `050_admin_and_reports.test.sql`, `070_backend.test.sql` |
| B16 |  | `admin_test.dart` | `030_offers_and_sales.test.sql`, `050_admin_and_reports.test.sql` |
| B17 |  | `format_test.dart` | `080_privacy_and_time.test.sql` |
| B18 | `account.spec.js` | `member_test.dart`, `words_test.dart` | `090_emails.test.sql`, `emails.test.mjs` |

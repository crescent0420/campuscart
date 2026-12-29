# CampusCart API

The app has no server of its own. Supabase turns the [database](database.md) into a web API, and the database checks every request. This page lists the requests the app makes. `supabase/tests/api.test.mjs` runs them against a real local Supabase, so this page and the database cannot drift apart unnoticed.

## Basics

| Topic | How it works |
| --- | --- |
| Address | `https://<project>.supabase.co`, or `http://127.0.0.1:54321` on your computer |
| Key | Every request sends the publishable key in the `apikey` header. It is meant to be public; the permissions protect the data. The secret key never goes into the app |
| Who is asking | Signed-in members also send `Authorization: Bearer <access token>`. Without it the request counts as a visitor's |
| In Flutter | The `supabase_flutter` package builds these requests: `.from('listings').select(...)` or `.rpc('make_offer', params: {...})` |
| Money | Whole Rwandan francs, for example `8000` |
| Times | UTC, for example `2026-12-27T18:05:00+00:00`. The app shows Kigali time |
| Pages | Lists use `limit` and `offset`, 20 rows at a time |

There are three kinds of request: **reading** a table, a few **simple changes**, and **actions** for everything with rules.

## Account

| Request | Send | Result |
| --- | --- | --- |
| `POST /auth/v1/signup` | `email`, `password` (8 or more characters), `data.full_name` | A 6-digit code goes to the email. It works for 1 hour. No session yet |
| `POST /auth/v1/verify` | `type: "signup"`, `email`, `token` (the code) | Session: `access_token` (1 hour) and `refresh_token` |
| `POST /auth/v1/resend` | `type: "signup"`, `email` | A new code |
| `POST /auth/v1/token?grant_type=password` | `email`, `password` | Session |
| `POST /auth/v1/token?grant_type=refresh_token` | `refresh_token` | New session. Each refresh token works once |
| `POST /auth/v1/recover` | `email` | A reset code goes to the email |
| `POST /auth/v1/verify` | `type: "recovery"`, `email`, `token` | Session, used to set the new password |
| `PUT /auth/v1/user` | `password` | Password changed, and an email says so |
| `POST /auth/v1/logout` | nothing | Signed out |

`supabase_flutter` stores the session and refreshes it by itself. After signing in, the app calls `my_account` to learn the member's role and if they are suspended.

## Reading

Values in `{braces}` are filled in by the app. `seller:profiles!listings_seller_id_fkey(...)` means "add the seller's profile, found through this link". The link must be named because some tables point to profiles more than once.

A row you may not see is left out, without an error. One row that is missing means "not found or not yours".

### Campuses and categories (V1)

Who: visitor

```http
GET /rest/v1/campuses?select=id,name&is_active=eq.true&order=position
GET /rest/v1/categories?select=id,slug,name&is_active=eq.true&order=position
```

### Browse, filter and sort (V1, P1)

Who: visitor

The status and date filters are needed, because sellers and admins can also see items that are no longer on sale. Leave out the filters that are not used. Sort with `created_at.desc`, `price_rwf.asc` or `price_rwf.desc`; the `id` at the end keeps pages stable.

```http
GET /rest/v1/listings?select=id,title,price_rwf,condition,seller_id,created_at,campus:campuses(name),photos:listing_photos(path,position)&status=eq.on_sale&expires_at=gt.now&photos.position=eq.1&order=created_at.desc,id&limit=20&offset=0
GET /rest/v1/listings?select=id,title,price_rwf&status=eq.on_sale&expires_at=gt.now&category_id=eq.{category_id}&campus_id=eq.{campus_id}&condition=in.(like_new,good)&price_rwf=gte.1000&price_rwf=lte.20000&order=price_rwf.asc,id&limit=20
```

### Search (V1)

Who: visitor

Finds whole words in the title and description. It does not correct spelling.

```http
GET /rest/v1/listings?select=id,title,price_rwf&status=eq.on_sale&expires_at=gt.now&search=wfts(simple).{words}&limit=20
```

### One listing, with its seller and price history (V1, P3)

Who: visitor

```http
GET /rest/v1/listings?select=*,category:categories(name),campus:campuses(name),photos:listing_photos(path,position),price_changes(old_price_rwf,new_price_rwf,created_at),seller:profiles!listings_seller_id_fkey(id,full_name,photo_path,sales_count,rating_count,rating_average,created_at)&id=eq.{listing_id}&photos.order=position&price_changes.order=created_at
```

### A member's page (P3)

Who: visitor

```http
GET /rest/v1/profiles?select=id,full_name,photo_path,sales_count,rating_count,rating_average,created_at,campus:campuses(name)&id=eq.{seller_id}
GET /rest/v1/ratings?select=stars,comment,created_at,rater:profiles!ratings_rater_id_fkey(full_name)&rated_id=eq.{seller_id}&order=created_at.desc&limit=20
```

### Saved items (P2)

Who: buyer

`listing` is `null` when the item is no longer visible. The app then shows "No longer available".

```http
GET /rest/v1/saved_listings?select=created_at,listing:listings(id,title,price_rwf,status,photos:listing_photos(path,position))&order=created_at.desc
```

### My offers (P4)

Who: buyer

An offer can still say `open` for a few minutes after `expires_at`. The app compares the time and shows it as expired; the database refuses to accept it.

```http
GET /rest/v1/offers?select=id,amount_rwf,status,expires_at,created_at,listing:listings(id,title,price_rwf,status)&buyer_id=eq.{buyer_id}&order=created_at.desc&limit=20
```

### My listings, and the offers on one of them (S3, S5)

Who: seller

```http
GET /rest/v1/listings?select=id,title,price_rwf,status,expires_at,photos:listing_photos(path,position),offers(count)&seller_id=eq.{seller_id}&offers.status=eq.open&order=created_at.desc&limit=20
GET /rest/v1/offers?select=id,amount_rwf,status,expires_at,created_at,buyer:profiles!offers_buyer_id_fkey(id,full_name,rating_count,rating_average)&listing_id=eq.{listing_id}&order=created_at.desc
```

### My sales and purchases (P6, S5, S6)

Who: buyer

For sales, filter on `seller_id` instead.

```http
GET /rest/v1/sales?select=id,price_rwf,status,handed_over_at,completed_at,cancel_reason,listing:listings(id,title),seller:profiles!sales_seller_id_fkey(id,full_name),buyer:profiles!sales_buyer_id_fkey(id,full_name),ratings(rater_id,stars)&buyer_id=eq.{buyer_id}&order=created_at.desc&limit=20
```

### Chats and messages (P5)

Who: buyer

A chat is unread when `last_message_at` is later than your own `buyer_read_at` or `seller_read_at`, or when yours is empty. Messages come newest first; for older ones, ask for those before the oldest you have.

```http
GET /rest/v1/conversations?select=id,last_message_at,buyer_read_at,seller_read_at,listing:listings(id,title,status),seller:profiles!conversations_seller_id_fkey(id,full_name,photo_path),buyer:profiles!conversations_buyer_id_fkey(id,full_name,photo_path),messages(body,sender_id)&messages.order=created_at.desc&messages.limit=1&order=last_message_at.desc.nullslast
GET /rest/v1/messages?select=id,sender_id,body,created_at&conversation_id=eq.{conversation_id}&created_at=lt.now&order=created_at.desc&limit=50
```

### My blocks and reports (M1)

Who: buyer

```http
GET /rest/v1/blocks?select=created_at,member:profiles!blocks_blocked_id_fkey(id,full_name)&order=created_at.desc
GET /rest/v1/reports?select=id,reason,status,created_at,closed_at&reporter_id=eq.{buyer_id}&order=created_at.desc
```

### Admin: reports, reported messages and the log (A1)

Who: admin

```http
GET /rest/v1/reports?select=*,reporter:profiles!reports_reporter_id_fkey(id,full_name),member:profiles!reports_member_id_fkey(id,full_name),listing:listings(id,title,status,seller_id),sale:sales(id,status,seller_id,buyer_id),conversation:conversations(id,seller_id,buyer_id)&status=eq.open&order=created_at
GET /rest/v1/messages?select=id,sender_id,body,created_at&conversation_id=eq.{conversation_id}&order=created_at
GET /rest/v1/admin_actions?select=action,reason,created_at,listing_id,member_id,report_id,admin:profiles!admin_actions_admin_id_fkey(full_name)&order=created_at.desc&limit=20
```

## Simple changes

Send `Prefer: return=representation` with a `PATCH`, and check that one row comes back. An empty list means the row is not yours or does not exist; it is not an error.

| Request | Who | Fields | Stories |
| --- | --- | --- | --- |
| `PATCH /rest/v1/profiles?id=eq.{my_id}` | Member | `full_name`, `photo_path`, `campus_id`, `wants_updates` (emails on or off), `language` (`en`, `fr` or `rw`, for those emails) | U2, U3 |
| `PATCH /rest/v1/listings?id=eq.{listing_id}` | Seller | `title`, `description`, `faults`, `category_id`, `condition`, `price_rwf`, `campus_id`, `meeting_place` | S2 |
| `POST /rest/v1/saved_listings` | Member | `member_id`, `listing_id` | P2 |
| `DELETE /rest/v1/saved_listings?listing_id=eq.{listing_id}` | Member | | P2 |
| `POST /rest/v1/blocks` | Member | `blocker_id`, `blocked_id` | M1 |
| `DELETE /rest/v1/blocks?blocked_id=eq.{member_id}` | Member | | M1 |
| `POST /rest/v1/categories` | Admin | `slug`, `name`, `position`, `is_active` | A3 |
| `PATCH /rest/v1/categories?id=eq.{id}` | Admin | `name`, `position`, `is_active` | A3 |
| `POST /rest/v1/campuses` | Admin | `name`, `position`, `is_active` | A3 |
| `PATCH /rest/v1/campuses?id=eq.{id}` | Admin | `name`, `position`, `is_active` | A3 |

## Actions

Each one is `POST /rest/v1/rpc/<name>` with the fields as JSON. "New id" means the answer is the id of what was made; the others answer `204` with nothing. A field marked `?` can be left out.

Member actions, except `mark_conversation_read` and `my_account`, can also answer `SIGN_IN_REQUIRED` or `MEMBER_SUSPENDED`. Admin actions answer `ADMIN_ONLY` to everyone else.

| Action | Who | Fields | Answer | Can be refused with | Stories |
| --- | --- | --- | --- | --- | --- |
| `my_account` | Member | | `id`, `full_name`, `role`, `suspended_at`, `wants_updates`, `language` | | U1 |
| `create_listing` | Member | `title`, `description`, `category_id`, `condition`, `price_rwf`, `campus_id`, `meeting_place`, `photo_paths`, `faults?` | New id | `TOO_MANY_LISTINGS`, `PHOTO_COUNT`, `PHOTO_NOT_YOURS`, `PHOTO_NOT_UPLOADED`, `PHOTO_USED_TWICE`, `CATEGORY_NOT_AVAILABLE`, `CAMPUS_NOT_AVAILABLE` | S1 |
| `set_listing_photos` | Seller | `listing_id`, `photo_paths` | | `LISTING_NOT_FOUND`, `LISTING_LOCKED`, `PHOTO_COUNT`, `PHOTO_NOT_YOURS`, `PHOTO_NOT_UPLOADED`, `PHOTO_USED_TWICE` | S2 |
| `hide_listing` | Seller | `listing_id` | | `LISTING_NOT_FOUND`, `STATUS_NOT_ALLOWED` | S2 |
| `relist_listing` | Seller | `listing_id` | | `LISTING_NOT_FOUND`, `STATUS_NOT_ALLOWED`, `TOO_MANY_LISTINGS` | S2 |
| `make_offer` | Buyer | `listing_id`, `amount_rwf` | New id | `LISTING_NOT_ON_SALE`, `OWN_LISTING`, `MEMBER_BLOCKED`, `AMOUNT_NOT_ALLOWED`, `OFFER_ALREADY_OPEN` | P4 |
| `withdraw_offer` | Buyer | `offer_id` | | `OFFER_NOT_OPEN` | P4 |
| `decline_offer` | Seller | `offer_id` | | `OFFER_NOT_OPEN` | S3 |
| `accept_offer` | Seller | `offer_id` | New sale id | `OFFER_NOT_FOUND`, `OFFER_NOT_OPEN`, `LISTING_NOT_ON_SALE`, `MEMBER_BLOCKED` | S3 |
| `cancel_sale` | Both | `sale_id`, `reason` | | `SALE_NOT_FOUND`, `SALE_CLOSED`, `REASON_REQUIRED` | S4 |
| `mark_handed_over` | Seller | `sale_id` | | `SALE_NOT_FOUND`, `SALE_CLOSED`, `SELLER_ONLY` | S5 |
| `confirm_received` | Buyer | `sale_id` | | `SALE_NOT_FOUND`, `SALE_CLOSED`, `BUYER_ONLY` | P6 |
| `rate_sale` | Both | `sale_id`, `stars`, `comment?` | New id | `SALE_NOT_FOUND`, `SALE_NOT_COMPLETED`, `RATING_TOO_LATE`, `ALREADY_RATED` | P6, S6 |
| `open_conversation` | Buyer | `listing_id` | New or existing id | `LISTING_NOT_ON_SALE`, `OWN_LISTING`, `MEMBER_BLOCKED` | P5 |
| `open_sale_conversation` | Both | `sale_id` | New or existing id | `SALE_NOT_FOUND` | P5 |
| `send_message` | Both | `conversation_id`, `body` | New id | `CONVERSATION_NOT_FOUND`, `MEMBER_BLOCKED`, `MESSAGE_LENGTH` | P5 |
| `mark_conversation_read` | Both | `conversation_id` | | `CONVERSATION_NOT_FOUND` | P5 |
| `send_report` | Member | `about` (`listing`, `member`, `conversation` or `sale`), `target_id`, `reason`, `details?` | New id | `REPORT_TARGET`, `ALREADY_REPORTED` | M1 |
| `remove_listing` | Admin | `listing_id`, `reason` | | `STATUS_NOT_ALLOWED`, `REASON_REQUIRED` | A1 |
| `close_report` | Admin | `report_id`, `upheld`, `reason` | | `REPORT_CLOSED`, `DECISION_REQUIRED`, `REASON_REQUIRED` | A1 |
| `suspend_member` | Admin | `member_id`, `reason` | | `MEMBER_NOT_SUSPENDABLE`, `REASON_REQUIRED` | A2 |
| `restore_member` | Admin | `member_id`, `reason` | | `MEMBER_NOT_SUSPENDED`, `REASON_REQUIRED` | A2 |
| `admin_members` | Admin | `search?`, `suspended_only?` | Up to 50 rows: `id`, `full_name`, `role`, `suspended_at`, `sales_count`, `open_reports`, `created_at`. Never the email | | A2 |
| `dashboard_figures` | Admin | | `members`, `listings_on_sale`, `sales_completed`, `reports_open` | | A4 |

`condition` is `new`, `like_new`, `good`, `fair` or `worn`. The app marks `new` as New and the other four as Used. A report's `reason` is `fake_photo`, `wrong_item`, `not_received`, `scam`, `rude`, `forbidden_item` or `other`.

## Errors

A broken rule answers `400`. `message` holds the code the app uses to pick its own text; `hint` is a plain sentence for developers.

```json
{ "code": "P0001", "message": "OWN_LISTING", "hint": "You cannot make an offer on your own listing.", "details": null }
```

Editing a listing can be refused with `LISTING_HAS_OFFERS` (title, category or condition after an offer), `LISTING_LOCKED` (reserved, sold or removed), `CATEGORY_NOT_AVAILABLE` or `CAMPUS_NOT_AVAILABLE`.

Four codes protect the data and should never reach the app: `SELLER_FIXED`, `SALE_FIXED`, `HISTORY_KEPT` and `PHOTO_REQUIRED`.

| HTTP | `code` | Meaning | What the app does |
| --- | --- | --- | --- |
| 400 | `P0001` | A rule was broken; see `message` | Show the text for that code |
| 400 | `23514` | A value is outside its limits, such as the price | The form checks the same limits first, so show "Check the form" |
| 401 | `PGRST303` | The access token is too old | Refresh the session and try again |
| 401 | `42501` | A visitor tried something for members | Open the sign-in page |
| 403 | `42501` | A member tried something not allowed | Show "You cannot do this" |
| 409 | `23505` | Already there, such as saving an item twice | Treat it as done |

Account errors look different: the code is in `error_code`.

| HTTP | `error_code` | Meaning |
| --- | --- | --- |
| 400 | `invalid_credentials` | Wrong email or password |
| 400 | `email_not_confirmed` | The code was not entered yet |
| 403 | `otp_expired` | The code is wrong or too old |
| 422 | `weak_password` | Fewer than 8 characters |
| 429 | `over_email_send_rate_limit` | Too many emails; wait a little |

Signing up with an address outside the university answers `403` with `EMAIL_NOT_ALLOWED` in `msg`. The app checks the ending first, so members rarely see it. Signing up with an address that already has an account gives a normal-looking answer on purpose, so nobody can test who has an account.

## Photos

1. Shrink the photo in the app. Listing photos can be 5 MB at most, profile photos 2 MB; JPG, PNG or WebP.
2. Upload it: `POST /storage/v1/object/listing-photos/{my_id}/{random id}.jpg` with the file as the body and its type in `Content-Type`.
3. Send the paths, `{my_id}/{random id}.jpg`, to `create_listing` or `set_listing_photos`. For a profile photo, use the bucket `profile-photos` and set `photo_path` on the profile.

Anyone can open a photo at `/storage/v1/object/public/{bucket}/{path}`.

A member can have 10 uploaded photos that are not used yet. Unused photos are deleted with `DELETE /storage/v1/object/{bucket}` and `{ "prefixes": ["{path}"] }`; the app does this after replacing photos or leaving the form. Photos in use stay, so a buyer never loses the pictures of a sale.

| HTTP | `message` | Meaning |
| --- | --- | --- |
| 400 | `new row violates row-level security policy` | Not your folder, not signed in, suspended, a bad file name, or 10 unused photos |
| 400 | `mime type ... is not supported` | Not a JPG, PNG or WebP |
| 400 | `The object exceeded the maximum allowed size` | Too large |

## Live chat

The app opens one live connection and asks for new rows in `messages`. The reading rules apply, so members hear only about their own chats. In Flutter:

```dart
supabase.channel('messages').onPostgresChanges(
  event: PostgresChangeEvent.insert,
  schema: 'public',
  table: 'messages',
  callback: (change) => showMessage(change.newRecord),
).subscribe();
```

Live messages can be missed while the phone is offline, so the app reads the chat again when it reconnects.

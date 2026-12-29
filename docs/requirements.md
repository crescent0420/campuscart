# CampusCart requirements

Status: questions answered by Crescent on 27 December 2026. This is Step 1 of 7 (requirements, database, API, backend, frontend, testing, deployment).

CampusCart began as a team course project with Saidu Kubwimana. This version is redesigned and rewritten with new code; it keeps the team's field research as its starting point.

## The product

Students at the University of Rwanda sell new and used items to each other at open prices that follow demand and supply, with people they can check. The first five problems below come from the team’s interviews.

| Problem students described | How the new app answers it |
| --- | --- |
| “You said 10k. Now you tell me 15k” | Prices can move with demand, but never in secret: every change is shown, and once an offer is accepted that price is fixed |
| Photos from Google or AI | At least one photo is required, and anyone signed in can report a listing. The app does not claim to detect fake photos |
| The item is not what was advertised | Every item is marked New or Used, with the condition of used items, a box for known faults, and ratings that need a completed sale |
| Posts get lost in WhatsApp | Search, categories, campus and price filters |
| No trust in sellers | Only checked UR emails can sell; real ratings and sale counts |
| Two buyers promised the same item | An accepted offer reserves the item |

- **Users:** visitors, members and admins. One member account can both buy and sell.
- **Money:** prices are in whole Rwandan francs. Buyers pay the seller in person; the app never handles money.
- **Screens:** one Flutter app, as a website and an Android APK. The iPhone version is only checked to build.

| Part | Choice | Why |
| --- | --- | --- |
| App | Flutter 3.50 | Same as the first version |
| Backend | Supabase: PostgreSQL, sign-in, photo storage and live chat | Firebase photo storage [now needs the pay-as-you-go Blaze plan](https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024.md.txt). PostgreSQL can also enforce the price, offer and rating rules itself |
| Emails | A separate email sender, connected to Supabase | Sign-up codes must reach UR inboxes. University mail filters can quarantine them, so this is tested early |
| Tests | Flutter tests, plus permission tests on a real PostgreSQL | Proves one student cannot change another’s data |
| Hosting | Website on Vercel, APK on GitHub Releases | Both are free |

The [Supabase free plan](https://supabase.com/pricing.md) gives a 500 MB database, 1 GB of files and 2 active projects. It pauses a project after a week without use, so a small scheduled visit is needed.

## User stories

| ID | As a... | I want to... | So that... |
| --- | --- | --- | --- |
| V1 | Visitor | browse, search and open listings | I see if the app is useful before joining |
| V2 | Visitor | sign up with my UR email and confirm a code | others know I am from the university |
| U1 | Member | sign in, stay signed in, reset my password and sign out | my account is safe and easy to use |
| U2 | Member | edit my name, photo and campus | people recognise me |
| U3 | Anyone | use the app in English, French or Kinyarwanda | I understand every word |
| P1 | Buyer | filter by category, new or used, condition, price and campus, and sort | I find an item quickly |
| P2 | Buyer | save listings and see them on any device | I can decide later |
| P3 | Buyer | see the price history and the seller’s real rating | I can judge the deal |
| P4 | Buyer | offer less than, exactly or more than the listed price, and withdraw my offer | I can negotiate fairly |
| P5 | Buyer | chat with the seller about one listing | we agree where to meet |
| P6 | Buyer | confirm I received the item, then rate the seller | good sellers stand out |
| S1 | Seller | post an item with 1 to 5 photos, new or used, condition, faults and meeting place | buyers know what they get |
| S2 | Seller | edit, change the price of, hide or renew my listing | it stays correct |
| S3 | Seller | accept or decline offers | I choose the buyer |
| S4 | Seller | cancel a reservation, with a reason | the item goes back on sale if the buyer disappears |
| S5 | Seller | see my active, reserved and sold items | I can follow my sales |
| S6 | Seller | rate the buyer after a sale | serious buyers stand out |
| M1 | Member | report a listing or a person, and block a person | I feel safe |
| A1 | Admin | review reports and remove a listing, with a reason | the market stays honest |
| A2 | Admin | suspend or restore a member, with a reason | scammers cannot continue |
| A3 | Admin | manage categories and campuses | the lists stay correct |
| A4 | Admin | see real figures: listings, sales, members, open reports | I know how the app is doing |

## Permission matrix

The database checks this table, not only the app. **All** = every record, **own** = only your own, **—** = refused.

| Action | Visitor | Member | Admin |
| --- | --- | --- | --- |
| View listings on sale | all | all | all |
| View hidden or removed listings | — | own | all |
| Post, edit, hide or renew a listing | — | own | — |
| Save listings | — | own | — |
| Make or withdraw an offer | — | own, not on your own listing | — |
| Accept or decline an offer | — | on own listings | — |
| Read and send chat messages | — | own chats | — |
| Read reported messages | — | — | only those in a report |
| Confirm a sale or rate the other person | — | own sales | — |
| Report or block | — | own | — |
| Handle reports, remove listings, suspend members | — | — | all |
| Manage categories and campuses | — | — | all |
| Dashboard | — | — | all |

## Listing status flow

A listing moves only along these arrows, and the database refuses anything else.

```mermaid
stateDiagram-v2
    onsale: On sale
    [*] --> onsale: posted
    onsale --> Reserved: offer accepted
    Reserved --> onsale: deal cancelled
    Reserved --> Sold: receipt confirmed
    onsale --> Hidden: seller hides
    Hidden --> onsale: seller shows
    onsale --> Expired: 60 days pass
    Expired --> onsale: seller renews
    Sold --> [*]
```

An admin can also remove a listing at any point before it is sold. Removing a reserved one cancels its sale.

## Data model

Fifteen tables. Each has a `created_at`, and `updated_at` where rows can change. All have an `id` except `saved_listings` and `blocks`, which are found by the two things they link. Details are in [database.md](database.md); the requests are in [api.md](api.md).

```mermaid
erDiagram
    profiles ||--o{ listings : sells
    listings ||--o{ offers : receives
    listings ||--o{ conversations : "is discussed in"
    conversations ||--o{ messages : contains
    offers ||--o| sales : becomes
    sales ||--o{ ratings : "gets up to 2"
    profiles ||--o{ ratings : "is rated by"
    profiles {
        text full_name
        text photo
        uuid campus_id
        text role "member or admin"
        timestamptz suspended_at
    }
    listings {
        uuid seller_id
        uuid category_id
        uuid campus_id
        text title
        text description
        text faults
        text condition
        int price_rwf
        text meeting_place
        text status
        timestamptz expires_at
    }
    offers {
        uuid listing_id
        uuid buyer_id
        int amount_rwf
        text status
        timestamptz expires_at
    }
    sales {
        uuid offer_id
        int price_rwf
        text status
        timestamptz handed_over_at
        timestamptz received_at
        text cancel_reason
    }
    ratings {
        uuid sale_id
        uuid rater_id
        uuid rated_id
        int stars "1 to 5"
        text comment
    }
    conversations {
        uuid listing_id
        uuid buyer_id
        timestamptz last_message_at
        timestamptz buyer_read_at
        timestamptz seller_read_at
    }
    messages {
        uuid conversation_id
        uuid sender_id
        text body
    }
```

Buyer, sender and rater columns also point to `profiles`; those lines are left out to keep the drawing readable.

The other tables support these: `campuses`, `categories`, `listing_photos`, `price_changes`, `saved_listings`, `blocks`, `reports` and `admin_actions`.

## Business rules

The numbers are starting values and can change.

| ID | Rule |
| --- | --- |
| B1 | Only addresses ending in `ur.ac.rw` can sign up, and they must enter the emailed code. Demo accounts are on a short allowed list |
| B2 | Sign-up only creates members. The first admin is set by hand |
| B3 | A listing needs a title, a category, New or Used, the condition if it is used, a price from RWF 100 to 5,000,000, a campus and 1 to 5 photos |
| B4 | A seller can raise or lower the price while the item is on sale. Each change is saved and shown, and open offers keep their own amount. An accepted offer fixes the price |
| B5 | Title, category and condition are locked once a listing has an offer |
| B6 | A member can have 20 listings on sale at most |
| B7 | A listing expires after 60 days; renewing it takes one tap |
| B8 | An offer can be below or above the listed price, within the limits in B3. The seller chooses which one to accept. A buyer has one open offer per listing, and it expires after 48 hours |
| B9 | Accepting an offer reserves the item and declines the other open offers. If two are accepted together, only the first counts |
| B10 | A sale is complete when the buyer confirms receipt, or 3 days after the seller marks it handed over if the buyer has not reported a problem |
| B11 | Each side can rate the other once per completed sale, 1 to 5 stars, within 14 days |
| B12 | A rating average and sale count come only from completed sales. Before the first one, the profile says “New member” |
| B13 | Emails and phone numbers are never shown. Members meet through chat |
| B14 | Blocking stops new chats and offers in both directions |
| B15 | A suspended member cannot post, offer or chat, and their listings are hidden |
| B16 | Sales, ratings and admin actions are never deleted |
| B17 | Times are stored in UTC and shown in Kigali time |
| B18 | A seller gets an email at once about a new offer. A member gets one about a message that is still unread after 5 minutes, and then no more about that chat until they open it. These emails are in the language the member last used the app in. Members can turn them off |

## Quality and limits

- Every story and rule gets at least one automated test, with security switched on.
- No secrets in the repo, only placeholders in an example file.
- Pages work from 360 px wide, with a screen reader, and in light and dark mode.
- Photos are made smaller before upload, to save data and storage.
- **Not included:** payments, delivery, phone push notifications, automatic fake-photo detection, offline use, Google sign-in, and other universities.

## Decisions

| Question | Decision |
| --- | --- |
| Name | CampusCart |
| Backend | Supabase instead of Firebase |
| Who can join | Only University of Rwanda emails; anyone can browse |
| Prices | They follow demand and supply: the listed price can go up or down, and offers can be below or above it. Changes are shown, and an accepted offer fixes the price |
| New or used | Every item is marked New or Used (added on 28 December 2026). Used items also say like new, good, fair or worn |
| Numbers | 5 photos, 60 days, 48 hours and 20 listings to start with |
| Language | English first; French and Kinyarwanda after it works |
| README | One line credits the team project and Saidu Kubwimana |
| Repo | New private repo; the course repo stays untouched |

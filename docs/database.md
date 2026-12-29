# CampusCart database

PostgreSQL 17 on Supabase. The app talks to the database directly, so the database itself enforces the [business rules](requirements.md#business-rules). A changed or fake app cannot get around them.

## Files

| File | What it holds |
| --- | --- |
| `supabase/migrations/…_tables.sql` | 15 tables, their limits and indexes, the campuses and the categories |
| `supabase/migrations/…_rules.sql` | Rules that apply to every change: who can join, status flow, price history, locked fields, totals |
| `supabase/migrations/…_actions.sql` | What members and admins can do, one function per action |
| `supabase/migrations/…_permissions.sql` | Who can see and change what |
| `supabase/migrations/…_backend.sql` | Photo storage, live chat, the sign-up check, scheduled work, and the admin's member list and figures |
| `supabase/migrations/…_sale_chat.sql` | Lets the two people in a sale open their chat |
| `supabase/migrations/…_emails.sql` | Decides who gets an email about an offer or a message, and when |
| `supabase/functions/send-emails/` | Writes and sends those emails. The only code of ours that runs outside the database and the app |
| `supabase/tests/` | Tests for all of it |

Migrations run once, in order. After this step is merged, change the database with a new migration file, never by editing an old one.

## How a request is checked

1. **Grants** say which tables, columns and actions a role may touch. Everything starts closed. `role` and `suspended_at` are not readable on profiles, so nobody can list the admins.
2. **Row level security** says which rows. A member can read their own offers but not a rival's.
3. **Actions** are functions such as `accept_offer`. Each one checks the caller, locks the listing, and saves all its changes together or none.
4. **Limits and triggers** on the tables have the last word, even for our own server code.

Helpers live in a `private` schema that the Supabase API does not serve.

## Who can do what directly

| Table | Visitor | Member | Admin |
| --- | --- | --- | --- |
| campuses, categories | read | read | read, add, edit, switch off |
| profiles | read name, photo, campus, totals | same, and edit their own name, photo, campus, language, and emails on or off | same as member |
| listings | read items on sale | also their own, and items they offered on or chatted about. Edit their own | read all |
| listing_photos, price_changes | read if they can read the listing | same | same |
| saved_listings, blocks | | their own: read, add, delete | same as member |
| offers | | their own, and those on their listings | same as member |
| sales, conversations, messages | | their own | also reported ones |
| ratings | read | read | read |
| reports | | their own | read all |
| admin_actions | | | read all |

Everything else goes through an action.

## Actions

| Who | Actions |
| --- | --- |
| Seller | `create_listing`, `set_listing_photos`, `hide_listing`, `relist_listing`, `decline_offer`, `accept_offer`, `mark_handed_over` |
| Buyer | `make_offer`, `withdraw_offer`, `open_conversation`, `confirm_received` |
| Both | `cancel_sale`, `rate_sale`, `open_sale_conversation`, `send_message`, `mark_conversation_read`, `send_report`, `my_account` |
| Admin | `remove_listing`, `suspend_member`, `restore_member`, `close_report`, `admin_members`, `dashboard_figures` |

A refused action returns a short code, such as `LISTING_NOT_ON_SALE`, and a plain sentence in `hint`. The app turns the code into its own text, which makes translation possible later.

## Where each rule is enforced

| Rule | Where |
| --- | --- |
| B1, B2 | `before_user_created` gives the clear answer at sign-up; `check_email` and `create_profile` on `auth.users` have the last word; demo addresses in `private.allowed_emails` |
| B3 | Column limits on `listings`; `save_photos`; the `needs_photo` trigger |
| B4 | `save_price_change` and `check_listing_change`; the amount is copied into `sales` |
| B5 | `check_listing_change` |
| B6 | `check_listing_limit`. Reserved items count too, because a cancelled sale puts them back on sale |
| B7 | `expires_at`, `relist_listing`, `run_upkeep` |
| B8 | `make_offer`; a unique index on open offers |
| B9 | `accept_offer` locks the listing; a unique index allows one active sale per listing |
| B10 | `confirm_received`, `mark_handed_over`, `run_upkeep` |
| B11 | `rate_sale`; one rating per person and sale |
| B12 | `count_sale` and `count_rating`; the totals cannot be edited |
| B13 | Emails stay in `auth.users`, which the app cannot read. Phone numbers are not stored |
| B14, B15 | `is_blocked` and `is_active_member`, checked in the actions and the listing permissions |
| B16 | `keep_history` triggers |
| B17 | Every time is a `timestamptz`, stored in UTC |
| B18 | `email_about_offer` and `email_about_message` triggers put emails in `private.emails`; `take_emails` drops those nobody needs any more |

`private.run_upkeep()` expires old listings and offers and completes sales after 3 days. If it runs late no rule breaks, because the actions check the times too.

## Choices made while building

- Either side can cancel a sale with a reason until the seller marks it handed over. After that, a problem goes to an admin through a report.
- After a cancelled sale the listing goes back on sale for at least 7 days.
- If an admin upholds a report about an unfinished sale, the sale is cancelled and the listing removed. If they dismiss it, the sale goes on.
- Suspending a member cancels their sales that are not handed over yet, so the other person is free again.
- Admins can read a chat or sale only after someone reports it.

## Run it

You need Docker and the [Supabase CLI](https://supabase.com/docs/guides/local-development). No Supabase account is needed.

```bash
supabase db start                    # start PostgreSQL and apply the migrations
supabase test db                     # rules and permissions
bash supabase/tests/concurrency.sh   # two actions at the same moment
supabase start                       # start the web API too
node --test supabase/tests/api.test.mjs   # every request in api.md
node --test supabase/tests/emails.test.mjs   # the emails, needs Deno 2
supabase db reset                    # start again from empty; do this before testing the rules again
```

The API test needs Node 22 or later. On Windows, run the third command in Git Bash. GitHub runs the same checks on every pull request.

## Work done on a schedule

`pg_cron` runs inside the database:

| Job | When | What |
| --- | --- | --- |
| `campuscart-upkeep` | every 5 minutes | `private.run_upkeep()` |
| `campuscart-cron-log` | every day | Deletes run records older than 7 days |
| `campuscart-emails` | every minute | `private.wake_email_sender()` calls the `send-emails` function when an email is due |
| `campuscart-old-emails` | every day | Deletes records of emails older than 30 days |

## Settings outside the database

`supabase/config.jsonc` holds the sign-in settings, and `supabase/templates/` the emails. The emails show a code and no link, because university mail filters open links and could use them up.

The hosted project needs its own email service. Supabase's built-in one [only writes to members of the project's team](https://supabase.com/docs/guides/auth/auth-smtp), and free projects cannot change the email texts without their own service. [deployment.md](deployment.md) has the steps.

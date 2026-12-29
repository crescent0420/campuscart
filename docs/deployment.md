# Putting CampusCart online

Status: the website is at [campuscart-ur.vercel.app](https://campuscart-ur.vercel.app). All steps below are done, the demo items are on sale, and the Android app is on the [Releases page](https://github.com/crescent0420/campuscart/releases). The repository is private, so only people with access to it can download the app.

| Part | Where | How it gets there | Cost |
| --- | --- | --- | --- |
| Website | Vercel | Vercel builds it after every merge into `main` | Free |
| Database, sign-in, photos and chat | Supabase, in Frankfurt | Supabase applies new migrations after every merge into `main` | Free |
| Android app | GitHub Releases | `release.yml` builds and signs it when a release is published | Free |
| iPhone app | Not published | Only checked to build | |

## Which settings go where

| Setting | Where | Secret? |
| --- | --- | --- |
| `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` | Vercel, Environment Variables | No. Every visitor's browser gets them, and the database rules protect the data |
| The same two, and `SITE_URL` | GitHub, Settings, Secrets and variables, Actions, **Variables** | No |
| `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` | Same page, **Secrets** | Yes |
| The password of the email sender | Supabase, Authentication, Emails, SMTP Settings | Yes |
| `SITE_URL`, `SMTP_USER`, `SMTP_PASSWORD` | Supabase, Edge Functions, Secrets | The password is |
| The database password | Your password manager | Yes |

Never put Supabase's **secret** key in Vercel or in the app. It ignores all database rules. Only the demo items need one, for a few minutes, see below.

## First time, in this order

1. **Supabase project.** Make a project named `campuscart` in Frankfurt (`eu-central-1`). Keep the database password safe.
2. **Database.** In the project: Settings, Integrations, GitHub. Choose this repository, `.` as the folder and `main` as the branch, and turn on "Deploy to production". The tables appear after the next merge. Without this connection, `supabase link` and `supabase db push --remote` on your own computer do the same.
3. **Emails.** Authentication, Emails, SMTP Settings. Supabase's own sender only writes to the project's team, so students would get nothing. For Gmail: host `smtp.gmail.com`, port `587`, and an [app password](https://support.google.com/accounts/answer/185833), not the normal one.
4. **Website.** In Vercel, import this repository and add the two variables. `vercel.json` holds everything else.
5. **Sign-in settings.** The `remotes` block at the end of `supabase/config.jsonc` holds the id of the online project and the address of the website. Change it there when the address changes. Supabase then uses the code emails, the 8-character passwords and the check for UR addresses from this file. Merge it after step 3: free projects cannot change the email texts without their own sender.
6. **First admin.** Sign up on the website. Then run this in Supabase's SQL Editor, with your address:

   ```sql
   update public.profiles set role = 'admin'
   where id = (select id from auth.users where email = 'you@ur.ac.rw');
   ```

7. **Emails about offers and messages.** They come from the function `send-emails`, which Supabase installs after the merge. In the Supabase dashboard: Edge Functions, Secrets, add `SITE_URL` (the address of the website), `SMTP_USER` (the Gmail address) and `SMTP_PASSWORD` (its app password). Then switch the emails on by running this in the SQL Editor, with the id of the project:

   ```sql
   insert into private.email_sender (address)
   values ('https://PROJECT_ID.supabase.co/functions/v1/send-emails');
   ```

   To stop all of them: `delete from private.email_sender;`
8. **Daily check.** Add the three variables on GitHub, then start "Live site" by hand under Actions.

## Demo items

`tool/demo.mjs` puts 11 items on sale, new and used, from four sellers whose names end in "(demo)". Each description says that the item is not really for sale. The photos are from [Unsplash](https://unsplash.com/license).

1. In Supabase: Settings, API Keys, make a new secret key named `demo`.
2. On GitHub: Settings, Secrets and variables, Actions, add it as the secret `SUPABASE_SECRET_KEY`.
3. Under Actions, open "Demo items" and choose Run workflow.
4. Delete the key in both places. The items stay.

To take the items off the site, run this in Supabase's SQL Editor:

```sql
with hidden as (
  update public.listings l set status = 'hidden'
  from public.profiles p
  where p.id = l.seller_id and p.full_name like '% (demo)' and l.status = 'on_sale'
  returning l.id
)
update public.offers o set status = 'declined'
from hidden where o.listing_id = hidden.id and o.status = 'open';
```

## The Android app

Make the signing key once, on your own computer. It asks for a password. The name at the end can be your own.

```
keytool -genkeypair -v -keystore campuscart.jks -alias campuscart -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=CampusCart"
```

Keep the file and its password safe, and never add them to Git. Phones only accept an update that is signed with the same key. In PowerShell, this copies the file as text for `ANDROID_KEYSTORE_BASE64`:

```
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$PWD\campuscart.jks")) | Set-Clipboard
```

To publish a version: on GitHub, Releases, Draft a new release, new tag such as `v1.0.0`, Publish. The signed app is added to the release a few minutes later.

Then, under Actions, open "Android phone" and choose Run workflow. It installs the newest release on two virtual phones, Android 15 and 10, and uses it as a guest. Its pictures are at the bottom of the run's page.

## Every day

`live.yml` visits the site each morning at about 06:20 in Kigali. It checks that the pages open, guests can browse, private data stays private, and only UR addresses can sign up. The visit also keeps Supabase awake, because [a free project may be paused after 7 days with little use](https://supabase.com/docs/guides/deployment/going-into-prod). GitHub emails you when the check fails.

## If something goes wrong

- **The new website is broken:** in Vercel, Deployments, open the last good one and choose Instant Rollback.
- **A migration is wrong:** write a new migration that repairs it. Never change one that has been applied.
- **Students get no codes:** look in Junk and in Microsoft's quarantine first, then at Authentication, Logs in Supabase. The sender may also have reached its limit. For Gmail that is [500 emails a day](https://support.google.com/mail/answer/22839).

## Limits to know

- Supabase's free plan makes no backups. Before a risky change, save a copy with `supabase db dump --remote --data-only -f backup.sql`. It holds personal data, so keep it out of Git.
- With an own email sender, Supabase allows 30 emails an hour. That can be raised under Authentication, Rate Limits. Emails about offers and messages stop at 300 a day, so that Gmail's limit leaves room for sign-up codes.
- The free plan holds 500 MB of data and 1 GB of photos, sends 5 GB a month, and allows 2 active projects per account ([prices](https://supabase.com/pricing)).

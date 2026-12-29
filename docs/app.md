# The app

One Flutter app: a website, an Android app, and an iPhone version that is only checked to build. It talks to the backend described in [api.md](api.md).

## Run it on your computer

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or later, Docker, and the [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started).

1. Start the backend: `supabase start`
2. Copy `config/local.example.json` to `config/local.json`. Put in the publishable key that `supabase status` shows. Git ignores this file.
3. Start the app: `flutter run -d chrome --dart-define-from-file=config/local.json`

Sign-up codes are not really sent on your computer. Read them at http://127.0.0.1:54324. On an Android emulator, use `http://10.0.2.2:54321` as the address, because `127.0.0.1` is the emulator itself.

New members are never admins. To try the admin pages locally, open the database with `docker exec -it supabase_db_campuscart psql -U postgres` and run `update public.profiles set role = 'admin' where full_name = 'Your name';`

## Where things are

| Folder | What is in it |
| --- | --- |
| `lib/main.dart` | Starts the app and connects it to the backend |
| `lib/app.dart` | Every page with its address, and which pages need a sign-in |
| `lib/core/` | Colours, money and dates, and a clear sentence for every error code |
| `lib/data/` | All requests (`market.dart`), who is signed in (`session.dart`), live chats (`inbox.dart`), and the data types |
| `lib/widgets/` | Parts that several screens share |
| `lib/screens/` | The screens, by subject |
| `test/` | App tests: `flutter test` |

## How it works

- Screens never talk to Supabase directly. They call `Market`, so tests can replace it with a fake.
- Hiding a button is only for comfort. The database checks every request again, so a changed app cannot do more than the rules allow.
- Every page has its own address. People can share a link to an item, and the browser's Back button works.
- A page loads its data again when you come back to it from another page.
- Photos are made smaller on the phone before they are sent, to save data.
- Colours follow the light or dark setting of the device, until somebody uses the sun or moon button at the top. That choice is kept on the device (`lib/core/look.dart`).
- The app speaks English, French and Kinyarwanda. It follows the language of the device, until somebody chooses one with the button at the top.

## Three languages

Every sentence goes through `tr('...')` in `lib/core/words.dart`. The English sentence is the key, and the translations are in `assets/words/fr.json` and `assets/words/rw.json`. `{0}` and `{1}` stand for names and numbers and must stay in every translation.

- **Correct a translation:** change the text on the right in one of these files.
- **Write a new sentence:** put it in `tr('...')` and add it to both files. `flutter test test/words_test.dart` lists every sentence that is missing or no longer used, and `test/fits_everyone_test.dart` opens every page in every language on a small phone.
- **Words from members** (titles, messages, names) and categories that an admin adds later stay as they were written.
- The emails about offers and messages have their sentences in `supabase/functions/send-emails/write.ts`. The emails with a code for sign-up or a new password are in English.

## Packages

| Package | Why |
| --- | --- |
| `supabase_flutter` | The official Supabase package: sign-in, data, photos and live chat |
| `go_router` | Page addresses, made by the Flutter team |
| `image_picker` | Choosing photos and making them smaller, made by the Flutter team |
| `cupertino_ui` | The menu for copy and paste on iPhones, in the three languages. It is the iPhone half of `material_ui`, which already needs it |
| `material_ui` | Buttons, forms and menus. The Flutter team moved them out of Flutter into this package |

The font is Hanken Grotesk, under the SIL Open Font License. It is inside the app, so nothing is loaded from Google.

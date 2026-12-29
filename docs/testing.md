# Testing

Three kinds of tests check CampusCart. All of them run on GitHub for every pull request.

| Tests | What they check | How long |
| --- | --- | --- |
| Backend, in `supabase/tests/` | Every rule and permission in the real database, two people acting at the same moment, and every request in [api.md](api.md) | 1 minute |
| App, in `test/` | The screens with a fake backend: forms, questions before big steps, error messages | 1 minute |
| Browser, in `e2e/` | Every user story in a real browser with the real backend, often with two people at once. On GitHub once in Chrome's engine and once in Safari's | 2 minutes |

[test-map.md](test-map.md) shows which tests cover each story and rule. A check fails when one has no test.

## Run them

App tests need only Flutter:

```
flutter test
```

The others need Docker and the Supabase CLI. The email test needs [Deno 2](https://deno.com), which Supabase uses for functions. The browser tests also need Node 22 or later and a config file, see [app.md](app.md).

```
supabase start
supabase db reset
supabase test db
bash supabase/tests/concurrency.sh
node --test supabase/tests/api.test.mjs
node --test supabase/tests/demo.test.mjs
node --test supabase/tests/emails.test.mjs

flutter build web --dart-define-from-file=config/local.json
cd e2e
npm install
npx playwright install chromium
npm test
```

For Safari's engine, install `webkit` instead of `chromium` and run `E2E_BROWSER=webkit npm test`.

Run `supabase test db` right after a reset. The other tests leave rows behind that it does not expect. All tests refuse to run against anything but a Supabase on your own computer.

## Works for everyone

`test/fits_everyone_test.dart` opens every page and checks that:

- everything fits on a screen of 360 by 640, also with text twice as large, and on a computer
- text has enough contrast in light and dark mode (WCAG AA)
- every button has a name for screen readers and is large enough to touch

## Adding a test

Start its name with the stories and rules it covers, for example `P4, B8: offers outside the limits are stopped`. Then write the map again:

```
WRITE_MAP=1 flutter test test/test_map_test.dart
```

On Windows PowerShell, run `$env:WRITE_MAP=1` first and then the `flutter test` part.

## What the tests cannot tell

- How the app feels on a real phone. Try the Android app by hand before a release.
- Whether sign-up emails reach UR inboxes. That is checked with the real email sender, see [deployment.md](deployment.md).

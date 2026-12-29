import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

import 'app.dart';
import 'core/config.dart';
import 'core/last_frame.dart';
import 'core/look.dart';
import 'core/words.dart';
import 'data/inbox.dart';
import 'data/market.dart';
import 'data/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  repeatLastFrame();
  // Every page shows its own address, so people can share a link to an item.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Hanken Grotesk',
    ], await rootBundle.loadString('assets/fonts/HankenGrotesk-OFL.txt'));
  });

  if (!Config.isComplete) {
    runApp(const _SetupNeeded());
    return;
  }

  await Supabase.initialize(url: Config.supabaseUrl, publishableKey: Config.supabaseKey);
  final client = Supabase.instance.client;
  final market = Market(client);
  final session = Session(client);
  await session.refresh();
  runApp(
    App(
      market: market,
      session: session,
      inbox: Inbox(market, session),
      look: await Look.saved(),
      tongue: await Tongue.saved(),
    ),
  );
}

/// Shown to developers who started the app without a config file.
class _SetupNeeded extends StatelessWidget {
  const _SetupNeeded();

  @override
  Widget build(BuildContext context) => const MaterialApp(
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Start the app with --dart-define-from-file=config/local.json. See docs/app.md.'),
        ),
      ),
    ),
  );
}

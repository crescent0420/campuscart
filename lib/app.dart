import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/look.dart';
import 'core/theme.dart';
import 'data/inbox.dart';
import 'data/market.dart';
import 'data/session.dart';
import 'screens/account/account_forms.dart';
import 'screens/account/blocked_screen.dart';
import 'screens/account/edit_profile_screen.dart';
import 'screens/account/me_screen.dart';
import 'screens/admin/admin_screen.dart';
import 'screens/browse/browse_screen.dart';
import 'screens/browse/listing_screen.dart';
import 'screens/browse/member_screen.dart';
import 'screens/browse/saved_screen.dart';
import 'screens/chat/chat_screen.dart';
import 'screens/chat/chats_screen.dart';
import 'screens/deals/offers_screen.dart';
import 'screens/deals/sales_screen.dart';
import 'screens/sell/listing_form_screen.dart';
import 'screens/sell/my_listings_screen.dart';
import 'screens/shell.dart';
import 'widgets/common.dart';
import 'widgets/scope.dart';

class App extends StatefulWidget {
  const App({
    super.key,
    required this.market,
    required this.session,
    required this.inbox,
    required this.look,
    this.start = '/',
  });

  final Market market;
  final Session session;
  final Inbox inbox;
  final Look look;

  /// The first page. Tests use this to open a page directly.
  final String start;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final _router = GoRouter(
    initialLocation: widget.start,
    refreshListenable: widget.session,
    redirect: _guard,
    routes: _routes,
    observers: [pageObserver],
    errorBuilder: (context, _) => const _NoSuchPage(),
  );

  /// Pages that anyone can open. Everything else asks for a sign-in first and
  /// then continues to the page that was asked for. This is only for comfort:
  /// the database refuses the requests anyway.
  static bool _isOpen(String path) =>
      path == '/' || RegExp(r'^/(listing|member)/[^/]+$').hasMatch(path) || _accountPages.contains(path);
  static const _accountPages = {'/sign-in', '/sign-up', '/confirm', '/reset-password'};

  String? _guard(BuildContext context, GoRouterState state) {
    final path = state.uri.path;
    final session = widget.session;
    if (session.isSignedIn) {
      if (_accountPages.contains(path)) return _safeNext(state.uri.queryParameters['next']);
      if (path.startsWith('/admin') && !session.account!.isAdmin) return '/me';
      return null;
    }
    if (_isOpen(path)) return null;
    return Uri(path: '/sign-in', queryParameters: {'next': state.uri.toString()}).toString();
  }

  /// Only pages inside the app, so a link cannot send people elsewhere.
  static String _safeNext(String? next) =>
      next != null && next.startsWith('/') && !next.startsWith('//') && !_accountPages.contains(Uri.parse(next).path)
      ? next
      : '/';

  late final _routes = <RouteBase>[
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => Shell(shell: shell),
      branches: [
        _tab('/', (_) => const BrowseScreen()),
        _tab('/saved', (_) => const SavedScreen()),
        _tab('/chats', (_) => const ChatsScreen()),
        _tab('/me', (_) => const MeScreen()),
      ],
    ),
    _page('/listing/:id', (id, _) => ListingScreen(id: id!)),
    _page('/listing/:id/edit', (id, _) => ListingFormScreen(id: id)),
    _page('/sell', (_, _) => const ListingFormScreen()),
    _page('/member/:id', (id, _) => MemberScreen(id: id!)),
    _page('/chats/:id', (id, _) => ChatScreen(id: id!)),
    _page('/me/edit', (_, _) => const EditProfileScreen()),
    _page('/me/listings', (_, _) => const MyListingsScreen()),
    _page('/me/offers', (_, _) => const OffersScreen()),
    _page('/me/sales', (_, _) => const SalesScreen()),
    _page('/me/blocked', (_, _) => const BlockedScreen()),
    _page('/admin', (_, _) => const AdminScreen()),
    _page('/sign-in', (_, query) => SignInScreen(next: query['next'])),
    _page('/sign-up', (_, query) => SignUpScreen(next: query['next'])),
    _page('/confirm', (_, query) => ConfirmScreen(email: query['email'] ?? '', next: query['next'])),
    _page('/reset-password', (_, _) => const ResetPasswordScreen()),
  ];

  static StatefulShellBranch _tab(String path, WidgetBuilder builder) => StatefulShellBranch(
    routes: [
      GoRoute(
        path: path,
        pageBuilder: (context, state) => NoTransitionPage(
          key: state.pageKey,
          child: Builder(builder: builder),
        ),
      ),
    ],
  );

  static GoRoute _page(String path, Widget Function(String? id, Map<String, String> query) builder) => GoRoute(
    path: path,
    pageBuilder: (_, state) =>
        MaterialPage(key: state.pageKey, child: builder(state.pathParameters['id'], state.uri.queryParameters)),
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scope(
    market: widget.market,
    session: widget.session,
    inbox: widget.inbox,
    look: widget.look,
    child: ValueListenableBuilder(
      valueListenable: widget.look,
      builder: (_, mode, _) => MaterialApp.router(
        title: 'CampusCart',
        debugShowCheckedModeBanner: false,
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        themeMode: mode,
        routerConfig: _router,
      ),
    ),
  );
}

class _NoSuchPage extends StatelessWidget {
  const _NoSuchPage();

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'CampusCart',
    child: EmptyNote(
      icon: Icons.explore_off_outlined,
      title: 'There is no page here',
      text: 'The address may be wrong or the page may have moved.',
      action: FilledButton(onPressed: () => context.go('/'), child: const Text('Browse items')),
    ),
  );
}

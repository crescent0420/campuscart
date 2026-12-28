import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';

/// The member's own corner: their page, items, offers, sales and settings.
class MeScreen extends StatelessWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = Scope.of(context);
    final account = scope.session.account;
    if (account == null) return const SizedBox.shrink();

    Widget line(IconData icon, String title, String path, {String? below}) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: below == null ? null : Text(below),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(path),
    );

    return AppPage(
      title: 'Me',
      hasWayBack: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          if (account.isSuspended) ...[
            const Notice(
              isBad: true,
              icon: Icons.block,
              text: 'Your account is suspended. You can look around, but you cannot sell, offer or chat.',
            ),
            const SizedBox(height: 16),
          ],
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Loader(
              key: ValueKey('${account.id} ${account.fullName} ${VisibleTab.of(context)}'),
              load: () => scope.market.profile(account.id),
              builder: (_, profile, _) => profile == null ? const SizedBox.shrink() : MemberLine(profile),
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                line(
                  Icons.inventory_2_outlined,
                  'My listings',
                  '/me/listings',
                  below: 'On sale, reserved, sold and hidden',
                ),
                const Divider(indent: 56),
                line(Icons.local_offer_outlined, 'My offers', '/me/offers', below: 'Offers you made to sellers'),
                const Divider(indent: 56),
                line(Icons.handshake_outlined, 'Sales and purchases', '/me/sales', below: 'Handover and ratings'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                line(Icons.edit_outlined, 'Edit profile', '/me/edit'),
                const Divider(indent: 56),
                line(Icons.block, 'Blocked members', '/me/blocked'),
                if (account.isAdmin) ...[
                  const Divider(indent: 56),
                  line(Icons.shield_outlined, 'Admin', '/admin', below: 'Reports, members and lists'),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            children: [
              ActionButton(
                label: 'Sign out',
                icon: Icons.logout,
                style: ActionStyle.text,
                onPressed: () async {
                  // Leave this page first. Otherwise the app opens the sign-in
                  // page and this one at the same time, and shows neither.
                  context.go('/');
                  await WidgetsBinding.instance.endOfFrame;
                  await scope.session.signOut();
                },
              ),
              TextButton(
                onPressed: () => showLicensePage(context: context, applicationName: 'CampusCart'),
                child: const Text('Licences'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

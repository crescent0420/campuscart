import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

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
      title: tr('Me'),
      hasWayBack: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          if (account.isSuspended) ...[
            Notice(
              isBad: true,
              icon: Icons.block,
              text: tr('Your account is suspended. You can look around, but you cannot sell, offer or chat.'),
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
                  tr('My listings'),
                  '/me/listings',
                  below: tr('On sale, reserved, sold and hidden'),
                ),
                const Divider(indent: 56),
                line(
                  Icons.local_offer_outlined,
                  tr('My offers'),
                  '/me/offers',
                  below: tr('Offers you made to sellers'),
                ),
                const Divider(indent: 56),
                line(
                  Icons.handshake_outlined,
                  tr('Sales and purchases'),
                  '/me/sales',
                  below: tr('Handover and ratings'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                line(Icons.edit_outlined, tr('Edit profile'), '/me/edit'),
                const Divider(indent: 56),
                line(Icons.block, tr('Blocked members'), '/me/blocked'),
                if (account.isAdmin) ...[
                  const Divider(indent: 56),
                  line(Icons.shield_outlined, tr('Admin'), '/admin', below: tr('Reports, members and lists')),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            children: [
              ActionButton(
                label: tr('Sign out'),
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
                child: Text(tr('Licences')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

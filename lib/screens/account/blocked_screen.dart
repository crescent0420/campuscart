import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';

class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final market = Scope.of(context).market;
    return AppPage(
      title: 'Blocked members',
      child: Loader(
        load: market.blocked,
        builder: (context, members, reload) => members.isEmpty
            ? const EmptyNote(
                icon: Icons.block,
                title: 'You blocked nobody',
                text: 'You can block someone from their page or from a chat.',
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final member in members)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Panel(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: MemberLine(
                          member,
                          below: 'You cannot contact each other',
                          trailing: ActionButton(
                            label: 'Unblock',
                            style: ActionStyle.text,
                            onPressed: () async {
                              await market.unblock(member.id);
                              await reload();
                            },
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

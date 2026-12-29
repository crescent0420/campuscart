import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final market = Scope.of(context).market;
    return AppPage(
      title: tr('Blocked members'),
      child: Loader(
        load: market.blocked,
        builder: (context, members, reload) => members.isEmpty
            ? EmptyNote(
                icon: Icons.block,
                title: tr('You blocked nobody'),
                text: tr('You can block someone from their page or from a chat.'),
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
                          below: tr('You cannot contact each other'),
                          // Leaves room for the name when the text is large.
                          trailing: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 150),
                            child: ActionButton(
                              label: tr('Unblock'),
                              style: ActionStyle.text,
                              onPressed: () async {
                                await market.unblock(member.id);
                                await reload();
                              },
                            ),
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

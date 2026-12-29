import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

/// Finds members and suspends or restores them (A2).
class MembersTab extends StatefulWidget {
  const MembersTab({super.key});

  @override
  State<MembersTab> createState() => _MembersTabState();
}

class _MembersTabState extends State<MembersTab> {
  String _search = '';
  bool _suspendedOnly = false;

  @override
  Widget build(BuildContext context) {
    final Scope(:market, :session) = Scope.read(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(labelText: tr('Find a member by name'), prefixIcon: Icon(Icons.search)),
          onSubmitted: (text) => setState(() => _search = text.trim()),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Only suspended members')),
          value: _suspendedOnly,
          onChanged: (isOn) => setState(() => _suspendedOnly = isOn),
        ),
        Loader(
          key: ValueKey('$_search $_suspendedOnly'),
          load: () => market.members(search: _search, suspendedOnly: _suspendedOnly),
          builder: (context, members, reload) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (members.isEmpty) Text(tr('No members found.')),
              for (final member in members)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Panel(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      title: Text(member.fullName),
                      subtitle: Text(_facts(member)),
                      onTap: () => context.push('/member/${member.id}'),
                      trailing: member.role == 'admin' || member.id == session.id
                          ? null
                          : ActionButton(
                              label: member.suspendedAt == null ? tr('Suspend') : tr('Restore'),
                              style: ActionStyle.text,
                              onPressed: () => _change(member, reload),
                            ),
                    ),
                  ),
                ),
              if (members.length == 50) Text(tr('Showing the first 50. Search by name to find others.')),
            ],
          ),
        ),
      ],
    );
  }

  static String _facts(MemberRow member) => [
    if (member.role == 'admin') tr('Admin'),
    if (member.suspendedAt != null) tr('Suspended since {0}', [shortDate(member.suspendedAt!)]),
    count(member.salesCount, '{0} sale', '{0} sales'),
    if (member.openReports > 0) count(member.openReports, '{0} open report', '{0} open reports'),
  ].join(', ');

  Future<void> _change(MemberRow member, Future<void> Function() reload) async {
    final market = Scope.read(context).market;
    final isActive = member.suspendedAt == null;
    final reason = await askReason(
      context,
      title: isActive ? tr('Suspend {0}?', [member.fullName]) : tr('Restore {0}?', [member.fullName]),
      text: isActive
          ? tr(
              'Their listings are hidden, and they cannot sell, offer or chat. Sales not handed over yet are cancelled.',
            )
          : tr('Their listings come back and they can sell, offer and chat again.'),
      yes: isActive ? tr('Suspend') : tr('Restore'),
    );
    if (reason == null) return;
    isActive ? await market.suspend(member.id, reason) : await market.restore(member.id, reason);
    await reload();
  }
}

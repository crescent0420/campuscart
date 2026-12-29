import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

/// What admins did, and why. Nobody can change or delete it (B16).
class LogTab extends StatelessWidget {
  const LogTab({super.key});

  @override
  Widget build(BuildContext context) => Loader<List<AdminAction>>(
    load: Scope.read(context).market.adminLog,
    builder: (_, actions, reload) => actions.isEmpty
        ? EmptyNote(
            icon: Icons.history,
            title: tr('Nothing in the log yet'),
            text: tr('Each admin action appears here with its reason.'),
          )
        : RefreshIndicator(
            onRefresh: reload,
            child: ListView.separated(
              itemCount: actions.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (_, index) {
                final action = actions[index];
                return ListTile(
                  title: Text(action.label),
                  subtitle: Text('${action.reason}\n${action.adminName}, ${shortDate(action.createdAt)}'),
                );
              },
            ),
          ),
  );
}

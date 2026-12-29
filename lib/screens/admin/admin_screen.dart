import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';
import 'lists_tab.dart';
import 'log_tab.dart';
import 'members_tab.dart';
import 'reports_tab.dart';
import '../../core/words.dart';

/// Only admins reach this page, and the database refuses everyone else.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    child: AppPage(
      title: tr('Admin'),
      width: 760,
      bottom: TabBar(
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: [
          Tab(text: tr('Reports')),
          Tab(text: tr('Members')),
          Tab(text: tr('Lists')),
          Tab(text: tr('Log')),
        ],
      ),
      child: TabBarView(children: [ReportsTab(), MembersTab(), ListsTab(), LogTab()]),
    ),
  );
}

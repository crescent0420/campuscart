import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';
import 'lists_tab.dart';
import 'log_tab.dart';
import 'members_tab.dart';
import 'reports_tab.dart';

/// Only admins reach this page, and the database refuses everyone else.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
    length: 4,
    child: AppPage(
      title: 'Admin',
      width: 760,
      bottom: TabBar(
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: [
          Tab(text: 'Reports'),
          Tab(text: 'Members'),
          Tab(text: 'Lists'),
          Tab(text: 'Log'),
        ],
      ),
      child: TabBarView(children: [ReportsTab(), MembersTab(), ListsTab(), LogTab()]),
    ),
  );
}

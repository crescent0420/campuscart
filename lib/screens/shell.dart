import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';
import '../widgets/scope.dart';

/// The four main pages with their menu: at the bottom on phones, on the left
/// on wide screens. "Sell" opens on top of the page you are on.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with RouteAware {
  int _visits = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.of(context) case final PageRoute<dynamic> page) pageObserver.subscribe(this, page);
  }

  @override
  void dispose() {
    pageObserver.unsubscribe(this);
    super.dispose();
  }

  /// Back on the main pages: what they list may have changed.
  @override
  void didPopNext() => setState(() => _visits++);

  static const _tabs = [
    (Icons.storefront_outlined, Icons.storefront, 'Browse'),
    (Icons.bookmark_outline, Icons.bookmark, 'Saved'),
    (Icons.chat_bubble_outline, Icons.chat_bubble, 'Chats'),
    (Icons.person_outline, Icons.person, 'Me'),
  ];
  static const _sellAt = 2;

  void _open(BuildContext context, int place) {
    if (place == _sellAt) {
      context.push('/sell');
      return;
    }
    final branch = place > _sellAt ? place - 1 : place;
    setState(() => _visits++);
    widget.shell.goBranch(branch, initialLocation: branch == widget.shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    final page = VisibleTab(visit: _visits, child: shell);
    final unread = Scope.of(context).inbox.unread;
    final current = shell.currentIndex >= _sellAt ? shell.currentIndex + 1 : shell.currentIndex;

    Widget icon(IconData data, String label) => label == 'Chats' && unread > 0
        ? Badge(
            label: ExcludeSemantics(child: Text('$unread')),
            child: Icon(data, semanticLabel: '$unread unread'),
          )
        : Icon(data);

    final isWide = MediaQuery.sizeOf(context).width >= 840;
    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: current,
              onDestinationSelected: (place) => _open(context, place),
              labelType: NavigationRailLabelType.all,
              groupAlignment: -0.9,
              destinations: [
                for (final (index, (outline, filled, label)) in _tabs.indexed) ...[
                  if (index == _sellAt)
                    const NavigationRailDestination(icon: Icon(Icons.add_circle), label: Text('Sell')),
                  NavigationRailDestination(
                    icon: icon(outline, label),
                    selectedIcon: icon(filled, label),
                    label: Text(label),
                  ),
                ],
              ],
            ),
            Expanded(child: page),
          ],
        ),
      );
    }
    return Scaffold(
      body: page,
      bottomNavigationBar: NavigationBar(
        selectedIndex: current,
        onDestinationSelected: (place) => _open(context, place),
        destinations: [
          for (final (index, (outline, filled, label)) in _tabs.indexed) ...[
            if (index == _sellAt) const NavigationDestination(icon: Icon(Icons.add_circle), label: 'Sell'),
            NavigationDestination(icon: icon(outline, label), selectedIcon: icon(filled, label), label: label),
          ],
        ],
      ),
    );
  }
}

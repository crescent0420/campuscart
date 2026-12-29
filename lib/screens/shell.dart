import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/brand.dart';
import '../widgets/common.dart';
import '../widgets/scope.dart';
import '../core/words.dart';

/// The four main pages with their menu: at the bottom on phones, at the top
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

  /// In English, because the language can change while the app is open.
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
            child: Icon(data, semanticLabel: tr('{0} unread', [unread])),
          )
        : Icon(data);

    if (MediaQuery.sizeOf(context).width >= wideScreen) {
      return Scaffold(
        body: Column(
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: pageSide(context), vertical: 8),
                child: BrandRow(
                  menu: [
                    for (final (index, (_, _, label)) in _tabs.indexed) ...[
                      if (index == _sellAt) _MenuItem(tr('Sell'), false, () => _open(context, _sellAt)),
                      _MenuItem(
                        tr(label),
                        index == shell.currentIndex,
                        () => _open(context, index >= _sellAt ? index + 1 : index),
                        count: label == 'Chats' ? unread : 0,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(context: context, removeTop: true, child: page),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      body: page,
      bottomNavigationBar: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Theme.of(context).dividerTheme.color!)),
        ),
        child: NavigationBar(
          selectedIndex: current,
          onDestinationSelected: (place) => _open(context, place),
          destinations: [
            for (final (index, (outline, filled, label)) in _tabs.indexed) ...[
              if (index == _sellAt) NavigationDestination(icon: Icon(Icons.add_circle), label: tr('Sell')),
              NavigationDestination(icon: icon(outline, label), selectedIcon: icon(filled, label), label: tr(label)),
            ],
          ],
        ),
      ),
    );
  }
}

/// One page in the menu of wide screens.
class _MenuItem extends StatelessWidget {
  const _MenuItem(this.label, this.isOn, this.onTap, {this.count = 0});
  final String label;
  final bool isOn;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Semantics(
        selected: isOn,
        child: TextButton(
          style: TextButton.styleFrom(foregroundColor: isOn ? colors.onSurface : colors.onSurfaceVariant),
          onPressed: onTap,
          child: Badge(
            isLabelVisible: count > 0,
            offset: const Offset(14, -8),
            label: Text('$count', semanticsLabel: tr('{0} unread', [count])),
            child: Text(label, style: TextStyle(fontSize: 16, fontWeight: isOn ? FontWeight.w700 : FontWeight.w500)),
          ),
        ),
      ),
    );
  }
}

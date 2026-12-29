import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'scope.dart';

/// From this width the menu is at the top instead of the bottom.
const wideScreen = 840.0;

/// The space left and right of a full-width page.
double pageSide(BuildContext context) => ((MediaQuery.sizeOf(context).width - 1200) / 2).clamp(16.0, 400.0);

/// The name of the app, the [menu] on wide screens, [actions], and "Sign in"
/// for guests.
class BrandRow extends StatelessWidget {
  const BrandRow({super.key, this.menu = const [], this.actions = const []});
  final List<Widget> menu;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    const name = Text(
      'CampusCart',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.6),
    );
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              const Flexible(child: name),
              if (menu.isNotEmpty) const SizedBox(width: 24),
              ...menu,
            ],
          ),
        ),
        ...actions,
        if (!Scope.of(context).session.isSignedIn)
          TextButton(onPressed: () => context.push('/sign-in'), child: const Text('Sign in')),
      ],
    );
  }
}

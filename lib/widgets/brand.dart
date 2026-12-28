import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'scope.dart';

/// From this width the menu is at the top instead of the bottom.
const wideScreen = 840.0;

/// The space left and right of a full-width page.
double pageSide(BuildContext context) => ((MediaQuery.sizeOf(context).width - 1200) / 2).clamp(16.0, 400.0);

/// The name of the app, the [menu] on wide screens, and "Sign in" for guests.
class BrandRow extends StatelessWidget {
  const BrandRow({super.key, this.menu = const []});
  final List<Widget> menu;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Flexible(
        child: Text(
          'CampusCart',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4),
        ),
      ),
      const SizedBox(width: 24),
      ...menu,
      const Spacer(),
      if (!Scope.of(context).session.isSignedIn)
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          onPressed: () => context.push('/sign-in'),
          child: const Text('Sign in'),
        ),
    ],
  );
}

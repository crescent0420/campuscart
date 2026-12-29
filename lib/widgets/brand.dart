import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'scope.dart';
import '../core/words.dart';

/// From this width the menu is at the top instead of the bottom.
const wideScreen = 840.0;

/// The space left and right of a full-width page.
double pageSide(BuildContext context) => ((MediaQuery.sizeOf(context).width - 1200) / 2).clamp(16.0, 400.0);

/// The name of the app, the [menu] on wide screens, [actions], the language, the
/// light and dark switch, and "Sign in" for guests.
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
        const _Languages(),
        const _LightSwitch(),
        if (!Scope.of(context).session.isSignedIn)
          // Small phones have no room for the words.
          if (MediaQuery.sizeOf(context).width < 480)
            IconButton(tooltip: tr('Sign in'), icon: const Icon(Icons.login), onPressed: () => context.push('/sign-in'))
          else
            TextButton(onPressed: () => context.push('/sign-in'), child: Text(tr('Sign in'))),
      ],
    );
  }
}

class _Languages extends StatelessWidget {
  const _Languages();

  @override
  Widget build(BuildContext context) {
    final tongue = Scope.read(context).tongue;
    return PopupMenuButton<Language>(
      // Also in English, for somebody who opened the wrong language.
      tooltip: tongue.value == Language.english ? 'Language' : '${tr('Language')} (Language)',
      icon: const Icon(Icons.translate),
      initialValue: tongue.value,
      onSelected: tongue.choose,
      itemBuilder: (_) => [
        for (final language in Language.values) PopupMenuItem(value: language, child: Text(language.name)),
      ],
    );
  }
}

/// Shows what a tap brings: a sun in dark mode and a moon in light mode.
class _LightSwitch extends StatelessWidget {
  const _LightSwitch();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: isDark ? tr('Light mode') : tr('Dark mode'),
      icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
      onPressed: () => Scope.read(context).look.choose(isDark ? ThemeMode.light : ThemeMode.dark),
    );
  }
}

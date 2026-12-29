import 'package:material_ui/material_ui.dart';

import '../core/look.dart';
import '../core/words.dart';
import '../data/inbox.dart';
import '../data/market.dart';
import '../data/session.dart';

/// Hands the backend, the signed-in member, the chats, the look and
/// the language to every screen.
class Scope extends InheritedNotifier<Listenable> {
  Scope({
    super.key,
    required this.market,
    required this.session,
    required this.inbox,
    required this.look,
    required this.tongue,
    required super.child,
  }) : super(notifier: Listenable.merge([session, inbox]));

  final Market market;
  final Session session;
  final Inbox inbox;
  final Look look;
  final Tongue tongue;

  /// Rebuilds the caller when the session or the chats change.
  static Scope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Scope>()!;

  /// Only reads, for button presses and `initState`.
  static Scope read(BuildContext context) => context.getInheritedWidgetOfExactType<Scope>()!;
}

/// Counts how often the main menu was used, so that a tab can load its list
/// again when the member comes back to it.
class VisibleTab extends InheritedWidget {
  const VisibleTab({super.key, required this.visit, required super.child});
  final int visit;

  static int of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<VisibleTab>()?.visit ?? 0;

  @override
  bool updateShouldNotify(VisibleTab old) => old.visit != visit;
}

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/messages.dart';
import '../core/words.dart';

/// A page with a title and one column that stays readable on wide screens.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    this.name,
    required this.child,
    this.actions = const [],
    this.width = 680,
    this.bottom,
    this.hasWayBack = true,
    this.footer,
    this.isOverPhoto = false,
  });

  /// Stays at the bottom of the screen, for the most important buttons.
  final Widget? footer;

  /// The page starts with a photo, and the buttons at the top lie on it.
  final bool isOverPhoto;

  /// False on the main tabs, which have the menu.
  final bool hasWayBack;
  final String title;

  /// What the page is called, when the name is not shown at the top.
  final String? name;
  final Widget child;
  final List<Widget> actions;
  final double width;
  final PreferredSizeWidget? bottom;

  @override
  Widget build(BuildContext context) {
    final page = PageName(name ?? title, child: _page(context));
    if (!isOverPhoto) return page;
    return IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          fixedSize: const Size.square(40),
          minimumSize: const Size.square(40),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      child: page,
    );
  }

  Widget _page(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: isOverPhoto,
    bottomNavigationBar: footer,
    appBar: AppBar(
      backgroundColor: isOverPhoto ? Colors.transparent : null,
      foregroundColor: isOverPhoto ? Colors.black : null,
      // A page opened from a link has nothing to go back to, so offer the
      // browse page instead.
      leading: context.canPop() || !hasWayBack
          ? null
          : IconButton(
              tooltip: tr('Browse items'),
              icon: const Icon(Icons.storefront_outlined),
              onPressed: () => context.go('/'),
            ),
      // The title of a main tab stands above the column, also on wide screens.
      titleSpacing: hasWayBack ? null : math.max(16, (MediaQuery.sizeOf(context).width - width) / 2 + 16),
      title: Text(title),
      actions: [...actions, const SizedBox(width: 8)],
      bottom: bottom,
    ),
    body: SafeArea(
      top: !isOverPhoto,
      child: Centered(width: width, child: child),
    ),
  );
}

/// The name on the browser's tab, which a screen reader says first, and which
/// tells several open items apart.
class PageName extends StatelessWidget {
  const PageName(this.name, {super.key, required this.child});
  final String name;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Pages below this one stay alive with their tickers off. When this page
    // shows again, they go on, and this builds again.
    final isShown = TickerMode.valuesOf(context).enabled;
    // Asking for the colour also builds this again after a switch between light
    // and dark, which puts the plain app name on the tab.
    final color = Theme.of(context).colorScheme.surface;
    if (kIsWeb && isShown) {
      SystemChrome.setApplicationSwitcherDescription(
        ApplicationSwitcherDescription(
          label: name.isEmpty ? 'CampusCart' : '$name - CampusCart',
          primaryColor: color.toARGB32(),
        ),
      );
    }
    return child;
  }
}

/// Keeps a page in one column. The mouse wheel also works over the empty
/// sides, as people expect from a website.
class Centered extends StatelessWidget {
  const Centered({super.key, required this.child, this.width = 680});
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerSignal: (event) {
      if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
      // The first to answer wins, so a list under the mouse scrolls only once.
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        final list = _listIn(context);
        if (list == null) return;
        // A chat starts at the bottom, so it counts the other way.
        final isReversed = axisDirectionIsReversed(list.axisDirection);
        list.position.pointerScroll(isReversed ? -event.scrollDelta.dy : event.scrollDelta.dy);
      });
    },
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: child,
      ),
    ),
  );

  /// The first thing on the page that scrolls up and down.
  static ScrollableState? _listIn(BuildContext context) {
    ScrollableState? found;
    void look(Element element) {
      if (found != null) return;
      if (element case StatefulElement(state: final ScrollableState list)
          when axisDirectionToAxis(list.axisDirection) == Axis.vertical &&
              list.position.hasContentDimensions &&
              list.position.maxScrollExtent > 0) {
        found = list;
      } else {
        element.visitChildren(look);
      }
    }

    context.visitChildElements(look);
    return found;
  }
}

/// Tells pages when they are on top again. The router in app.dart feeds it.
final pageObserver = RouteObserver<PageRoute<dynamic>>();

/// Loads something and shows a spinner, an error with "Try again", or the
/// result. Call `LoaderState.reload` (through a key or [builder]) to refresh.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T value, Future<void> Function() reload) builder;

  @override
  State<Loader<T>> createState() => LoaderState<T>();
}

class LoaderState<T> extends State<Loader<T>> with RouteAware {
  T? _value;
  bool _hasValue = false;
  Object? _error;
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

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

  /// The page on top was closed, also with the browser's own Back button.
  /// Something may have changed there.
  @override
  void didPopNext() => reload();

  Future<void> reload() async {
    final turn = ++_turn;
    if (_error != null) setState(() => _error = null);
    try {
      final value = await widget.load();
      if (!mounted || turn != _turn) return;
      setState(() {
        _value = value;
        _hasValue = true;
        _error = null;
      });
    } catch (error) {
      if (!mounted || turn != _turn) return;
      // Keep showing what is there when only a refresh failed.
      if (_hasValue) {
        showNote(context, messageFor(error));
      } else {
        setState(() => _error = error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return ErrorNote(error: _error!, onRetry: reload);
    if (!_hasValue) return const Waiting();
    return widget.builder(context, _value as T, reload);
  }
}

class Waiting extends StatelessWidget {
  const Waiting({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(48),
    child: Center(child: CircularProgressIndicator(semanticsLabel: tr('Loading'))),
  );
}

class ErrorNote extends StatelessWidget {
  const ErrorNote({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => EmptyNote(
    icon: Icons.wifi_off_rounded,
    title: tr('This page did not load'),
    text: messageFor(error),
    action: FilledButton(onPressed: onRetry, child: Text(tr('Try again'))),
  );
}

/// An empty page that says what to do next.
class EmptyNote extends StatelessWidget {
  const EmptyNote({super.key, required this.icon, required this.title, required this.text, this.action});

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

/// A title inside a page, which screen readers can jump to.
class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    header: true,
    child: Text(text, style: style ?? Theme.of(context).textTheme.titleLarge),
  );
}

/// A soft grey block that groups related things on a page.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

/// A coloured strip with one message, such as "Your account is suspended".
class Notice extends StatelessWidget {
  const Notice({super.key, required this.text, this.icon = Icons.info_outline, this.isBad = false});
  final String text;
  final IconData icon;
  final bool isBad;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (back, front) = isBad
        ? (colors.errorContainer, colors.onErrorContainer)
        : (colors.primaryContainer, colors.onPrimaryContainer);
    return Semantics(
      container: true,
      liveRegion: isBad,
      child: Container(
        decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: front),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: TextStyle(color: front)),
            ),
          ],
        ),
      ),
    );
  }
}

void showNote(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), width: MediaQuery.sizeOf(context).width > 600 ? 480 : null));

/// A button that shows it is busy and tells what went wrong. While it works it
/// cannot be pressed again.
class ActionButton extends StatefulWidget {
  const ActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = ActionStyle.filled,
  });

  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final ActionStyle style;

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

enum ActionStyle { filled, outlined, text }

class _ActionButtonState extends State<ActionButton> {
  bool _busy = false;

  Future<void> _press() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } catch (error) {
      if (mounted) showNote(context, messageFor(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final press = _busy || widget.onPressed == null ? null : _press;
    final icon = _busy
        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : widget.icon == null
        ? null
        : Icon(widget.icon, size: 20);
    final label = Text(widget.label);
    return switch (widget.style) {
      ActionStyle.filled => FilledButton.icon(onPressed: press, icon: icon, label: label),
      ActionStyle.outlined => OutlinedButton.icon(onPressed: press, icon: icon, label: label),
      ActionStyle.text => TextButton.icon(onPressed: press, icon: icon, label: label),
    };
  }
}

/// Asks yes or no. The yes button repeats what will happen.
Future<bool> confirm(BuildContext context, {required String title, required String text, required String yes}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Keep it as it is'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

/// Asks for a reason and returns it, or null when the person stops.
Future<String?> askReason(BuildContext context, {required String title, required String text, required String yes}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(title: title, text: text, yes: yes),
    );

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title, required this.text, required this.yes});
  final String title;
  final String text;
  final String yes;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Form(
      key: _form,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.text),
            const SizedBox(height: 16),
            TextFormField(
              controller: _reason,
              autofocus: true,
              maxLength: 300,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: tr('Reason')),
              validator: (value) => (value ?? '').trim().length < 3 ? tr('Write at least 3 characters.') : null,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Go back'))),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) Navigator.pop(context, _reason.text.trim());
        },
        child: Text(widget.yes),
      ),
    ],
  );
}

/// Runs an action from a menu or an icon, and tells what went wrong.
Future<void> attempt(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (error) {
    if (context.mounted) showNote(context, messageFor(error));
  }
}

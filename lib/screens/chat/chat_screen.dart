import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/messages.dart';
import '../../data/inbox.dart';
import '../../data/market.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/report_sheet.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

/// One chat about one item. New messages arrive live.
class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final market = Scope.read(context).market;
    return Loader(
      load: () => (market.conversation(id), market.messages(id)).wait,
      builder: (context, loaded, _) => loaded.$1 == null
          ? AppPage(
              title: tr('Chat'),
              child: EmptyNote(
                icon: Icons.chat_bubble_outline,
                title: tr('This chat is not here'),
                text: tr('It does not exist or is not yours.'),
              ),
            )
          : _Chat(chat: loaded.$1!, latest: loaded.$2),
    );
  }
}

class _Chat extends StatefulWidget {
  const _Chat({required this.chat, required this.latest});
  final Conversation chat;
  final List<Message> latest;

  @override
  State<_Chat> createState() => _ChatState();
}

class _ChatState extends State<_Chat> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  late final Market _market = Scope.read(context).market;
  late final Inbox _inbox = Scope.read(context).inbox;
  late final String _me = Scope.read(context).session.id!;
  late final List<StreamSubscription<void>> _listening;

  /// Newest first, as the list is drawn from the bottom up.
  late List<Message> _messages = widget.latest;
  late bool _hasOlder = widget.latest.length == 50;
  bool _isLoadingOlder = false;

  @override
  void initState() {
    super.initState();
    _listening = [
      _inbox.arrivals.where((message) => message.conversationId == widget.chat.id).listen((message) {
        _add([message]);
        if (message.senderId == _me || !mounted) return;
        _markRead();
        // Screen readers say the new message without leaving the text field.
        SemanticsService.sendAnnouncement(View.of(context), message.body, Directionality.of(context));
      }),
      // Messages can be missed while the phone is offline.
      _inbox.connected.listen((_) => _catchUp()),
    ];
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 300) _loadOlder();
    });
    _markRead();
  }

  @override
  void dispose() {
    for (final subscription in _listening) {
      subscription.cancel();
    }
    _text.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add(List<Message> more) {
    if (!mounted) return;
    final byId = {
      for (final message in _messages) message.id: message,
      for (final message in more) message.id: message,
    };
    setState(() => _messages = byId.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt)));
  }

  Future<void> _markRead() async {
    try {
      await _market.markRead(widget.chat.id);
      await _inbox.refresh();
    } on Exception {
      // Only the "New" mark stays; the next visit tries again.
    }
  }

  Future<void> _catchUp() async {
    try {
      _add(await _market.messages(widget.chat.id));
    } on Exception {
      // The live connection tries again and calls this once more.
    }
  }

  Future<void> _loadOlder() async {
    if (!_hasOlder || _isLoadingOlder) return;
    _isLoadingOlder = true;
    try {
      final older = await _market.messages(widget.chat.id, before: _messages.last.createdAt);
      _hasOlder = older.length == 50;
      _add(older);
    } catch (error) {
      if (mounted) showNote(context, messageFor(error));
    } finally {
      _isLoadingOlder = false;
    }
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    await _market.sendMessage(widget.chat.id, body);
    _text.clear();
    // The live connection usually brings it first; this covers a slow one.
    await _catchUp();
    _focus.requestFocus();
  }

  Future<void> _block(Profile other) async {
    final isSure = await confirm(
      context,
      title: tr('Block {0}?', [other.fullName]),
      text: tr('You will not be able to chat or make offers to each other. They are not told.'),
      yes: tr('Block'),
    );
    if (!isSure || !mounted) return;
    await _market.block(_me, other.id);
    if (mounted) showNote(context, tr('{0} is blocked', [other.fullName]));
  }

  @override
  Widget build(BuildContext context) {
    final other = widget.chat.other(_me);
    final listing = widget.chat.listing;
    final colors = Theme.of(context).colorScheme;

    return AppPage(
      title: other.fullName,
      actions: [
        PopupMenuButton<Future<void> Function()>(
          tooltip: tr('More'),
          onSelected: (choice) => attempt(context, choice),
          itemBuilder: (_) => [
            PopupMenuItem(value: () => context.push('/member/${other.id}'), child: Text(tr('Open their page'))),
            PopupMenuItem(
              value: () => showReportSheet(context, about: 'conversation', id: widget.chat.id, what: tr('this chat')),
              child: Text(tr('Report')),
            ),
            PopupMenuItem(value: () => _block(other), child: Text(tr('Block'))),
          ],
        ),
      ],
      child: Column(
        children: [
          Material(
            color: colors.surfaceContainerLowest,
            child: ListTile(
              title: Text(
                listing?.title ?? tr('Item no longer available'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: listing == null
                  ? null
                  : ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: PriceText(listing.price)),
              onTap: listing == null ? null : () => context.push('/listing/${listing.id}'),
            ),
          ),
          Expanded(
            child: _messages.isEmpty
                ? EmptyNote(
                    icon: Icons.waving_hand_outlined,
                    title: tr('Say hello'),
                    text: tr('Ask about the item, or agree on when to meet on campus.'),
                  )
                : ListView.builder(
                    controller: _scroll,
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (_, index) => _Bubble(
                      message: _messages[index],
                      before: index + 1 < _messages.length ? _messages[index + 1] : null,
                      isMine: _messages[index].senderId == _me,
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: CallbackShortcuts(
                    // Enter sends on a computer; Shift and Enter starts a new line.
                    bindings: {const SingleActivator(LogicalKeyboardKey.enter): () => attempt(context, _send)},
                    child: TextField(
                      controller: _text,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 5,
                      inputFormatters: [LengthLimitingTextInputFormatter(2000)],
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(hintText: tr('Write a message')),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ActionButton(label: tr('Send'), onPressed: _send),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.before, required this.isMine});
  final Message message;
  final Message? before;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final day = shortDate(message.createdAt);
    final isNewDay = before == null || shortDate(before!.createdAt) != day;
    final (back, front) = isMine ? (colors.primary, colors.onPrimary) : (colors.surfaceContainer, colors.onSurface);
    return Column(
      crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (isNewDay)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(day, style: TextStyle(color: colors.onSurfaceVariant)),
            ),
          ),
        MergeSemantics(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 460),
            margin: EdgeInsets.only(bottom: 8, left: isMine ? 48 : 0, right: isMine ? 0 : 48),
            padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
            decoration: BoxDecoration(
              color: back,
              borderRadius: BorderRadius.circular(14).copyWith(
                bottomRight: isMine ? const Radius.circular(3) : null,
                bottomLeft: isMine ? null : const Radius.circular(3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  message.body,
                  semanticsLabel: isMine ? tr('You: {0}', [message.body]) : tr('They: {0}', [message.body]),
                  style: TextStyle(color: front),
                ),
                Text(clock(message.createdAt), style: TextStyle(color: front, fontSize: 12)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

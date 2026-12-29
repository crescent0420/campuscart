import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = Scope.of(context);
    final inbox = scope.inbox;
    final me = scope.session.id;
    final chats = inbox.conversations;

    return AppPage(
      title: tr('Chats'),
      hasWayBack: false,
      child: me == null || (chats == null && inbox.error == null)
          ? const Waiting()
          : chats == null
          ? ErrorNote(error: inbox.error!, onRetry: inbox.refresh)
          : chats.isEmpty
          ? EmptyNote(
              icon: Icons.chat_bubble_outline,
              title: tr('No chats yet'),
              text: tr('Open an item and write to the seller. Buyers who write to you appear here too.'),
            )
          : RefreshIndicator(
              onRefresh: inbox.refresh,
              child: ListView.separated(
                itemCount: chats.length,
                separatorBuilder: (_, _) => const Divider(indent: 76),
                itemBuilder: (_, index) => _ChatLine(chat: chats[index], me: me),
              ),
            ),
    );
  }
}

class _ChatLine extends StatelessWidget {
  const _ChatLine({required this.chat, required this.me});
  final Conversation chat;
  final String me;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final other = chat.other(me);
    final isUnread = chat.isUnread(me);
    return MergeSemantics(
      child: InkWell(
        onTap: () => context.push('/chats/${chat.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Face(other),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      other.fullName,
                      style: TextStyle(fontSize: 16, fontWeight: isUnread ? FontWeight.w800 : FontWeight.w600),
                    ),
                    Text(
                      chat.listing?.title ?? tr('Item no longer available'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                    Text(
                      chat.lastMessage ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isUnread ? colors.onSurface : colors.onSurfaceVariant,
                        fontWeight: isUnread ? FontWeight.w700 : null,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Long dates and large text take a second line, never the whole width.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      ago(chat.lastMessageAt!),
                      textAlign: TextAlign.end,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                    if (isUnread)
                      Padding(padding: EdgeInsets.only(top: 6), child: StatusLabel(tr('Unread'), isGood: true)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

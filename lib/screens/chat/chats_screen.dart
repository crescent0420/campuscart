import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';

class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = Scope.of(context);
    final inbox = scope.inbox;
    final me = scope.session.id;
    final chats = inbox.conversations;

    return AppPage(
      title: 'Chats',
      hasWayBack: false,
      child: me == null || (chats == null && inbox.error == null)
          ? const Waiting()
          : chats == null
          ? ErrorNote(error: inbox.error!, onRetry: inbox.refresh)
          : chats.isEmpty
          ? const EmptyNote(
              icon: Icons.chat_bubble_outline,
              title: 'No chats yet',
              text: 'Open an item and write to the seller. Buyers who write to you appear here too.',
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
    return ListTile(
      leading: Face(other),
      title: Text(other.fullName, style: TextStyle(fontWeight: isUnread ? FontWeight.w800 : FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(chat.listing?.title ?? 'Item no longer available', maxLines: 1, overflow: TextOverflow.ellipsis),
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
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(ago(chat.lastMessageAt!), style: TextStyle(color: colors.onSurfaceVariant)),
          if (isUnread) const Padding(padding: EdgeInsets.only(top: 6), child: StatusLabel('New', isGood: true)),
        ],
      ),
      onTap: () => context.push('/chats/${chat.id}'),
    );
  }
}

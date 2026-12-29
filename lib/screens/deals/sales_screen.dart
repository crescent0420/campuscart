import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/messages.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/report_sheet.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

/// Sales and purchases: the handover, the confirmation and the ratings.
class SalesScreen extends StatelessWidget {
  const SalesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final Scope(:market, :session) = Scope.read(context);
    return AppPage(
      title: tr('Sales and purchases'),
      child: Loader(
        load: () => market.mySales(session.id!),
        builder: (context, sales, reload) => sales.isEmpty
            ? EmptyNote(
                icon: Icons.handshake_outlined,
                title: tr('No sales or purchases yet'),
                text: tr('They appear here as soon as a seller accepts an offer.'),
              )
            : RefreshIndicator(
                onRefresh: reload,
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: sales.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, index) => _SaleBlock(sale: sales[index], me: session.id!, reload: reload),
                ),
              ),
      ),
    );
  }
}

class _SaleBlock extends StatelessWidget {
  const _SaleBlock({required this.sale, required this.me, required this.reload});
  final Sale sale;
  final String me;
  final Future<void> Function() reload;

  bool get _amSeller => sale.seller.id == me;
  Profile get _other => _amSeller ? sale.buyer : sale.seller;

  String get _state {
    final name = _other.fullName;
    if (sale.isCompleted) return tr('Complete since {0}', [shortDate(sale.completedAt!)]);
    if (!sale.isReserved) return tr('Cancelled: {0}', [sale.cancelReason ?? '']);
    if (sale.handedOverAt == null) {
      final place = sale.listing?.meetingPlace ?? '';
      return _amSeller
          ? tr('Reserved for {0}. Meet, then mark it as handed over.', [name])
          : place.isEmpty
          ? tr('Reserved for you. Meet {0}.', [name])
          : tr('Reserved for you. Meet {0} at: {1}.', [name, place]);
    }
    return _amSeller
        ? tr('Handed over. Waiting for {0} to confirm. It completes by itself after 3 days.', [name])
        : tr('{0} says you have it. Confirm, or report a problem within 3 days.', [name]);
  }

  @override
  Widget build(BuildContext context) {
    final market = Scope.read(context).market;
    Future<void> then(Future<void> action, String note) async {
      await action;
      if (context.mounted) showNote(context, note);
      await reload();
    }

    final report = ActionButton(
      label: tr('Report a problem'),
      style: ActionStyle.text,
      onPressed: () => showReportSheet(context, about: 'sale', id: sale.id, what: tr('this sale')),
    );
    final cancel = ActionButton(
      label: _amSeller ? tr('Cancel sale') : tr('Cancel purchase'),
      style: ActionStyle.text,
      onPressed: () async {
        final reason = await askReason(
          context,
          title: _amSeller ? tr('Cancel this sale?') : tr('Cancel this purchase?'),
          text: tr('The item goes back on sale. {0} sees your reason.', [_other.fullName]),
          yes: tr('Cancel it'),
        );
        if (reason != null) await then(market.cancelSale(sale.id, reason), tr('Cancelled'));
      },
    );

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListingLine(
            listing: sale.listing,
            price: sale.price,
            below: Text(
              _amSeller ? tr('You sell to {0}', [_other.fullName]) : tr('You buy from {0}', [_other.fullName]),
            ),
          ),
          const SizedBox(height: 12),
          Text(_state, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (sale.isReserved && _amSeller && sale.handedOverAt == null)
                ActionButton(
                  label: tr('I handed it over'),
                  onPressed: () => then(market.markHandedOver(sale.id), tr('{0} can now confirm', [_other.fullName])),
                ),
              if (sale.isReserved && !_amSeller)
                ActionButton(
                  label: tr('I received it'),
                  onPressed: () async {
                    final isSure = await confirm(
                      context,
                      title: tr('You have the item?'),
                      text: tr('This completes the purchase. Confirm only when you have checked the item.'),
                      yes: tr('I received it'),
                    );
                    if (isSure) {
                      await then(
                        market.confirmReceived(sale.id),
                        tr('Purchase complete. You can now rate the seller.'),
                      );
                    }
                  },
                ),
              if (sale.canRate(me))
                ActionButton(
                  label: tr('Rate {0}', [_other.fullName]),
                  icon: Icons.star_outline_rounded,
                  onPressed: () async {
                    final isRated = await showDialog<bool>(
                      context: context,
                      builder: (_) => _RateDialog(sale: sale, other: _other),
                    );
                    if (isRated == true) await reload();
                  },
                ),
              if (sale.ratings[me] case final stars?)
                Row(mainAxisSize: MainAxisSize.min, children: [Text('${tr('You gave')} '), Stars(stars)]),
              if (sale.isReserved)
                ActionButton(
                  label: tr('Chat'),
                  icon: Icons.chat_bubble_outline,
                  style: ActionStyle.outlined,
                  onPressed: () async {
                    final id = await market.openSaleConversation(sale.id);
                    if (context.mounted) context.push('/chats/$id');
                  },
                ),
              if (sale.isReserved && sale.handedOverAt == null) cancel,
              if (sale.status != 'cancelled') report,
            ],
          ),
        ],
      ),
    );
  }
}

class _RateDialog extends StatefulWidget {
  const _RateDialog({required this.sale, required this.other});
  final Sale sale;
  final Profile other;

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  final _comment = TextEditingController();
  int _stars = 0;
  String? _problem;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr('Rate {0}', [widget.other.fullName])),
    scrollable: true,
    content: SizedBox(
      width: 380,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var star = 1; star <= 5; star++)
                IconButton(
                  tooltip: count(star, '{0} star', '{0} stars'),
                  isSelected: star <= _stars,
                  icon: Icon(star <= _stars ? Icons.star_rounded : Icons.star_outline_rounded, size: 32),
                  onPressed: () => setState(() {
                    _stars = star;
                    _problem = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _comment,
            maxLength: 500,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(labelText: tr('Comment (optional)')),
          ),
          Text(tr('Everyone can see your rating. You cannot change it later.')),
          if (_problem != null) ...[
            const SizedBox(height: 12),
            Notice(text: _problem!, icon: Icons.error_outline, isBad: true),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Go back'))),
      ActionButton(
        label: tr('Send rating'),
        onPressed: () async {
          if (_stars == 0) {
            setState(() => _problem = tr('Choose 1 to 5 stars.'));
            return;
          }
          try {
            await Scope.read(context).market.rate(widget.sale.id, _stars, _comment.text.trim());
            if (context.mounted) Navigator.pop(context, true);
          } catch (error) {
            if (mounted) setState(() => _problem = messageFor(error));
          }
        },
      ),
    ],
  );
}

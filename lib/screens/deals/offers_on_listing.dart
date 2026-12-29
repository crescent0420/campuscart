import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

/// The offers a seller received on one item, the highest open one first.
class OffersOnListing extends StatelessWidget {
  const OffersOnListing({super.key, required this.listing, required this.offers, required this.reload});
  final Listing listing;
  final List<Offer> offers;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final open = offers.where((offer) => offer.isOpen).toList()..sort((a, b) => b.amount.compareTo(a.amount));
    final closed = offers.where((offer) => !offer.isOpen).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(tr('Offers')),
        const SizedBox(height: 10),
        if (open.isEmpty && listing.isOnSale)
          Text(tr('No open offers.'), style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        for (final offer in open)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _OpenOffer(offer: offer, reload: reload),
          ),
        for (final offer in closed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              tr('{0} offered {1}: {2}', [offer.buyer!.fullName, money(offer.amount), tr(offer.status)]),
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

class _OpenOffer extends StatelessWidget {
  const _OpenOffer({required this.offer, required this.reload});
  final Offer offer;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final market = Scope.read(context).market;
    final buyer = offer.buyer!;
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MemberLine(buyer),
          Row(
            children: [
              PriceText(offer.amount),
              const SizedBox(width: 10),
              Flexible(child: Text(tr('{0} left', [timeLeft(offer.expiresAt)]))),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ActionButton(
                label: tr('Accept'),
                onPressed: () async {
                  final isSure = await confirm(
                    context,
                    title: tr('Sell to {0} for {1}?', [buyer.fullName, money(offer.amount)]),
                    text: tr('The item is reserved for them and the other offers are declined.'),
                    yes: tr('Accept offer'),
                  );
                  if (!isSure) return;
                  await market.acceptOffer(offer.id);
                  if (context.mounted) {
                    showNote(context, tr('Reserved for {0}. Agree on a time in the chat.', [buyer.fullName]));
                  }
                  await reload();
                },
              ),
              ActionButton(
                label: tr('Decline'),
                style: ActionStyle.outlined,
                onPressed: () async {
                  await market.declineOffer(offer.id);
                  await reload();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

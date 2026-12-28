import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';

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
        Heading('Offers'),
        const SizedBox(height: 10),
        if (open.isEmpty && listing.isOnSale)
          Text('No open offers.', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        for (final offer in open)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _OpenOffer(offer: offer, reload: reload),
          ),
        for (final offer in closed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              '${offer.buyer!.fullName} offered ${money(offer.amount)}: ${offer.status}',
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
      isQuiet: true,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MemberLine(buyer),
          Row(
            children: [
              PriceText(offer.amount),
              const SizedBox(width: 10),
              Flexible(child: Text('${timeLeft(offer.expiresAt)} left')),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ActionButton(
                label: 'Accept',
                onPressed: () async {
                  final isSure = await confirm(
                    context,
                    title: 'Sell to ${buyer.fullName} for ${money(offer.amount)}?',
                    text: 'The item is reserved for them and the other offers are declined.',
                    yes: 'Accept offer',
                  );
                  if (!isSure) return;
                  await market.acceptOffer(offer.id);
                  if (context.mounted) {
                    showNote(context, 'Reserved for ${buyer.fullName}. Agree on a time in the chat.');
                  }
                  await reload();
                },
              ),
              ActionButton(
                label: 'Decline',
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

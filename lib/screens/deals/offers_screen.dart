import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';

/// The offers this member made as a buyer.
class OffersScreen extends StatelessWidget {
  const OffersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final Scope(:market, :session) = Scope.read(context);
    return AppPage(
      title: 'My offers',
      child: Loader(
        load: () => market.myOffers(session.id!),
        builder: (context, offers, reload) => offers.isEmpty
            ? EmptyNote(
                icon: Icons.local_offer_outlined,
                title: 'You made no offers yet',
                text: 'Open an item and offer the price, less, or more.',
                action: FilledButton(onPressed: () => context.go('/'), child: const Text('Browse items')),
              )
            : RefreshIndicator(
                onRefresh: reload,
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: offers.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final offer = offers[index];
                    return Panel(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ListingLine(
                            listing: offer.listing,
                            price: offer.amount,
                            below: Text(switch (offer.status) {
                              'open' => 'Waiting for the seller, ${timeLeft(offer.expiresAt)} left',
                              'accepted' => 'Accepted',
                              'declined' => 'Declined',
                              'withdrawn' => 'Withdrawn',
                              _ => 'Expired without an answer',
                            }),
                          ),
                          if (offer.isOpen)
                            ActionButton(
                              label: 'Withdraw offer',
                              style: ActionStyle.text,
                              onPressed: () async {
                                await market.withdrawOffer(offer.id);
                                await reload();
                              },
                            ),
                          if (offer.status == 'accepted')
                            TextButton(
                              onPressed: () => context.push('/me/sales'),
                              child: const Text('Open the purchase'),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

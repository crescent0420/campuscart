import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';

/// The seller's items, grouped so that what needs an answer comes first.
class MyListingsScreen extends StatelessWidget {
  const MyListingsScreen({super.key});

  static const _groups = [
    ListingStatus.reserved,
    ListingStatus.onSale,
    ListingStatus.expired,
    ListingStatus.hidden,
    ListingStatus.sold,
    ListingStatus.removed,
  ];

  @override
  Widget build(BuildContext context) {
    final Scope(:market, :session) = Scope.read(context);
    return AppPage(
      title: 'My listings',
      child: Loader(
        load: () => market.myListings(session.id!),
        builder: (context, listings, reload) {
          if (listings.isEmpty) {
            return EmptyNote(
              icon: Icons.sell_outlined,
              title: 'You sell nothing yet',
              text: 'It takes a photo, a price and a meeting place.',
              action: FilledButton(onPressed: () => context.push('/sell'), child: const Text('Sell something')),
            );
          }
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              children: [
                for (final status in _groups)
                  if (listings.where((item) => item.shownStatus == status).toList() case final group
                      when group.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 16, bottom: 10),
                      child: Text('${status.label} (${group.length})', style: Theme.of(context).textTheme.titleMedium),
                    ),
                    for (final item in group)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Panel(
                          padding: const EdgeInsets.all(12),
                          child: ListingLine(
                            listing: item,
                            below: item.openOffers > 0
                                ? StatusLabel('${count(item.openOffers, 'offer')} to answer', isGood: true)
                                : status == ListingStatus.onSale
                                ? Text('${timeLeft(item.expiresAt!)} left')
                                : null,
                          ),
                        ),
                      ),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }
}

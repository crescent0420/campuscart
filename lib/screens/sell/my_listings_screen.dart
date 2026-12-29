import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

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
      title: tr('My listings'),
      child: Loader(
        load: () => market.myListings(session.id!),
        builder: (context, listings, reload) {
          if (listings.isEmpty) {
            return EmptyNote(
              icon: Icons.sell_outlined,
              title: tr('You sell nothing yet'),
              text: tr('It takes a photo, a price and a meeting place.'),
              action: FilledButton(onPressed: () => context.push('/sell'), child: Text(tr('Sell something'))),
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
                      child: Text(
                        tr('{0} ({1})', [status.label, group.length]),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    for (final item in group)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Panel(
                          padding: const EdgeInsets.all(12),
                          child: ListingLine(
                            listing: item,
                            below: item.openOffers > 0
                                ? StatusLabel(
                                    count(item.openOffers, '{0} offer to answer', '{0} offers to answer'),
                                    isGood: true,
                                  )
                                : status == ListingStatus.onSale
                                ? Text(tr('{0} left', [timeLeft(item.expiresAt!)]))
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

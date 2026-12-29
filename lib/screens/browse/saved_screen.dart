import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

class SavedScreen extends StatelessWidget {
  const SavedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = Scope.of(context);
    return AppPage(
      title: tr('Saved'),
      hasWayBack: false,
      // The tab keeps its state, so load again each time it is opened.
      child: Loader(
        key: ValueKey('${scope.session.id} ${VisibleTab.of(context)}'),
        load: scope.market.saved,
        builder: (context, saved, reload) => saved.isEmpty
            ? EmptyNote(
                icon: Icons.bookmark_outline,
                title: tr('Nothing saved yet'),
                text: tr('Tap the bookmark on an item to keep it here on all your devices.'),
                action: FilledButton(onPressed: () => context.go('/'), child: Text(tr('Browse items'))),
              )
            : RefreshIndicator(
                onRefresh: reload,
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: saved.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final (id, listing) = saved[index];
                    return Panel(
                      padding: const EdgeInsets.all(12),
                      child: ListingLine(
                        listing: listing,
                        below: listing == null || listing.isOnSale ? null : StatusLabel(listing.shownStatus.label),
                        trailing: IconButton(
                          tooltip: tr('Remove from saved'),
                          icon: const Icon(Icons.bookmark_remove_outlined),
                          onPressed: () => attempt(context, () async {
                            await scope.market.unsave(id);
                            await reload();
                          }),
                        ),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/report_sheet.dart';
import '../../widgets/scope.dart';
import '../deals/offer_dialog.dart';
import '../deals/offers_on_listing.dart';

typedef _Page = ({Listing? listing, bool isSaved, bool isMyPurchase, List<Offer> offers});

/// One item. The seller, a buyer and an admin each see their own buttons.
class ListingScreen extends StatelessWidget {
  const ListingScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final scope = Scope.of(context);
    final market = scope.market;
    final me = scope.session.id;

    Future<_Page> load() async {
      final listing = await market.listing(id);
      if (listing == null || me == null) {
        return (listing: listing, isSaved: false, isMyPurchase: false, offers: const <Offer>[]);
      }
      final (isSaved, isMyPurchase, offers) = await (
        market.isSaved(id),
        market.isBuyerOf(id, me),
        listing.sellerId == me ? market.offersOn(id) : market.myOffers(me, listingId: id),
      ).wait;
      return (listing: listing, isSaved: isSaved, isMyPurchase: isMyPurchase, offers: offers);
    }

    return Loader<_Page>(
      // Signing in changes what this page shows, so load it again.
      key: ValueKey('$id $me'),
      load: load,
      builder: (context, page, reload) {
        final listing = page.listing;
        if (listing == null) {
          return AppPage(
            title: 'Item',
            child: EmptyNote(
              icon: Icons.sell_outlined,
              title: 'This item is not here any more',
              text: 'It may be sold, hidden or expired.',
              action: FilledButton(onPressed: () => context.go('/'), child: const Text('Browse items')),
            ),
          );
        }
        return _ListingPage(page: page, listing: listing, reload: reload);
      },
    );
  }
}

/// The photo stands next to the words. On phones it is above them, and the
/// buttons for buyers are in the footer.
bool _isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 760;

/// The item is for sale and this member has no open offer on it yet.
bool _canOffer(_Page page) => page.listing!.isOnSale && !page.offers.any((offer) => offer.isOpen);

class _ListingPage extends StatelessWidget {
  const _ListingPage({required this.page, required this.listing, required this.reload});
  final _Page page;
  final Listing listing;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final scope = Scope.of(context);
    final market = scope.market;
    final session = scope.session;
    final isMine = listing.sellerId == session.id;

    // Its own container, so a screen reader reads it line by line. Next to the
    // photo, it would otherwise read the price after the description.
    final details = Semantics(
      container: true,
      explicitChildNodes: true,
      child: _Details(page: page, listing: listing, reload: reload),
    );
    final isWide = _isWide(context);
    final photos = _Photos(listing: listing, isFullWidth: !isWide);

    return AppPage(
      title: '',
      name: listing.title,
      width: 1080,
      isOverPhoto: !isWide,
      footer: isWide || isMine || !_canOffer(page)
          ? null
          : _Footer(
              child: _BuyerButtons(listing: listing, reload: reload),
            ),
      actions: [
        if (!isMine)
          IconButton(
            tooltip: page.isSaved ? 'Remove from saved' : 'Save this item',
            icon: Icon(page.isSaved ? Icons.bookmark : Icons.bookmark_outline),
            onPressed: () => withSignIn(context, () async {
              page.isSaved ? await market.unsave(listing.id) : await market.save(session.id!, listing.id);
              await reload();
            }),
          ),
        PopupMenuButton<VoidCallback>(
          tooltip: 'More',
          onSelected: (choice) => choice(),
          itemBuilder: (_) => [
            if (!isMine)
              PopupMenuItem(
                value: () => withSignIn(
                  context,
                  () => showReportSheet(context, about: 'listing', id: listing.id, what: 'this listing'),
                ),
                child: const Text('Report this listing'),
              ),
            if ((session.account?.isAdmin ?? false) &&
                !{ListingStatus.sold, ListingStatus.removed}.contains(listing.status))
              PopupMenuItem(value: () => _remove(context), child: const Text('Remove as admin')),
            if (isMine) PopupMenuItem(value: reload, child: const Text('Refresh')),
          ],
        ),
      ],
      child: RefreshIndicator(
        onRefresh: reload,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: isWide
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: photos),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 5,
                        child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 0, 0), child: details),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    photos,
                    Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 32), child: details),
                  ],
                ),
        ),
      ),
    );
  }

  Future<void> _remove(BuildContext context) async {
    final market = Scope.read(context).market;
    final reason = await askReason(
      context,
      title: 'Remove this listing?',
      text: 'It disappears for everyone and cannot come back. A reserved sale is cancelled.',
      yes: 'Remove listing',
    );
    if (reason == null || !context.mounted) return;
    await attempt(context, () async {
      await market.removeListing(listing.id, reason);
      await reload();
    });
  }
}

class _Photos extends StatefulWidget {
  const _Photos({required this.listing, required this.isFullWidth});
  final Listing listing;
  final bool isFullWidth;

  @override
  State<_Photos> createState() => _PhotosState();
}

class _PhotosState extends State<_Photos> {
  int _shown = 0;

  @override
  Widget build(BuildContext context) {
    final paths = widget.listing.photoPaths;
    final shown = paths.isEmpty ? null : paths[_shown.clamp(0, paths.length - 1)];
    final colors = Theme.of(context).colorScheme;
    void move(int step) => setState(() => _shown = (_shown + step) % paths.length);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onHorizontalDragEnd: paths.length < 2
              ? null
              : (drag) {
                  if ((drag.primaryVelocity ?? 0) != 0) move(drag.primaryVelocity! < 0 ? 1 : -1);
                },
          child: AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.isFullWidth ? 0 : 4),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(
                      color: colors.surfaceContainerHighest,
                      child: Photo(
                        shown,
                        key: ValueKey(shown),
                        fit: BoxFit.contain,
                        label: 'Photo ${_shown + 1} of ${paths.length}: ${widget.listing.title}',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (paths.length > 1) ...[
          const SizedBox(height: 12),
          Padding(
            padding: EdgeInsets.only(left: widget.isFullWidth ? 18 : 0),
            child: Row(
              children: [
                for (final (index, path) in paths.indexed)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Semantics(
                      button: true,
                      selected: index == _shown,
                      label: 'Show photo ${index + 1}',
                      child: InkWell(
                        onTap: () => setState(() => _shown = index),
                        child: Container(
                          width: 56,
                          height: 56,
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(width: 2, color: index == _shown ? colors.primary : Colors.transparent),
                          ),
                          child: ClipRRect(borderRadius: BorderRadius.circular(4), child: Photo(path)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.page, required this.listing, required this.reload});
  final _Page page;
  final Listing listing;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scope = Scope.of(context);
    final isMine = listing.sellerId == scope.session.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 6,
            children: [
              Heading(listing.title, style: theme.textTheme.headlineLarge),
              PriceText(listing.price, isLarge: true),
            ],
          ),
        ),
        const SizedBox(height: 10),
        KindLabel(listing.condition),
        if (listing.priceChanges.isNotEmpty) ...[const SizedBox(height: 10), _PriceHistory(listing.priceChanges)],
        if (isMine) ...[
          const SizedBox(height: 20),
          _SellerPart(listing: listing, offers: page.offers, reload: reload),
        ] else if (_isWide(context) || !_canOffer(page)) ...[
          const SizedBox(height: 20),
          _BuyerPart(listing: listing, isMyPurchase: page.isMyPurchase, offers: page.offers, reload: reload),
        ],
        const SizedBox(height: 24),
        Text(listing.description, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 20),
        Column(
          children: [
            _Fact('Condition', listing.condition.fullLabel),
            _Fact('Known faults', listing.faults.isEmpty ? 'None mentioned' : listing.faults),
            _Fact('Category', listing.categoryName),
            _Fact('Campus', listing.campusName),
            _Fact('Meeting place', listing.meetingPlace),
            _Fact('Posted', ago(listing.createdAt!)),
          ],
        ),
        if (!isMine && listing.seller != null) ...[
          const SizedBox(height: 16),
          MemberLine(listing.seller!),
          const SizedBox(height: 16),
          const Notice(
            icon: Icons.handshake_outlined,
            text: 'Meet in a public place on campus. Check the item before you pay.',
          ),
        ],
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.name, this.value);
  final String name;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(name, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    ),
  );
}

/// Rule B4: every price change is shown.
class _PriceHistory extends StatelessWidget {
  const _PriceHistory(this.changes);
  final List<PriceChange> changes;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final change in changes.reversed.take(3))
          MergeSemantics(
            child: Row(
              children: [
                Icon(
                  change.newPrice < change.oldPrice ? Icons.south_east : Icons.north_east,
                  size: 16,
                  color: muted.color,
                  semanticLabel: change.newPrice < change.oldPrice ? 'Went down' : 'Went up',
                ),
                const SizedBox(width: 6),
                Flexible(child: Text('Was ${money(change.oldPrice)} until ${shortDate(change.at)}', style: muted)),
              ],
            ),
          ),
        if (changes.length > 3) Text('${changes.length} price changes in total', style: muted),
      ],
    );
  }
}

class _BuyerPart extends StatelessWidget {
  const _BuyerPart({required this.listing, required this.isMyPurchase, required this.offers, required this.reload});
  final Listing listing;
  final bool isMyPurchase;
  final List<Offer> offers;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final scope = Scope.of(context);
    final market = scope.market;
    final open = offers.where((offer) => offer.isOpen).firstOrNull;

    if (!listing.isOnSale) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Notice(
            text: isMyPurchase
                ? (listing.status == ListingStatus.sold
                      ? 'You bought this item.'
                      : 'The seller accepted your offer. Follow the handover under Sales and purchases.')
                : 'This item is ${listing.shownStatus.label.toLowerCase()}.',
          ),
          if (isMyPurchase) ...[
            const SizedBox(height: 12),
            FilledButton(onPressed: () => context.push('/me/sales'), child: const Text('Open the purchase')),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (open != null) ...[
          Notice(
            icon: Icons.local_offer_outlined,
            text: 'You offered ${money(open.amount)}. The seller has ${timeLeft(open.expiresAt)} to answer.',
          ),
          const SizedBox(height: 12),
          ActionButton(
            label: 'Withdraw offer',
            style: ActionStyle.outlined,
            onPressed: () async {
              await market.withdrawOffer(open.id);
              if (context.mounted) showNote(context, 'Offer withdrawn');
              await reload();
            },
          ),
          const SizedBox(height: 10),
          _ChatButton(listing),
        ] else
          _BuyerButtons(listing: listing, reload: reload),
      ],
    );
  }
}

/// "Make an offer" and "Chat". On phones they stay at the bottom of the screen.
class _BuyerButtons extends StatelessWidget {
  const _BuyerButtons({required this.listing, required this.reload});
  final Listing listing;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final offer = ActionButton(
      label: 'Make an offer',
      onPressed: () => withSignIn(context, () async {
        final amount = await askAmount(context, listing.price);
        if (amount == null || !context.mounted) return;
        await Scope.read(context).market.makeOffer(listing.id, amount);
        if (context.mounted) showNote(context, 'Offer sent. The seller has 48 hours to answer.');
        await reload();
      }),
    );
    // Large letters need the whole width for each button.
    if (MediaQuery.textScalerOf(context).scale(10) > 13) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [offer, const SizedBox(height: 10), _ChatButton(listing)],
      );
    }
    return Row(
      children: [
        Expanded(child: offer),
        const SizedBox(width: 10),
        Expanded(child: _ChatButton(listing)),
      ],
    );
  }
}

class _ChatButton extends StatelessWidget {
  const _ChatButton(this.listing);
  final Listing listing;

  @override
  Widget build(BuildContext context) => ActionButton(
    label: 'Chat with the seller',
    style: ActionStyle.outlined,
    onPressed: () => withSignIn(context, () async {
      final id = await Scope.read(context).market.openConversation(listing.id);
      if (context.mounted) context.push('/chats/$id');
    }),
  );
}

class _Footer extends StatelessWidget {
  const _Footer({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: SafeArea(
      top: false,
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: child),
    ),
  );
}

class _SellerPart extends StatelessWidget {
  const _SellerPart({required this.listing, required this.offers, required this.reload});
  final Listing listing;
  final List<Offer> offers;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final market = Scope.read(context).market;
    final status = listing.shownStatus;

    Future<void> relist() async {
      await market.relist(listing.id);
      if (context.mounted) showNote(context, 'Your item is on sale again');
      await reload();
    }

    Future<void> hide() async {
      final isSure = await confirm(
        context,
        title: 'Hide this item?',
        text: 'Buyers will not see it, and open offers are declined. You can show it again at any time.',
        yes: 'Hide item',
      );
      if (!isSure) return;
      await market.hide(listing.id);
      await reload();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Notice(
          text: switch (status) {
            ListingStatus.onSale => 'This is your listing. It stays on sale for ${timeLeft(listing.expiresAt!)}.',
            ListingStatus.reserved => 'Reserved. Follow the handover under Sales and purchases.',
            ListingStatus.sold => 'Sold.',
            ListingStatus.hidden => 'Hidden. Only you can see it.',
            ListingStatus.expired => 'The 60 days are over, so buyers no longer see it.',
            ListingStatus.removed => 'An admin removed this listing.',
          },
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (status == ListingStatus.reserved || status == ListingStatus.sold)
              FilledButton(onPressed: () => context.push('/me/sales'), child: const Text('Open the sale')),
            if (status == ListingStatus.hidden)
              ActionButton(label: 'Show it again', icon: Icons.visibility_outlined, onPressed: relist),
            if (status == ListingStatus.expired && listing.status == ListingStatus.expired)
              ActionButton(label: 'Renew for 60 days', icon: Icons.refresh, onPressed: relist),
            if ({ListingStatus.onSale, ListingStatus.hidden, ListingStatus.expired}.contains(status))
              OutlinedButton.icon(
                onPressed: () => context.push('/listing/${listing.id}/edit'),
                icon: const Icon(Icons.edit_outlined, size: 20),
                label: const Text('Edit'),
              ),
            if (status == ListingStatus.onSale)
              ActionButton(
                label: 'Hide',
                icon: Icons.visibility_off_outlined,
                style: ActionStyle.outlined,
                onPressed: hide,
              ),
          ],
        ),
        if (offers.isNotEmpty || status == ListingStatus.onSale) ...[
          const SizedBox(height: 24),
          OffersOnListing(listing: listing, offers: offers, reload: reload),
        ],
      ],
    );
  }
}

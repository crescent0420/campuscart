import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/market.dart';
import '../data/models.dart';
import 'common.dart';
import 'scope.dart';

class PriceText extends StatelessWidget {
  const PriceText(this.price, {super.key, this.isLarge = false});
  final int price;
  final bool isLarge;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      money(price),
      style: TextStyle(
        color: Theme.of(context).colorScheme.primary,
        fontSize: isLarge ? 28 : 18,
        height: 1.3,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
      ),
    ),
  );
}

/// Says "New" or "Used". Every item in the app carries it.
class KindLabel extends StatelessWidget {
  const KindLabel(this.condition, {super.key});
  final Condition condition;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: condition.isUsed ? Colors.white : Shades.leaf,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: condition.isUsed ? const Color(0xFFC9CBE0) : Shades.leaf),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      child: Text(
        condition.kind,
        style: TextStyle(
          color: condition.isUsed ? Shades.ink : Colors.white,
          fontSize: 13,
          height: 1.35,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// A photo from storage, with a quiet box while it loads or when it is gone.
class Photo extends StatelessWidget {
  const Photo(this.path, {super.key, this.label, this.bucket = Bucket.listings, this.fit = BoxFit.cover});
  final String? path;
  final String? label;
  final Bucket bucket;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget box(IconData icon) => ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(child: Icon(icon, color: colors.onSurfaceVariant)),
    );
    if (path == null) return box(Icons.image_outlined);
    return Image.network(
      Scope.read(context).market.photoUrl(path!, bucket: bucket),
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      semanticLabel: label,
      excludeFromSemantics: label == null,
      loadingBuilder: (_, child, progress) =>
          progress == null ? child : ColoredBox(color: colors.surfaceContainerHighest),
      errorBuilder: (_, _, _) => box(Icons.broken_image_outlined),
    );
  }
}

/// One item on the browse page: a white card with the photo, "New" or "Used",
/// the title and the price. With [onSave] it also has a bookmark.
class ListingTile extends StatelessWidget {
  const ListingTile(this.listing, {super.key, this.isSaved = false, this.onSave});
  final Listing listing;
  final bool isSaved;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final condition = listing.condition;
    final card = MergeSemantics(
      child: InkWell(
        onTap: () => context.push('/listing/${listing.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: Photo(listing.photoPaths.firstOrNull)),
                  Positioned(top: 10, left: 10, child: KindLabel(condition)),
                  if (listing.shownStatus != ListingStatus.onSale)
                    Positioned(bottom: 10, left: 10, child: StatusLabel(listing.shownStatus.label)),
                ],
              ),
            ),
            Padding(
              padding: _ListingGrid.wordsPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(listing.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
                  PriceText(listing.price),
                  Text(
                    condition.isUsed ? '${condition.label}, ${listing.campusName}' : listing.campusName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Material(
      color: colors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: onSave == null
          ? card
          : Stack(
              children: [
                Positioned.fill(child: card),
                Positioned(
                  top: 2,
                  right: 2,
                  child: IconButton(
                    tooltip: isSaved ? 'Remove ${listing.title} from saved' : 'Save ${listing.title}',
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(36),
                      minimumSize: const Size.square(36),
                      padding: EdgeInsets.zero,
                      tapTargetSize: MaterialTapTargetSize.padded,
                      backgroundColor: colors.surfaceContainerLowest,
                      foregroundColor: colors.primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: Icon(isSaved ? Icons.bookmark : Icons.bookmark_outline, size: 20),
                    onPressed: onSave,
                  ),
                ),
              ],
            ),
    );
  }
}

/// The columns for [ListingTile]: two on a phone, more on wide screens.
SliverGridDelegate listingGrid(BuildContext context) =>
    _ListingGrid(MediaQuery.textScalerOf(context).scale(70) + _ListingGrid.wordsPadding.vertical);

class _ListingGrid extends SliverGridDelegate {
  const _ListingGrid(this.wordsRoom);
  final double wordsRoom;

  static const wordsPadding = EdgeInsets.fromLTRB(12, 10, 12, 12);

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    const gap = 12.0;
    final columns = (constraints.crossAxisExtent / 240).ceil().clamp(2, 5);
    final width = (constraints.crossAxisExtent - gap * (columns - 1)) / columns;
    final height = width * 0.9 + wordsRoom;
    return SliverGridRegularTileLayout(
      crossAxisCount: columns,
      mainAxisStride: height + gap,
      crossAxisStride: width + gap,
      childMainAxisExtent: height,
      childCrossAxisExtent: width,
      reverseCrossAxis: false,
    );
  }

  @override
  bool shouldRelayout(_ListingGrid old) => old.wordsRoom != wordsRoom;
}

/// A listing in one line, for lists of offers, sales and chats.
class ListingLine extends StatelessWidget {
  const ListingLine({super.key, required this.listing, this.below, this.price, this.trailing});
  final Listing? listing;

  /// Shown instead of the listed price, for example the price of an offer.
  final int? price;
  final Widget? below;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = listing;
    return InkWell(
      onTap: item == null ? null : () => context.push('/listing/${item.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox.square(dimension: 72, child: Photo(item?.photoPaths.firstOrNull)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item?.title ?? 'Item no longer available',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if ((price ?? item?.price) case final amount?) PriceText(amount),
                    if (item != null) KindLabel(item.condition),
                  ],
                ),
                if (below != null) Padding(padding: const EdgeInsets.only(top: 6), child: below),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class StatusLabel extends StatelessWidget {
  const StatusLabel(this.text, {super.key, this.isGood = false});
  final String text;
  final bool isGood;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isGood ? colors.primary : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: isGood ? colors.onPrimary : colors.onSurface,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// The member's photo, or the first letter of their name.
class Face extends StatelessWidget {
  const Face(this.profile, {super.key, this.size = 44});
  final Profile profile;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: profile.photoPath != null
              ? Photo(profile.photoPath, bucket: Bucket.profiles)
              : ColoredBox(
                  color: colors.primaryContainer,
                  child: Center(
                    child: Text(
                      profile.fullName.characters.first.toUpperCase(),
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: colors.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                        fontSize: size * 0.42,
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Rule B12: before the first completed sale a member is simply new.
String standing(Profile profile) => [
  if (profile.ratingAverage != null)
    '${profile.ratingAverage!.toStringAsFixed(1)} from ${count(profile.ratingCount, 'rating')}',
  if (profile.salesCount > 0) count(profile.salesCount, 'sale'),
  if (profile.ratingAverage == null && profile.salesCount == 0) 'New member',
].join(', ');

class MemberLine extends StatelessWidget {
  const MemberLine(this.profile, {super.key, this.below, this.trailing});
  final Profile profile;
  final String? below;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Face(profile),
    title: Text(profile.fullName, style: Theme.of(context).textTheme.titleMedium),
    subtitle: Row(
      children: [
        if (profile.ratingAverage != null && below == null) const Icon(Icons.star_rounded, size: 18),
        Expanded(child: Text(below ?? standing(profile))),
      ],
    ),
    trailing: trailing ?? const Icon(Icons.chevron_right),
    onTap: () => context.push('/member/${profile.id}'),
  );
}

class Stars extends StatelessWidget {
  const Stars(this.stars, {super.key, this.size = 18});
  final int stars;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$stars of 5 stars',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++) Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded, size: size),
      ],
    ),
  );
}

/// Runs the action, or opens the sign-in page first and comes back here.
Future<void> withSignIn(BuildContext context, Future<void> Function() action) async {
  if (Scope.read(context).session.isSignedIn) return attempt(context, action);
  final here = GoRouterState.of(context).uri.toString();
  context.push(Uri(path: '/sign-in', queryParameters: {'next': here}).toString());
}

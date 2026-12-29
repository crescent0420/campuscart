import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../data/market.dart';
import '../data/models.dart';
import 'common.dart';
import 'scope.dart';
import '../core/words.dart';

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
      style: TextStyle(fontSize: isLarge ? 24 : 17, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -0.3),
    ),
  );
}

/// Says "New" (black) or "Used" (white). Every item in the app carries it. The
/// colours stay the same in the dark, because it often lies on a photo.
class KindLabel extends StatelessWidget {
  const KindLabel(this.condition, {super.key});
  final Condition condition;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: condition.isUsed ? Colors.white : Colors.black,
      shape: StadiumBorder(side: BorderSide(color: condition.isUsed ? const Color(0xFFB0B0B0) : Colors.white)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
      child: Text(
        condition.kind,
        style: TextStyle(
          color: condition.isUsed ? Colors.black : Colors.white,
          fontSize: 13,
          height: 1.35,
          fontWeight: FontWeight.w600,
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

/// One item on the browse page: the photo, and on it "New" or "Used", the
/// title and the price. With [onSave] it also has a bookmark.
class ListingTile extends StatelessWidget {
  const ListingTile(this.listing, {super.key, this.isSaved = false, this.onSave});
  final Listing listing;
  final bool isSaved;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: MergeSemantics(
          child: Stack(
            children: [
              Positioned.fill(child: Photo(listing.photoPaths.firstOrNull)),
              Positioned(
                top: 12,
                left: 12,
                right: onSave == null ? 12 : 56,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    KindLabel(listing.condition),
                    if (listing.shownStatus != ListingStatus.onSale) StatusLabel(listing.shownStatus.label),
                  ],
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Align(alignment: Alignment.bottomLeft, child: _NameAndPrice(listing)),
              ),
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(onTap: () => context.push('/listing/${listing.id}')),
                ),
              ),
            ],
          ),
        ),
      ),
      if (onSave != null)
        Positioned(
          top: 4,
          right: 4,
          child: IconButton(
            tooltip: isSaved ? tr('Remove {0} from saved', [listing.title]) : tr('Save {0}', [listing.title]),
            style: IconButton.styleFrom(
              fixedSize: const Size.square(40),
              minimumSize: const Size.square(40),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.padded,
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
            ),
            icon: Icon(isSaved ? Icons.bookmark : Icons.bookmark_outline, size: 20),
            onPressed: onSave,
          ),
        ),
    ],
  );
}

/// The white label on a photo: next to each other when there is room, and
/// under each other on small photos.
class _NameAndPrice extends StatelessWidget {
  const _NameAndPrice(this.listing);
  final Listing listing;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      listing.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: Colors.black, fontSize: 14, height: 1.3, fontWeight: FontWeight.w600),
    );
    final price = DecoratedBox(
      decoration: const ShapeDecoration(color: Colors.black, shape: StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        child: Text(
          money(listing.price),
          maxLines: 1,
          style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.3, fontWeight: FontWeight.w600),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, space) {
        final isRoomy = space.maxWidth >= MediaQuery.textScalerOf(context).scale(230);
        return DecoratedBox(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(isRoomy ? 99 : 20)),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: isRoomy
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: 10),
                      Flexible(child: title),
                      const SizedBox(width: 12),
                      price,
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(padding: const EdgeInsets.fromLTRB(9, 1, 9, 4), child: title),
                      FittedBox(fit: BoxFit.scaleDown, child: price),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// The places for [ListingTile]: the first photo is large, the others stand in
/// two columns on a phone and up to four on wide screens.
SliverGridDelegate listingGrid(BuildContext context) => _Gallery(MediaQuery.textScalerOf(context).scale(60) - 60);

class _Gallery extends SliverGridDelegate {
  const _Gallery(this.extraRoom);

  /// Larger letters need higher photos.
  final double extraRoom;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final width = constraints.crossAxisExtent;
    final columns = width >= 900
        ? 4
        : width >= 600
        ? 3
        : 2;
    final column = (width - _GalleryLayout.gap * (columns - 1)) / columns;
    return _GalleryLayout(columns, column, column * (columns == 2 ? 1.1 : 0.92) + extraRoom);
  }

  @override
  bool shouldRelayout(_Gallery old) => old.extraRoom != extraRoom;
}

class _GalleryLayout extends SliverGridLayout {
  const _GalleryLayout(this.columns, this.width, this.height);
  final int columns;
  final double width;
  final double height;

  static const gap = 4.0;

  /// The large photo is two columns wide. On a phone it has its own row, and
  /// on wide screens it is two rows high with small photos next to it.
  bool get _isPhone => columns == 2;
  double get _largeWidth => width * 2 + gap;
  double get _largeHeight => _isPhone ? _largeWidth * 0.76 : height * 2 + gap;
  int get _beside => _isPhone ? 0 : (columns - 2) * 2;
  int get _top => 1 + _beside;
  double get _topHeight => _largeHeight + gap;
  double get _row => height + gap;

  @override
  SliverGridGeometry getGeometryForChildIndex(int index) {
    if (index == 0) {
      return SliverGridGeometry(
        scrollOffset: 0,
        crossAxisOffset: 0,
        mainAxisExtent: _largeHeight,
        crossAxisExtent: _largeWidth,
      );
    }
    final isBeside = index < _top;
    final place = isBeside ? index - 1 : index - _top;
    final perRow = isBeside ? columns - 2 : columns;
    return SliverGridGeometry(
      scrollOffset: (isBeside ? 0 : _topHeight) + (place ~/ perRow) * _row,
      crossAxisOffset: ((isBeside ? 2 : 0) + place % perRow) * (width + gap),
      mainAxisExtent: height,
      crossAxisExtent: width,
    );
  }

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) =>
      scrollOffset < _topHeight ? 0 : _top + ((scrollOffset - _topHeight) / _row).floor() * columns;

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) =>
      _top - 1 + math.max(0, ((scrollOffset - _topHeight) / _row).ceil()) * columns;

  @override
  double computeMaxScrollOffset(int childCount) {
    if (childCount == 0) return 0;
    final rows = math.max(0, ((childCount - _top) / columns).ceil());
    return _largeHeight + rows * _row;
  }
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
            borderRadius: BorderRadius.circular(8),
            child: SizedBox.square(dimension: 72, child: Photo(item?.photoPaths.firstOrNull)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item?.title ?? tr('Item no longer available'),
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
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: isGood ? colors.primary : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(99),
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
                  color: colors.primary,
                  child: Center(
                    child: Text(
                      profile.fullName.characters.first.toUpperCase(),
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(color: colors.onPrimary, fontWeight: FontWeight.w600, fontSize: size * 0.42),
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
    tr(profile.ratingCount == 1 ? '{0} from {1} rating' : '{0} from {1} ratings', [
      profile.ratingAverage!.toStringAsFixed(1),
      profile.ratingCount,
    ]),
  if (profile.salesCount > 0) count(profile.salesCount, '{0} sale', '{0} sales'),
  if (profile.ratingAverage == null && profile.salesCount == 0) tr('New member'),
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
    label: tr('{0} of 5 stars', [stars]),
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

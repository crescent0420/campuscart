import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/market.dart';
import '../data/models.dart';
import 'scope.dart';

/// The price, written on a tag with a hole for the string.
class PriceTag extends StatelessWidget {
  const PriceTag(this.price, {super.key, this.isLarge = false});
  final int price;
  final bool isLarge;

  @override
  Widget build(BuildContext context) {
    final size = isLarge ? 24.0 : 15.0;
    return CustomPaint(
      painter: const _TagPainter(),
      child: Padding(
        padding: EdgeInsets.fromLTRB(size * 1.5, size * 0.3, size * 0.65, size * 0.3),
        child: Text(
          money(price),
          style: TextStyle(
            color: Shades.ink,
            fontSize: size,
            height: 1.3,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
      ),
    );
  }
}

class _TagPainter extends CustomPainter {
  const _TagPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final height = size.height;
    final point = height * 0.42;
    final tag = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(0, height / 2)
      ..lineTo(point, 0)
      ..lineTo(size.width - 3, 0)
      ..arcToPoint(Offset(size.width, 3), radius: const Radius.circular(3))
      ..lineTo(size.width, height - 3)
      ..arcToPoint(Offset(size.width - 3, height), radius: const Radius.circular(3))
      ..lineTo(point, height)
      ..close()
      // The hole for the string.
      ..addOval(Rect.fromCircle(center: Offset(point + 1, height / 2), radius: height * 0.11));
    canvas.drawPath(tag, Paint()..color = Shades.chalk);
  }

  @override
  bool shouldRepaint(_TagPainter old) => false;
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

/// One item on the browse page: the photo with its price tag, then the words.
class ListingTile extends StatelessWidget {
  const ListingTile(this.listing, {super.key});
  final Listing listing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = listing.shownStatus;
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => context.push('/listing/${listing.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Photo(listing.photoPaths.firstOrNull),
                    ),
                  ),
                  if (status != ListingStatus.onSale) Positioned(top: 8, left: 8, child: StatusLabel(status.label)),
                  Positioned(left: 8, bottom: -8, child: PriceTag(listing.price)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(listing.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
            Text(
              '${listing.condition.label}, ${listing.campusName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// The columns for [ListingTile]: two on a phone, more on wide screens.
SliverGridDelegate listingGrid(BuildContext context) {
  final textRoom = MediaQuery.textScalerOf(context).scale(52);
  return _ListingGrid(textRoom);
}

class _ListingGrid extends SliverGridDelegate {
  const _ListingGrid(this.textRoom);
  final double textRoom;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    const gap = 16.0;
    final columns = (constraints.crossAxisExtent / 240).ceil().clamp(2, 5);
    final width = (constraints.crossAxisExtent - gap * (columns - 1)) / columns;
    final height = width + 14 + textRoom;
    return SliverGridRegularTileLayout(
      crossAxisCount: columns,
      mainAxisStride: height + 20,
      crossAxisStride: width + gap,
      childMainAxisExtent: height,
      childCrossAxisExtent: width,
      reverseCrossAxis: false,
    );
  }

  @override
  bool shouldRelayout(_ListingGrid old) => old.textRoom != textRoom;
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
                  item?.title ?? 'Item no longer available',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                if ((price ?? item?.price) case final amount?) PriceTag(amount),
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
        borderRadius: BorderRadius.circular(4),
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

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/report_sheet.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

/// A member's page: who they are, what they sell, and what others say.
class MemberScreen extends StatelessWidget {
  const MemberScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final scope = Scope.of(context);
    final market = scope.market;
    final me = scope.session.id;

    return Loader(
      key: ValueKey('$id $me'),
      load: () async {
        final (profile, listings, ratings, blocked) = await (
          market.profile(id),
          market.onSaleBy(id),
          market.ratings(id),
          me == null ? Future.value(const <Profile>[]) : market.blocked(),
        ).wait;
        return (profile: profile, listings: listings, ratings: ratings, isBlocked: blocked.any((b) => b.id == id));
      },
      builder: (context, page, reload) {
        final profile = page.profile;
        if (profile == null) {
          return AppPage(
            title: tr('Member'),
            child: EmptyNote(
              icon: Icons.person_off_outlined,
              title: tr('This member is not here'),
              text: tr('The address may be wrong.'),
            ),
          );
        }
        final theme = Theme.of(context);
        return AppPage(
          title: '',
          name: profile.fullName,
          width: 960,
          actions: [
            if (me != null && me != id)
              PopupMenuButton<Future<void> Function()>(
                tooltip: tr('More'),
                onSelected: (choice) => attempt(context, choice),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: () => showReportSheet(context, about: 'member', id: id, what: profile.fullName),
                    child: Text(tr('Report')),
                  ),
                  PopupMenuItem(
                    value: () async {
                      if (page.isBlocked) {
                        await market.unblock(id);
                      } else {
                        final isSure = await confirm(
                          context,
                          title: tr('Block {0}?', [profile.fullName]),
                          text: tr('You will not be able to chat or make offers to each other. They are not told.'),
                          yes: tr('Block'),
                        );
                        if (!isSure) return;
                        await market.block(me, id);
                      }
                      await reload();
                    },
                    child: Text(page.isBlocked ? tr('Unblock') : tr('Block')),
                  ),
                ],
              ),
          ],
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.list(
                  children: [
                    Row(
                      children: [
                        Face(profile, size: 72),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Heading(profile.fullName, style: theme.textTheme.headlineSmall),
                              const SizedBox(height: 4),
                              Text(standing(profile)),
                              Text(
                                profile.campusName == null
                                    ? tr('Joined {0}', [shortDate(profile.createdAt!)])
                                    : tr('{0}, joined {1}', [profile.campusName!, shortDate(profile.createdAt!)]),
                                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (page.isBlocked) ...[
                      const SizedBox(height: 16),
                      Notice(icon: Icons.block, text: tr('You blocked this member.')),
                    ],
                    const SizedBox(height: 28),
                    Heading(tr('On sale')),
                    const SizedBox(height: 12),
                    if (page.listings.isEmpty) Text(tr('Nothing at the moment.')),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid.builder(
                  gridDelegate: listingGrid(context),
                  itemCount: page.listings.length,
                  itemBuilder: (_, index) => ListingTile(page.listings[index]),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 28, 16, 32),
                sliver: SliverList.list(
                  children: [
                    Heading(tr('Ratings')),
                    const SizedBox(height: 12),
                    if (page.ratings.isEmpty) Text(tr('No ratings yet. They appear after completed sales.')),
                    for (final rating in page.ratings)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Panel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Stars(rating.stars),
                              if (rating.comment.isNotEmpty) ...[const SizedBox(height: 6), Text(rating.comment)],
                              const SizedBox(height: 6),
                              Text(
                                '${rating.raterName}, ${shortDate(rating.createdAt)}',
                                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (me == id) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton(
                          onPressed: () => context.push('/me/edit'),
                          child: Text(tr('Edit my profile')),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

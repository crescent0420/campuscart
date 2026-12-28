import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/scope.dart';

/// Real figures (A4) and the reports that wait for an answer (A1).
class ReportsTab extends StatelessWidget {
  const ReportsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final market = Scope.read(context).market;
    return Loader(
      load: () => (market.figures(), market.openReports()).wait,
      builder: (context, loaded, reload) {
        final (figures, reports) = loaded;
        final theme = Theme.of(context);
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Panel(
                child: Wrap(
                  spacing: 32,
                  runSpacing: 12,
                  children: [
                    for (final (number, one, many) in [
                      (figures.members, 'member', 'members'),
                      (figures.listingsOnSale, 'item on sale', 'items on sale'),
                      (figures.salesCompleted, 'completed sale', 'completed sales'),
                      (figures.reportsOpen, 'open report', 'open reports'),
                    ])
                      MergeSemantics(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: '$number ', style: theme.textTheme.titleLarge),
                              TextSpan(text: number == 1 ? one : many),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Heading('Reports to answer'),
              const SizedBox(height: 12),
              if (reports.isEmpty) const Text('None. You are up to date.'),
              for (final report in reports)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ReportBlock(report: report, reload: reload),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ReportBlock extends StatelessWidget {
  const _ReportBlock({required this.report, required this.reload});
  final Report report;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final market = Scope.read(context).market;
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);

    Future<void> close({required bool upheld}) async {
      final cancelsSale = upheld && report.sale?['status'] == 'reserved';
      final reason = await askReason(
        context,
        title: upheld ? 'Agree with this report?' : 'Dismiss this report?',
        text: cancelsSale
            ? 'The sale is cancelled and the listing is removed. Your reason is kept in the log.'
            : upheld
            ? 'This closes the report. Remove the listing or suspend the member separately if needed. Your reason is kept in the log.'
            : 'Nothing happens to the other person. Your reason is kept in the log.',
        yes: upheld ? 'Agree' : 'Dismiss',
      );
      if (reason == null) return;
      await market.closeReport(report.id, upheld: upheld, reason: reason);
      if (context.mounted) showNote(context, 'Report closed');
      await reload();
    }

    final people = <(String, String)>[
      if (report.member case final member?) ('Open member', member.id),
      if (report.listing case final listing?) ('Open seller', listing.sellerId),
      if (report.sale ?? report.conversation case final deal?) ...[
        ('Open seller', deal['seller_id'] as String),
        ('Open buyer', deal['buyer_id'] as String),
      ],
    ];

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(reportReasons[report.reason] ?? report.reason, style: theme.textTheme.titleMedium),
          Text(report.about),
          if (report.details.isNotEmpty) ...[const SizedBox(height: 8), Text(report.details)],
          const SizedBox(height: 8),
          Text('From ${report.reporter.fullName}, ${ago(report.createdAt)}', style: muted),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            children: [
              if (report.listing case final listing?)
                TextButton(onPressed: () => context.push('/listing/${listing.id}'), child: const Text('Open listing')),
              if (report.conversation case final chat?)
                TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _ChatDialog(id: chat['id'] as String, sellerId: chat['seller_id'] as String),
                  ),
                  child: const Text('Read chat'),
                ),
              for (final (label, id) in people)
                TextButton(onPressed: () => context.push('/member/$id'), child: Text(label)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ActionButton(label: 'Agree', onPressed: () => close(upheld: true)),
              ActionButton(label: 'Dismiss', style: ActionStyle.outlined, onPressed: () => close(upheld: false)),
            ],
          ),
        ],
      ),
    );
  }
}

/// The reported chat, to read only. The database shows it because someone
/// reported it.
class _ChatDialog extends StatelessWidget {
  const _ChatDialog({required this.id, required this.sellerId});
  final String id;
  final String sellerId;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Reported chat'),
    content: SizedBox(
      width: 480,
      height: 420,
      child: Loader(
        load: () => Scope.read(context).market.messages(id),
        builder: (_, messages, _) => ListView(
          children: [
            const Text('The latest 50 messages.'),
            const SizedBox(height: 12),
            for (final message in messages.reversed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '${message.senderId == sellerId ? 'Seller' : 'Buyer'}, ${shortDate(message.createdAt)} ${clock(message.createdAt)}\n${message.body}',
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
  );
}

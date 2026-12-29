import 'package:material_ui/material_ui.dart';

import '../core/messages.dart';
import '../data/models.dart';
import 'common.dart';
import 'scope.dart';
import '../core/words.dart';

/// Reports a listing, a member, a chat or a sale to the admins.
Future<void> showReportSheet(
  BuildContext context, {
  required String about,
  required String id,
  required String what,
}) async {
  final isSent = await showDialog<bool>(
    context: context,
    builder: (_) => _ReportDialog(about: about, id: id, what: what),
  );
  if (isSent == true && context.mounted) showNote(context, tr('Report sent. An admin will look at it.'));
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.about, required this.id, required this.what});
  final String about;
  final String id;
  final String what;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _details = TextEditingController();
  String? _reason;
  String? _problem;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_reason == null) {
      setState(() => _problem = tr('Choose what is wrong.'));
      return;
    }
    try {
      await Scope.read(context).market.report(widget.about, widget.id, _reason!, _details.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _problem = messageFor(error));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr('Report {0}', [widget.what])),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.about == 'conversation'
                ? tr('Admins can read this chat after you report it. The other person is not told who reported.')
                : tr('Only admins see your report.'),
          ),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: _reason,
            onChanged: (reason) => setState(() {
              _reason = reason;
              _problem = null;
            }),
            child: Column(
              children: [
                for (final MapEntry(key: code, value: label) in reportReasons.entries)
                  RadioListTile(value: code, title: Text(tr(label)), contentPadding: EdgeInsets.zero, dense: true),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _details,
            maxLength: 1000,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(labelText: tr('What happened? (optional)')),
          ),
          if (_problem != null) Notice(text: _problem!, icon: Icons.error_outline, isBad: true),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Go back'))),
      ActionButton(label: tr('Send report'), onPressed: _send),
    ],
  );
}

import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';
import '../../widgets/scope.dart';

/// Categories and campuses (A3).
class ListsTab extends StatelessWidget {
  const ListsTab({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: const [
      Text('Switching an entry off hides it from new listings. Old listings keep it.'),
      SizedBox(height: 16),
      _EditableList(title: 'Categories', table: 'categories', word: 'category'),
      SizedBox(height: 24),
      _EditableList(title: 'Campuses', table: 'campuses', word: 'campus'),
    ],
  );
}

class _EditableList extends StatelessWidget {
  const _EditableList({required this.title, required this.table, required this.word});
  final String title;
  final String table;
  final String word;

  @override
  Widget build(BuildContext context) {
    final market = Scope.read(context).market;
    return Loader(
      load: () => table == 'categories' ? market.categories(all: true) : market.campuses(all: true),
      builder: (context, choices, reload) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Heading(title)),
              ActionButton(
                label: 'Add $word',
                icon: Icons.add,
                style: ActionStyle.text,
                onPressed: () async {
                  final name = await _askName(context, 'Add a $word', '');
                  if (name == null) return;
                  final last = choices.fold(0, (highest, c) => c.position > highest ? c.position : highest);
                  await market.addChoice(table, name, last + 1);
                  await reload();
                },
              ),
            ],
          ),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final choice in choices)
                  ListTile(
                    title: Text(choice.name),
                    leading: IconButton(
                      tooltip: 'Rename ${choice.name}',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => attempt(context, () async {
                        final name = await _askName(context, 'Rename ${choice.name}', choice.name);
                        if (name == null) return;
                        await market.editChoice(table, choice.id, {'name': name});
                        await reload();
                      }),
                    ),
                    trailing: Semantics(
                      label: 'Show ${choice.name}',
                      child: Switch(
                        value: choice.isActive,
                        onChanged: (isOn) => attempt(context, () async {
                          await market.editChoice(table, choice.id, {'is_active': isOn});
                          await reload();
                        }),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<String?> _askName(BuildContext context, String title, String name) => showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(title: title, name: name),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.name});
  final String title;
  final String name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (_form.currentState!.validate()) Navigator.pop(context, _name.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Form(
      key: _form,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: TextFormField(
        controller: _name,
        autofocus: true,
        maxLength: 60,
        decoration: const InputDecoration(labelText: 'Name'),
        validator: (value) =>
            RegExp('^[A-Za-z].+').hasMatch((value ?? '').trim()) ? null : 'Start with a letter and write at least 2.',
        onFieldSubmitted: (_) => _save(),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Go back')),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}

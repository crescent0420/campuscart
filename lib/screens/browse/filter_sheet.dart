import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/market.dart';
import '../../data/models.dart';

/// Campus, condition, price and order. Closes with the new [Search].
class FilterSheet extends StatefulWidget {
  const FilterSheet({super.key, required this.search, required this.campuses});
  final Search search;
  final List<Choice> campuses;

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  late SortBy _sortBy = widget.search.sortBy;
  late String? _campusId = widget.search.campusId;
  late final Set<Condition> _conditions = {...widget.search.conditions};
  late final _min = TextEditingController(text: widget.search.minPrice?.toString());
  late final _max = TextEditingController(text: widget.search.maxPrice?.toString());

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  void _close({bool clear = false}) => Navigator.pop(
    context,
    Search(
      words: widget.search.words,
      categoryId: widget.search.categoryId,
      campusId: clear ? null : _campusId,
      conditions: clear ? const {} : _conditions,
      minPrice: clear ? null : int.tryParse(_min.text),
      maxPrice: clear ? null : int.tryParse(_max.text),
      sortBy: clear ? SortBy.newest : _sortBy,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleMedium;
    Widget price(TextEditingController controller, String label) => Expanded(
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
        decoration: InputDecoration(labelText: label, prefixText: 'RWF '),
      ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Order', style: title),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final sort in SortBy.values)
                ChoiceChip(
                  label: Text(sort.label),
                  selected: _sortBy == sort,
                  onSelected: (_) => setState(() => _sortBy = sort),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Campus', style: title),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final campus in widget.campuses)
                ChoiceChip(
                  label: Text(campus.name),
                  selected: _campusId == campus.id,
                  onSelected: (isOn) => setState(() => _campusId = isOn ? campus.id : null),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Condition', style: title),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final condition in Condition.values)
                FilterChip(
                  label: Text(condition.fullLabel),
                  selected: _conditions.contains(condition),
                  onSelected: (isOn) =>
                      setState(() => isOn ? _conditions.add(condition) : _conditions.remove(condition)),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Price', style: title),
          const SizedBox(height: 12),
          Row(children: [price(_min, 'From'), const SizedBox(width: 12), price(_max, 'To')]),
          const SizedBox(height: 24),
          Row(
            children: [
              TextButton(onPressed: () => _close(clear: true), child: const Text('Clear')),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(onPressed: _close, child: const Text('Show items')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

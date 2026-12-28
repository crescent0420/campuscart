import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../sell/listing_form_screen.dart' show checkAmount;

/// Asks the buyer how much they offer, starting from the listed price.
Future<int?> askAmount(BuildContext context, int price) => showDialog<int>(
  context: context,
  builder: (_) => _OfferDialog(price: price),
);

class _OfferDialog extends StatefulWidget {
  const _OfferDialog({required this.price});
  final int price;

  @override
  State<_OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends State<_OfferDialog> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: '${widget.price}');

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _send() {
    if (_form.currentState!.validate()) Navigator.pop(context, int.parse(_amount.text));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Make an offer'),
    scrollable: true,
    content: Form(
      key: _form,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: SizedBox(
        width: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('The seller asks ${money(widget.price)}. You can offer that, less, or more if you really want it.'),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
              decoration: const InputDecoration(labelText: 'Your offer', prefixText: 'RWF '),
              validator: checkAmount,
              onFieldSubmitted: (_) => _send(),
            ),
            const SizedBox(height: 12),
            const Text('If the seller accepts, the item is reserved for you at this price. You pay when you meet.'),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Go back')),
      FilledButton(onPressed: _send, child: const Text('Send offer')),
    ],
  );
}

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/messages.dart';
import '../../data/market.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/photo_picker.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

const maxPhotos = 5;

/// Posts a new item, or edits one when [id] is given.
class ListingFormScreen extends StatelessWidget {
  const ListingFormScreen({super.key, this.id});
  final String? id;

  @override
  Widget build(BuildContext context) {
    final Scope(:market, :session) = Scope.read(context);
    final me = session.id!;
    return AppPage(
      title: id == null ? tr('Sell something') : tr('Edit listing'),
      width: 600,
      child: Loader(
        load: () async {
          final (campuses, categories, profile, listing, offers) = await (
            market.campuses(),
            market.categories(),
            market.profile(me),
            id == null ? Future<Listing?>.value() : market.listing(id!),
            id == null ? Future.value(const <Offer>[]) : market.offersOn(id!),
          ).wait;
          return (
            campuses: campuses,
            categories: categories,
            homeCampus: profile?.campusId,
            listing: listing,
            hasOffers: offers.isNotEmpty,
          );
        },
        builder: (_, loaded, _) {
          if (id != null && loaded.listing?.sellerId != me) {
            return EmptyNote(
              icon: Icons.edit_off_outlined,
              title: tr('You cannot edit this'),
              text: tr('This listing does not exist or is not yours.'),
            );
          }
          return _ListingForm(
            campuses: loaded.campuses,
            categories: loaded.categories,
            homeCampus: loaded.homeCampus,
            listing: loaded.listing,
            hasOffers: loaded.hasOffers,
          );
        },
      ),
    );
  }
}

/// A photo in the form: already uploaded, or new from the phone.
class _FormPhoto {
  _FormPhoto.old(this.path) : photo = null;
  _FormPhoto.fresh(this.photo);

  final NewPhoto? photo;
  String? path;
}

class _ListingForm extends StatefulWidget {
  const _ListingForm({
    required this.campuses,
    required this.categories,
    required this.homeCampus,
    required this.listing,
    required this.hasOffers,
  });

  final List<Choice> campuses;
  final List<Choice> categories;
  final String? homeCampus;
  final Listing? listing;
  final bool hasOffers;

  @override
  State<_ListingForm> createState() => _ListingFormState();
}

class _ListingFormState extends State<_ListingForm> {
  final _form = GlobalKey<FormState>();
  late final _old = widget.listing;
  late final _title = TextEditingController(text: _old?.title);
  late final _description = TextEditingController(text: _old?.description);
  late final _faults = TextEditingController(text: _old?.faults);
  late final _price = TextEditingController(text: _old?.price.toString());
  late final _place = TextEditingController(text: _old?.meetingPlace);
  late String? _categoryId = _known(widget.categories, _old?.categoryId);
  late String? _campusId = _known(widget.campuses, _old?.campusId ?? widget.homeCampus);
  late bool? _isUsed = _old?.condition.isUsed;

  /// How the item looks. Only a used item has to say it.
  late Condition? _wear = (_old?.condition.isUsed ?? false) ? _old!.condition : null;
  late final List<_FormPhoto> _photos = [for (final path in _old?.photoPaths ?? <String>[]) _FormPhoto.old(path)];
  String? _problem;

  /// Reading photos takes a moment on slow phones. Sending waits for them.
  bool _isReadingPhotos = false;

  static String? _known(List<Choice> choices, String? id) => choices.any((c) => c.id == id) ? id : null;

  @override
  void dispose() {
    for (final field in [_title, _description, _faults, _price, _place]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _addPhotos() async {
    setState(() => _isReadingPhotos = true);
    try {
      final chosen = await choosePhotos(limit: maxPhotos - _photos.length);
      if (mounted) setState(() => _photos.addAll(chosen.map(_FormPhoto.fresh)));
    } finally {
      if (mounted) setState(() => _isReadingPhotos = false);
    }
  }

  Future<void> _submit() async {
    setState(() => _problem = null);
    final isValid = _form.currentState!.validate();
    if (_photos.isEmpty) {
      setState(() => _problem = tr('Add at least one photo.'));
      return;
    }
    if (!isValid) {
      setState(() => _problem = tr('Check the fields marked above.'));
      return;
    }
    try {
      await _send();
    } catch (error) {
      if (mounted) setState(() => _problem = messageFor(error));
    }
  }

  Future<void> _send() async {
    final Scope(:market, :session) = Scope.read(context);
    // Uploaded photos keep their path, so a second try does not upload again.
    for (final photo in _photos) {
      photo.path ??= await market.upload(session.id!, photo.photo!);
    }
    final paths = [for (final photo in _photos) photo.path!];
    final draft = ListingDraft(
      title: _title.text,
      description: _description.text,
      faults: _faults.text,
      categoryId: _categoryId!,
      condition: _isUsed! ? _wear! : Condition.isNew,
      price: int.parse(_price.text),
      campusId: _campusId!,
      meetingPlace: _place.text,
    );

    final old = _old;
    if (old == null) {
      final id = await market.createListing(draft, paths);
      if (!mounted) return;
      showNote(context, tr('Your item is on sale for 60 days'));
      context.pushReplacement('/listing/$id');
      return;
    }

    final before = ListingDraft(
      title: old.title,
      description: old.description,
      faults: old.faults,
      categoryId: old.categoryId,
      condition: old.condition,
      price: old.price,
      campusId: old.campusId,
      meetingPlace: old.meetingPlace,
    ).toJson();
    final changes = draft.toJson()..removeWhere((field, value) => before[field] == value);
    await market.editListing(old.id, changes);
    if (paths.join() != old.photoPaths.join()) {
      await market.setPhotos(old.id, paths);
      final unused = old.photoPaths.where((path) => !paths.contains(path)).toList();
      await market.forgetUploads(unused).catchError((_) {});
    }
    if (!mounted) return;
    showNote(context, tr('Changes saved'));
    context.canPop() ? context.pop() : context.go('/listing/${old.id}');
  }

  @override
  Widget build(BuildContext context) {
    final isLocked = widget.hasOffers;
    String? length(String? value, int least) =>
        (value ?? '').trim().length < least ? tr('Write at least {0} characters.', [least]) : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
      child: Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _photoRow(),
            const SizedBox(height: 24),
            if (isLocked) ...[
              Notice(
                text: tr('Someone already made an offer, so the title, category and condition are fixed.'),
                icon: Icons.lock_outline,
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _title,
              enabled: !isLocked,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: tr('What are you selling?'),
                hintText: tr('Calculus textbook, 8th edition'),
              ),
              validator: (value) => length(value, 3),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _categoryId,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('Category')),
              items: [for (final c in widget.categories) DropdownMenuItem(value: c.id, child: Text(c.label))],
              onChanged: isLocked ? null : (id) => _categoryId = id,
              validator: (id) => id == null ? tr('Choose a category.') : null,
            ),
            const SizedBox(height: 20),
            _newOrUsed(isLocked),
            if (_isUsed ?? false) ...[
              const SizedBox(height: 20),
              DropdownButtonFormField<Condition>(
                initialValue: _wear,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('Condition')),
                items: [for (final c in Condition.used) DropdownMenuItem(value: c, child: Text(c.label))],
                onChanged: isLocked ? null : (condition) => _wear = condition,
                validator: (condition) => condition == null ? tr('Choose the condition.') : null,
              ),
            ],
            const SizedBox(height: 20),
            TextFormField(
              controller: _price,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
              decoration: InputDecoration(
                labelText: tr('Price'),
                prefixText: 'RWF ',
                helperText: tr('You can raise or lower it later. Buyers can offer more or less, and you choose.'),
              ),
              validator: checkAmount,
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _description,
              maxLength: 2000,
              minLines: 4,
              maxLines: 10,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: tr('Description'), alignLabelWithHint: true),
              validator: (value) => length(value, 10),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _faults,
              maxLength: 500,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: tr('Known faults (optional)'),
                helperText: tr('Honest listings get better ratings.'),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _campusId,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('Campus')),
              items: [for (final c in widget.campuses) DropdownMenuItem(value: c.id, child: Text(c.label))],
              onChanged: (id) => _campusId = id,
              validator: (id) => id == null ? tr('Choose a campus.') : null,
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _place,
              maxLength: 120,
              decoration: InputDecoration(labelText: tr('Meeting place'), hintText: tr('Main library entrance')),
              validator: (value) => length(value, 2),
            ),
            const SizedBox(height: 12),
            if (_problem != null) ...[
              Notice(text: _problem!, icon: Icons.error_outline, isBad: true),
              const SizedBox(height: 16),
            ],
            ActionButton(
              label: _old == null ? tr('Put on sale') : tr('Save changes'),
              onPressed: _isReadingPhotos ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }

  Widget _newOrUsed(bool isLocked) => FormField<bool>(
    initialValue: _isUsed,
    validator: (isUsed) => isUsed == null ? tr('Choose New or Used.') : null,
    builder: (field) {
      final theme = Theme.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('Is it new or used?'), style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            emptySelectionAllowed: true,
            segments: [
              ButtonSegment(value: false, label: Text(tr('New'))),
              ButtonSegment(value: true, label: Text(tr('Used'))),
            ],
            selected: {?_isUsed},
            onSelectionChanged: isLocked
                ? null
                : (choice) {
                    // Tapping the chosen one again keeps it.
                    if (choice.isEmpty) return;
                    setState(() => _isUsed = choice.single);
                    field.didChange(_isUsed);
                  },
          ),
          const SizedBox(height: 6),
          Text(
            field.errorText ?? tr('New means never used. If you used it even once, choose Used.'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: field.hasError ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    },
  );

  Widget _photoRow() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Photos'), style: theme.textTheme.titleMedium),
        Text(
          tr('Up to {0}. The first one is the cover.', [maxPhotos]),
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (index, photo) in _photos.indexed)
              SizedBox.square(
                dimension: 104,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: photo.photo != null
                            ? Image.memory(
                                photo.photo!.bytes,
                                fit: BoxFit.cover,
                                semanticLabel: tr('Photo {0}', [index + 1]),
                              )
                            : Photo(photo.path, label: tr('Photo {0}', [index + 1])),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: IconButton.filledTonal(
                        tooltip: tr('Remove photo {0}', [index + 1]),
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() => _photos.removeAt(index)),
                      ),
                    ),
                    if (index > 0)
                      Positioned(
                        left: 0,
                        bottom: 0,
                        child: IconButton.filledTonal(
                          tooltip: tr('Make photo {0} the cover', [index + 1]),
                          icon: const Icon(Icons.vertical_align_top, size: 18),
                          onPressed: () => setState(() => _photos.insert(0, _photos.removeAt(index))),
                        ),
                      ),
                  ],
                ),
              ),
            if (_photos.length < maxPhotos)
              SizedBox(
                height: 104,
                width: _photos.isEmpty ? null : 104,
                child: OutlinedButtonTheme(
                  data: OutlinedButtonThemeData(
                    style: Theme.of(context).outlinedButtonTheme.style!.copyWith(
                      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    ),
                  ),
                  child: ActionButton(
                    label: _photos.isEmpty ? tr('Add photos') : tr('Add more'),
                    icon: _photos.isEmpty ? Icons.add_a_photo_outlined : null,
                    style: ActionStyle.outlined,
                    onPressed: _addPhotos,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Rule B3 for prices, also used for offers.
String? checkAmount(String? value) {
  final amount = int.tryParse(value ?? '');
  if (amount == null) return tr('Write an amount in francs.');
  if (amount < 100 || amount > 5000000) return tr('Choose between {0} and {1}.', [money(100), money(5000000)]);
  return null;
}

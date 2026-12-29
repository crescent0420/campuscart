import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/market.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/photo_picker.dart';
import '../../widgets/scope.dart';
import 'account_forms.dart' show checkName;
import '../../core/words.dart';

class EditProfileScreen extends StatelessWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = Scope.read(context);
    return AppPage(
      title: tr('Edit profile'),
      width: 480,
      child: Loader(
        load: () => (scope.market.profile(scope.session.id!), scope.market.campuses()).wait,
        builder: (_, loaded, _) => _ProfileForm(
          profile: loaded.$1!,
          campuses: loaded.$2,
          wantsUpdates: scope.session.account?.wantsUpdates ?? true,
        ),
      ),
    );
  }
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({required this.profile, required this.campuses, required this.wantsUpdates});
  final Profile profile;
  final List<Choice> campuses;
  final bool wantsUpdates;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.fullName);
  late String? _campusId = widget.campuses.any((c) => c.id == widget.profile.campusId) ? widget.profile.campusId : null;
  late bool _wantsUpdates = widget.wantsUpdates;
  NewPhoto? _photo;

  /// Reading a photo takes a moment on slow phones. Saving waits for it, or
  /// the profile would be saved without the photo.
  bool _isReadingPhoto = false;

  Future<void> _choosePhoto() async {
    setState(() => _isReadingPhoto = true);
    try {
      final photos = await choosePhotos(longestSide: 512);
      if (mounted && photos.isNotEmpty) setState(() => _photo = photos.first);
    } finally {
      if (mounted) setState(() => _isReadingPhoto = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final Scope(:market, :session) = Scope.read(context);
    final me = session.id!;
    final oldPath = widget.profile.photoPath;
    final path = _photo == null ? oldPath : await market.upload(me, _photo!, bucket: Bucket.profiles);
    await market.editProfile(me, {
      'full_name': _name.text.trim(),
      'campus_id': _campusId,
      'photo_path': path,
      'wants_updates': _wantsUpdates,
    });
    if (oldPath != null && oldPath != path) {
      // The old photo is not needed any more. If this fails, nothing is lost.
      await market.forgetUploads([oldPath], bucket: Bucket.profiles).catchError((_) {});
    }
    await session.refresh();
    if (!mounted) return;
    showNote(context, tr('Profile saved'));
    context.canPop() ? context.pop() : context.go('/me');
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
    child: Form(
      key: _form,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (_photo == null)
                Face(widget.profile, size: 80)
              else
                ClipOval(child: Image.memory(_photo!.bytes, width: 80, height: 80, fit: BoxFit.cover)),
              const SizedBox(width: 16),
              Flexible(
                child: ActionButton(
                  label: widget.profile.photoPath == null && _photo == null ? tr('Add a photo') : tr('Change photo'),
                  icon: Icons.photo_outlined,
                  style: ActionStyle.outlined,
                  onPressed: _choosePhoto,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _name,
            maxLength: 60,
            decoration: InputDecoration(labelText: tr('Your name'), helperText: tr('Others see this name')),
            validator: checkName,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _campusId,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Campus (optional)')),
            items: [
              DropdownMenuItem(child: Text(tr('Not chosen'))),
              for (final campus in widget.campuses) DropdownMenuItem(value: campus.id, child: Text(campus.label)),
            ],
            onChanged: (id) => _campusId = id,
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Email me')),
            subtitle: Text(tr('About new offers and messages I have not read')),
            value: _wantsUpdates,
            onChanged: (value) => setState(() => _wantsUpdates = value),
          ),
          const SizedBox(height: 24),
          ActionButton(label: tr('Save profile'), onPressed: _isReadingPhoto ? null : _save),
        ],
      ),
    ),
  );
}

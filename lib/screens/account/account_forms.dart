import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../../core/messages.dart';
import '../../widgets/common.dart';
import '../../widgets/scope.dart';
import '../../core/words.dart';

/// Rule B1. The database has the last word; this only answers sooner.
String? checkEmail(String? value) {
  final email = (value ?? '').trim().toLowerCase();
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) return tr('Write your full email address.');
  return null;
}

String? checkNewEmail(String? value) {
  final problem = checkEmail(value);
  if (problem != null) return problem;
  final host = value!.trim().toLowerCase().split('@').last;
  return host == 'ur.ac.rw' || host.endsWith('.ur.ac.rw') ? null : refusals['EMAIL_NOT_ALLOWED'];
}

String? checkPassword(String? value) => (value ?? '').length < 8 ? tr('Use at least 8 characters.') : null;
String? checkCode(String? value) =>
    RegExp(r'^\d{6}$').hasMatch((value ?? '').trim()) ? null : tr('Write the 6 digits from the email.');

Uri _accountPage(String path, {String? next, String? email}) =>
    Uri(path: path, queryParameters: {'next': ?next, 'email': ?email});

/// A short form with one main button. Problems appear above the button and are
/// read out by screen readers.
class _FormPage extends StatefulWidget {
  const _FormPage({
    super.key,
    required this.title,
    required this.fields,
    required this.button,
    required this.onSubmit,
    this.intro,
    this.below = const [],
  });

  final String title;
  final String? intro;
  final List<Widget> fields;
  final String button;
  final Future<void> Function() onSubmit;
  final List<Widget> below;

  @override
  State<_FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<_FormPage> {
  final _form = GlobalKey<FormState>();
  String? _problem;

  Future<void> _submit() async {
    setState(() => _problem = null);
    if (!_form.currentState!.validate()) return;
    try {
      await widget.onSubmit();
      TextInput.finishAutofillContext();
    } catch (error) {
      if (mounted) setState(() => _problem = messageFor(error));
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: '',
    name: widget.title,
    width: 440,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(widget.title, style: Theme.of(context).textTheme.headlineMedium),
              if (widget.intro != null) ...[const SizedBox(height: 8), Text(widget.intro!)],
              const SizedBox(height: 24),
              for (final field in widget.fields) ...[field, const SizedBox(height: 16)],
              if (_problem != null) ...[
                Notice(text: _problem!, icon: Icons.error_outline, isBad: true),
                const SizedBox(height: 16),
              ],
              ActionButton(label: widget.button, onPressed: _submit),
              const SizedBox(height: 12),
              ...widget.below,
            ],
          ),
        ),
      ),
    ),
  );
}

class _EmailField extends StatelessWidget {
  const _EmailField(this.controller, {this.validator = checkEmail, this.helper});
  final TextEditingController controller;
  final String? Function(String?) validator;
  final String? helper;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.emailAddress,
    autofillHints: const [AutofillHints.email],
    autocorrect: false,
    textInputAction: TextInputAction.next,
    decoration: InputDecoration(labelText: tr('Email'), helperText: helper),
    validator: validator,
  );
}

class _PasswordField extends StatefulWidget {
  const _PasswordField(this.controller, {required this.isNew, this.label = 'Password'});
  final TextEditingController controller;
  final bool isNew;
  final String label;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _isHidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: _isHidden,
    autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
    decoration: InputDecoration(
      labelText: tr(widget.label),
      helperText: widget.isNew ? tr('At least 8 characters') : null,
      suffixIcon: IconButton(
        tooltip: _isHidden ? tr('Show the password') : tr('Hide the password'),
        icon: Icon(_isHidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
        onPressed: () => setState(() => _isHidden = !_isHidden),
      ),
    ),
    validator: widget.isNew ? checkPassword : (value) => (value ?? '').isEmpty ? tr('Write your password.') : null,
  );
}

class _CodeField extends StatelessWidget {
  const _CodeField(this.controller);
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.number,
    autofillHints: const [AutofillHints.oneTimeCode],
    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
    decoration: InputDecoration(labelText: tr('Code from the email')),
    validator: checkCode,
  );
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.next});

  /// The page to open afterwards.
  final String? next;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormPage(
    title: tr('Sign in'),
    button: tr('Sign in'),
    fields: [_EmailField(_email), _PasswordField(_password, isNew: false)],
    onSubmit: () async {
      final session = Scope.read(context).session;
      final email = _email.text.trim();
      try {
        await session.signIn(email, _password.text);
        if (context.mounted) context.go(widget.next ?? '/');
      } on AuthException catch (error) {
        if (error.code != 'email_not_confirmed') rethrow;
        await session.resendCode(email);
        if (context.mounted) context.go(_accountPage('/confirm', next: widget.next, email: email).toString());
      }
    },
    below: [
      TextButton(onPressed: () => context.push('/reset-password'), child: Text(tr('Forgot password'))),
      const Divider(height: 32),
      Text(tr('New here? You need a University of Rwanda email.'), textAlign: TextAlign.center),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => context.push(_accountPage('/sign-up', next: widget.next).toString()),
        child: Text(tr('Create an account')),
      ),
    ],
  );
}

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key, this.next});
  final String? next;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormPage(
    title: tr('Create an account'),
    button: tr('Create account'),
    fields: [
      TextFormField(
        controller: _name,
        autofillHints: const [AutofillHints.name],
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        maxLength: 60,
        decoration: InputDecoration(labelText: tr('Your name'), helperText: tr('Others see this name')),
        validator: checkName,
      ),
      _EmailField(_email, validator: checkNewEmail, helper: tr('Your ur.ac.rw address. Others never see it.')),
      _PasswordField(_password, isNew: true),
    ],
    onSubmit: () async {
      final email = _email.text.trim();
      await Scope.read(context).session.signUp(_name.text, email, _password.text);
      if (context.mounted) context.go(_accountPage('/confirm', next: widget.next, email: email).toString());
    },
    below: [
      TextButton(
        onPressed: () => context.go(_accountPage('/sign-in', next: widget.next).toString()),
        child: Text(tr('I already have an account')),
      ),
    ],
  );
}

String? checkName(String? value) => (value ?? '').trim().length < 2 ? tr('Write your name.') : null;

/// The member types the code from the sign-up email.
class ConfirmScreen extends StatefulWidget {
  const ConfirmScreen({super.key, required this.email, this.next});
  final String email;
  final String? next;

  @override
  State<ConfirmScreen> createState() => _ConfirmScreenState();
}

class _ConfirmScreenState extends State<ConfirmScreen> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormPage(
    title: tr('Check your email'),
    intro: tr(
      'We sent a 6-digit code to {0}. It works for 1 hour. If it is not in your inbox, look in Junk or Quarantine.',
      [widget.email],
    ),
    button: tr('Confirm'),
    fields: [_CodeField(_code)],
    onSubmit: () async {
      await Scope.read(context).session.confirm(widget.email, _code.text.trim());
      if (context.mounted) context.go(widget.next ?? '/');
    },
    below: [
      ActionButton(
        label: tr('Send a new code'),
        style: ActionStyle.text,
        onPressed: () async {
          await Scope.read(context).session.resendCode(widget.email);
          if (context.mounted) showNote(context, tr('New code sent'));
        },
      ),
      TextButton(
        onPressed: () => context.go(_accountPage('/sign-in', next: widget.next).toString()),
        child: Text(tr('I already have an account')),
      ),
    ],
  );
}

/// First asks for the email, then for the code and the new password.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _isSent = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = Scope.read(context).session;
    if (!_isSent) {
      return _FormPage(
        key: const ValueKey('email'),
        title: tr('Reset your password'),
        intro: tr('We send a code to your email. With it you can choose a new password.'),
        button: tr('Send code'),
        fields: [_EmailField(_email)],
        onSubmit: () async {
          await session.sendResetCode(_email.text.trim());
          if (mounted) setState(() => _isSent = true);
        },
      );
    }
    return _FormPage(
      key: const ValueKey('code'),
      title: tr('Choose a new password'),
      intro: tr('If {0} has an account, a code is on its way. It works for 1 hour.', [_email.text.trim()]),
      button: tr('Save new password'),
      fields: [
        _CodeField(_code),
        _PasswordField(_password, isNew: true, label: 'New password'),
      ],
      onSubmit: () async {
        await session.resetPassword(_email.text.trim().toLowerCase(), _code.text.trim(), _password.text);
        if (!context.mounted) return;
        showNote(context, tr('Password changed. You are signed in.'));
        context.go('/');
      },
      below: [TextButton(onPressed: () => setState(() => _isSent = false), child: Text(tr('Use another email')))],
    );
  }
}

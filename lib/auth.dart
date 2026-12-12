import 'package:flutter/material.dart';

import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: Stack(children: [
        Container(
          height: 280,
          decoration: const BoxDecoration(
            gradient: brandGradient,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(48)),
          ),
        ),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SizedBox(height: 6),
                  const Center(child: Logo(kind: LogoKind.white, height: 96)),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: dark ? darkCard : Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [BoxShadow(color: tint(Colors.black, .12), blurRadius: 26, offset: const Offset(0, 12))],
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Register a new school (creates the administrator account).
class SetupPage extends StatefulWidget {
  const SetupPage({super.key, required this.store});
  final HubStore store;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final school = TextEditingController();
  final admin = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  bool hide = true, busy = false;
  String? error, info;

  @override
  void dispose() {
    school.dispose();
    admin.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    final r = await widget.store.registerSchool(
      schoolName: school.text,
      adminName: admin.text,
      email: email.text,
      password: password.text,
    );
    if (!mounted) return;
    // When registration succeeds the app moves on by itself; close this page.
    if (r.error == null && r.info == null) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    setState(() {
      busy = false;
      error = r.error;
      info = r.info;
    });
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(children: [
        Text('Set up your school', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('Create the administrator account. You will use it to sign in.',
            style: TextStyle(color: mutedText(context))),
        const SizedBox(height: 18),
        const FieldLabel('School name'),
        TextField(controller: school, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(hintText: 'e.g. Green Valley School')),
        const SizedBox(height: 12),
        const FieldLabel('Administrator name'),
        TextField(controller: admin, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(hintText: 'Your full name')),
        const SizedBox(height: 12),
        const FieldLabel('Administrator email'),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(hintText: 'admin@example.com')),
        const SizedBox(height: 12),
        const FieldLabel('Password'),
        TextField(
          controller: password,
          obscureText: hide,
          decoration: InputDecoration(
            hintText: 'At least 8 characters',
            suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => hide = !hide)),
          ),
        ),
        const SizedBox(height: 10),
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        if (info != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(info!, style: TextStyle(color: accent(context)))),
        FilledButton(
          onPressed: busy ? null : _submit,
          child: busy
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Create school'),
        ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back to sign in')),
      ]);
}

/// Signed in, but the account is not part of a school yet.
class CompleteSetupPage extends StatefulWidget {
  const CompleteSetupPage({super.key, required this.store});
  final HubStore store;

  @override
  State<CompleteSetupPage> createState() => _CompleteSetupPageState();
}

class _CompleteSetupPageState extends State<CompleteSetupPage> {
  final school = TextEditingController();
  final admin = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    school.dispose();
    admin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    final err = await widget.store.createSchoolForCurrentUser(school.text, admin.text);
    if (mounted) {
      setState(() {
        busy = false;
        error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(children: [
        Text('Finish setting up', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('This login is not part of a school yet. If you are a teacher or parent, ask your school office to create your login. To start a new school, fill in the details below.',
            style: TextStyle(color: mutedText(context))),
        const SizedBox(height: 18),
        const FieldLabel('School name'),
        TextField(controller: school, textCapitalization: TextCapitalization.words),
        const SizedBox(height: 12),
        const FieldLabel('Administrator name'),
        TextField(controller: admin, textCapitalization: TextCapitalization.words),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : _submit,
          child: busy
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Create school'),
        ),
        TextButton(onPressed: () => widget.store.logout(), child: const Text('Sign out')),
      ]);
}

/// First sign-in with a temporary password: choose your own before continuing.
class NewPasswordPage extends StatefulWidget {
  const NewPasswordPage({super.key, required this.store});
  final HubStore store;

  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  final pw = TextEditingController();
  final again = TextEditingController();
  bool hide = true, busy = false;
  String? error;

  @override
  void dispose() {
    pw.dispose();
    again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (pw.text != again.text) {
      setState(() => error = 'The two passwords do not match.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final err = await widget.store.setNewPassword(pw.text);
    if (mounted) {
      setState(() {
        busy = false;
        error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(children: [
        Text('Choose your password', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('You signed in with a temporary password. Choose a new one that only you know.', style: TextStyle(color: mutedText(context))),
        const SizedBox(height: 18),
        const FieldLabel('New password'),
        TextField(
          controller: pw,
          obscureText: hide,
          decoration: InputDecoration(
            hintText: 'At least 8 characters',
            suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => hide = !hide)),
          ),
        ),
        const SizedBox(height: 12),
        const FieldLabel('Repeat new password'),
        TextField(controller: again, obscureText: hide, onSubmitted: (_) => _submit()),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : _submit,
          child: busy
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Save password'),
        ),
        TextButton(onPressed: () => widget.store.logout(), child: const Text('Sign out')),
      ]);
}

/// Shown when the app was built without the Supabase connection details.
class ConfigMissingPage extends StatelessWidget {
  const ConfigMissingPage({super.key});

  @override
  Widget build(BuildContext context) => _AuthScaffold(children: [
        Text('Server not configured', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Text('This build does not know which Supabase project to connect to. Build the app with:',
            style: TextStyle(color: mutedText(context))),
        const SizedBox(height: 10),
        const SelectableText('--dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co\n--dart-define=SUPABASE_ANON_KEY=YOUR-ANON-KEY',
            style: TextStyle(fontFamily: 'monospace', fontSize: 12)),
      ]);
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.store});
  final HubStore store;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool hide = true, busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    // A message left by the store (for example "your session expired").
    error = widget.store.takeError();
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    final err = await widget.store.login(email.text, password.text);
    if (mounted) {
      setState(() {
        busy = false;
        error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(children: [
        Text('Welcome back',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: accent(context))),
        const SizedBox(height: 4),
        Text('Sign in to continue', textAlign: TextAlign.center, style: TextStyle(color: mutedText(context))),
        const SizedBox(height: 20),
        const FieldLabel('Email'),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(prefixIcon: Icon(Icons.mail_outline), hintText: 'you@example.com')),
        const SizedBox(height: 12),
        const FieldLabel('Password'),
        TextField(
          controller: password,
          obscureText: hide,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => hide = !hide)),
          ),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: busy ? null : _submit,
          child: busy
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Sign in'),
        ),
        TextButton(
          onPressed: () => showDialog<void>(context: context, builder: (_) => _ForgotDialog(store: widget.store)),
          child: const Text('Forgot password?'),
        ),
        const Divider(height: 24),
        Text('New school?', textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 12)),
        TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SetupPage(store: widget.store))),
          child: const Text('Register your school'),
        ),
      ]);
}

/// Password reset by emailed code (works for every role).
class _ForgotDialog extends StatefulWidget {
  const _ForgotDialog({required this.store});
  final HubStore store;

  @override
  State<_ForgotDialog> createState() => _ForgotDialogState();
}

class _ForgotDialogState extends State<_ForgotDialog> {
  final email = TextEditingController();
  final code = TextEditingController();
  final pw = TextEditingController();
  String? error;
  bool busy = false, sent = false;

  @override
  void dispose() {
    email.dispose();
    code.dispose();
    pw.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      busy = true;
      error = null;
    });
    final err = await widget.store.sendResetCode(email.text);
    if (!mounted) return;
    setState(() {
      busy = false;
      error = err;
      sent = err == null;
    });
  }

  Future<void> _go() async {
    setState(() {
      busy = true;
      error = null;
    });
    final err = await widget.store.resetWithCode(email.text, code.text, pw.text);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        busy = false;
        error = err;
      });
      return;
    }
    Navigator.pop(context);
    snack(context, 'Password reset. Sign in with the new password.');
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Forgot password'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(sent ? 'We emailed you a code. Enter it below with your new password.' : 'Enter your email and we will send you a code to reset your password.',
                style: TextStyle(fontSize: 13, color: mutedText(context))),
            const SizedBox(height: 12),
            TextField(controller: email, enabled: !sent, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
            if (sent) ...[
              const SizedBox(height: 8),
              TextField(controller: code, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Code from the email')),
              const SizedBox(height: 8),
              TextField(controller: pw, obscureText: true, decoration: const InputDecoration(labelText: 'New password (8+ characters)')),
            ],
            if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: busy ? null : (sent ? _go : _send), child: Text(sent ? 'Reset password' : 'Send code')),
        ],
      );
}

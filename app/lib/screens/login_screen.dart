import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onLoggedIn});
  final ValueChanged<AppUser> onLoggedIn;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _hide = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty || (_register && _name.text.trim().isEmpty)) {
      toast(context, 'Please fill in all the fields', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final user = _register
          ? await Api.instance.register(email, password, _name.text.trim())
          : await Api.instance.login(email, password);
      widget.onLoggedIn(user);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (_) {
      if (mounted) toast(context, 'No internet connection?', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: FadeIn(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Align(alignment: Alignment.centerLeft, child: BrandMark(size: 52, withName: false)),
                  const SizedBox(height: S.xl),
                  Text(_register ? 'Create your account' : 'Welcome back',
                      style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 6),
                  Text(
                    _register
                        ? 'Use the same account on the website and the app.'
                        : 'Sign in to see your vehicle live and get accident alerts.',
                    style: const TextStyle(color: C.muted, fontSize: 15),
                  ),
                  const SizedBox(height: S.xxl),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    child: _register
                        ? Padding(
                            padding: const EdgeInsets.only(bottom: S.md),
                            child: TextField(
                              controller: _name,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(labelText: 'Your name'),
                            ),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  const SizedBox(height: S.md),
                  TextField(
                    controller: _password,
                    obscureText: _hide,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      suffixIcon: IconButton(
                        icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: C.muted),
                        onPressed: () => setState(() => _hide = !_hide),
                      ),
                    ),
                  ),
                  const SizedBox(height: S.xl),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(_register ? 'Create account' : 'Sign in'),
                  ),
                  const SizedBox(height: S.sm),
                  TextButton(
                    onPressed: _busy ? null : () => setState(() => _register = !_register),
                    child: Text(_register ? 'I already have an account' : 'New here? Create an account',
                        style: const TextStyle(color: C.muted)),
                  ),
                  if (!_register)
                    TextButton(
                      onPressed: () => openUrl(context, '$kBaseUrl/login'),
                      child: const Text('Forgot password? Reset it on the website',
                          style: TextStyle(color: C.faint, fontSize: 13)),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

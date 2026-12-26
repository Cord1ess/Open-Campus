import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/brand_logo.dart';
import '../../shared/widgets.dart';
import '../about/about_page.dart';
import 'auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  final String? message;
  const LoginScreen({super.key, this.message});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  final _pwFocus = FocusNode();
  bool _busy = false;
  bool _obscure = true;
  String? _slowHint;
  Timer? _slowTimer;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.message;
    // Everything the server can do for a login before the password is there. Once
    // more when it is about to be, as what was prepared only lasts a minute.
    _prepare();
    _pwFocus.addListener(() {
      if (_pwFocus.hasFocus) _prepare();
    });
  }

  void _prepare() => ref.read(apiClientProvider).prepareLogin();

  @override
  void dispose() {
    _slowTimer?.cancel();
    _id.dispose();
    _pw.dispose();
    _pwFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_id.text.trim().isEmpty || _pw.text.isEmpty) {
      setState(() => _error = 'Enter your student ID and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _slowHint = null;
    });
    // If login is taking a while, say what it is waiting for.
    _slowTimer?.cancel();
    _slowTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || !_busy) return;
      setState(() => _slowHint = ref.read(apiClientProvider).isWaitingForServer
          ? 'Still connecting to the Open Campus server. If it was asleep, this can '
              'take a few minutes. It goes on by itself.'
          : 'Waiting for UCAM to answer. It can be slow at busy times.');
    });
    final err = await ref
        .read(authControllerProvider.notifier)
        .login(_id.text.trim(), _pw.text);
    _slowTimer?.cancel();
    // Lets the password manager offer to save a login that worked.
    if (err == null) TextInput.finishAutofillContext();
    if (mounted) {
      setState(() {
        _busy = false;
        _slowHint = null;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final canvas = context.palette.canvas;
    return Scaffold(
      backgroundColor: canvas,
      appBar: AppBar(
        backgroundColor: canvas,
        actions: [
          IconButton(
            onPressed: () => context.push(const AboutPage()),
            tooltip: 'Settings',
            icon: const Icon(AppIcons.settings),
          ),
          const SizedBox(width: Spacing.sm),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Spacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: AutofillGroup(
              // Only a login that worked is worth saving; see [_submit].
              onDisposeAction: AutofillContextAction.cancel,
              child: _StaggerColumn(
                children: [
                  const Center(child: BrandLogo(height: 56)),
                  const SizedBox(height: Spacing.xl),
                  Text('Sign in with your UCAM account',
                      textAlign: TextAlign.center,
                      style: context.text.titleMedium),
                  const SizedBox(height: Spacing.xs),
                  Text(
                    'Use the same student ID and password as the UCAM portal.',
                    textAlign: TextAlign.center,
                    style: context.text.bodySmall,
                  ),
                  const SizedBox(height: Spacing.xl),
                  TextField(
                    controller: _id,
                    decoration: const InputDecoration(
                      labelText: 'Student ID',
                      prefixIcon: Icon(AppIcons.id),
                    ),
                    keyboardType: TextInputType.number,
                    enabled: !_busy,
                    autofillHints: const [AutofillHints.username],
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: Spacing.lg),
                  TextField(
                    controller: _pw,
                    focusNode: _pwFocus,
                    obscureText: _obscure,
                    // Shown, it would be ordinary text for the keyboard to learn.
                    autocorrect: false,
                    enableSuggestions: false,
                    enabled: !_busy,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(AppIcons.locked),
                      suffixIcon: IconButton(
                        tooltip: _obscure ? 'Show password' : 'Hide password',
                        icon: Icon(_obscure
                            ? AppIcons.visibility
                            : AppIcons.visibilityOff),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: Spacing.sm),
                  AnimatedSize(
                    duration: Motion.spatialFastTime,
                    curve: Motion.settle,
                    alignment: Alignment.topCenter,
                    child: _error == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: Spacing.sm),
                            child: InfoNote(
                              text: _error!,
                              tone: StatusTone.danger,
                              icon: AppIcons.error,
                            ),
                          ),
                  ),
                  const SizedBox(height: Spacing.lg),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ExpressiveLoader(
                                  size: 20, color: scheme.onSurfaceVariant),
                              const SizedBox(width: Spacing.sm),
                              const Text('Signing in…'),
                            ],
                          )
                        : const Text('Sign in'),
                  ),
                  AnimatedSize(
                    duration: Motion.spatialFastTime,
                    curve: Motion.settle,
                    alignment: Alignment.topCenter,
                    child: _slowHint == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: Spacing.md),
                            child: Text(
                              _slowHint!,
                              textAlign: TextAlign.center,
                              style: context.text.bodySmall,
                            ),
                          ),
                  ),
                  const SizedBox(height: Spacing.xl),
                  Text(
                    'Your data is fetched live from your own UCAM account and is '
                    'not kept on our servers. Your password is never saved. '
                    'Open Campus is an independent, unofficial app.',
                    textAlign: TextAlign.center,
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A stretched column whose content rises in one item after another (spacers
/// are passed through untouched so the stagger follows the visible blocks).
class _StaggerColumn extends StatelessWidget {
  final List<Widget> children;
  const _StaggerColumn({required this.children});

  @override
  Widget build(BuildContext context) {
    var i = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in children)
          c is SizedBox ? c : Reveal(index: i++, child: c),
      ],
    );
  }
}

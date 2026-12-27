import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../about/about_page.dart';
import '../common/app_preview.dart';
import '../common/launch_layout.dart';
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

  /// Turning a tablet puts the fields elsewhere; they keep what is focused.
  final _form = GlobalKey();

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
  Widget build(BuildContext context) => LaunchLayout(
        stage: (context, size) => _Stage(size),
        action: IconButton(
          onPressed: () => context.push(const AboutPage()),
          tooltip: 'Settings',
          icon: const Icon(AppIcons.settings),
        ),
        body: AutofillGroup(
          // Only a login that worked is worth saving; see [_submit].
          onDisposeAction: AutofillContextAction.cancel,
          child: LayoutBuilder(builder: (context, c) {
            final form = KeyedSubtree(key: _form, child: _fields(context));
            // On an upright tablet the card is as wide as the screen.
            return c.maxWidth >= Breakpoints.medium
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        child: Stacked(children: [_Welcome(), _Promise()]),
                      ),
                      const SizedBox(width: Spacing.xxl),
                      Expanded(child: form),
                    ],
                  )
                : Stacked(
                    gap: Spacing.xl - 4,
                    children: [const _Welcome(), form, const _Promise()],
                  );
          }),
        ),
      );

  Widget _fields(BuildContext context) {
    final scheme = context.scheme;
    return Reveal(
      index: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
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
          const SizedBox(height: Spacing.md),
          TextField(
            controller: _pw,
            focusNode: _pwFocus,
            obscureText: _obscure,
            // Shown, it would be ordinary text for the keyboard to learn.
            autocorrect: false,
            enableSuggestions: false,
            enabled: !_busy,
            autofillHints: const [AutofillHints.password],
            // Leaves the button in sight above the keyboard.
            scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 88),
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(AppIcons.locked),
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Show password' : 'Hide password',
                icon: Icon(
                    _obscure ? AppIcons.visibility : AppIcons.visibilityOff),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            onSubmitted: (_) => _submit(),
          ),
          AnimatedSize(
            duration: Motion.spatialFastTime,
            curve: Motion.settle,
            alignment: Alignment.topCenter,
            child: _error == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: Spacing.md),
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
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 52),
              // It says what is going on, so it stays readable.
              disabledBackgroundColor: scheme.secondaryContainer,
              disabledForegroundColor: scheme.onSecondaryContainer,
            ),
            child: _busy
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExpressiveLoader(
                          size: 20,
                          color: context.palette.tone(StatusTone.accent).ink),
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
                    child: Text(_slowHint!, style: context.text.bodySmall),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) => Reveal(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              // On one line on a phone too.
              child: Text('Sign in with your UCAM account',
                  style: MediaQuery.sizeOf(context).shortestSide <
                          Breakpoints.medium
                      ? context.text.titleLarge
                      : context.text.headlineSmall),
            ),
            const SizedBox(height: Spacing.xs),
            Text(
              'Use your student ID and your UCAM password.',
              style: context.text.bodyMedium
                  ?.copyWith(color: context.scheme.onSurfaceVariant),
            ),
          ],
        ),
      );
}

/// What happens to the password and the data, and whose app this is.
class _Promise extends StatelessWidget {
  const _Promise();

  @override
  Widget build(BuildContext context) => Reveal(
        index: 4,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(AppIcons.privacy,
                size: 20, color: context.palette.tone(StatusTone.accent).ink),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Text(
                'Your data is fetched live from your own UCAM account and is '
                'not kept on our servers. Your password is never saved. '
                'Open Campus is an independent, unofficial app.',
                style: context.text.bodySmall,
              ),
            ),
          ],
        ),
      );
}

/// What signing in leads to. Where there is room, it is said in words too.
class _Stage extends StatelessWidget {
  final Size size;
  const _Stage(this.size);

  @override
  Widget build(BuildContext context) {
    final ink = context.palette.tone(StatusTone.accent).onCard;
    final roomy = size.width >= 480 && size.height >= 420;
    final preview = LayoutBuilder(
        builder: (context, c) => DayPreview(c.biggest, week: true));
    if (!roomy) {
      return Padding(
        padding: EdgeInsets.all(size.height < 160
            ? Spacing.sm
            : size.height < 300
                ? Spacing.md
                : Spacing.xl),
        child: preview,
      );
    }
    return Padding(
      padding: EdgeInsets.all(size.width >= 900 ? 48 : Spacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Reveal(
            child: Text('A clearer way to use UCAM',
                style: (size.width >= 800
                        ? context.text.displayMedium
                        : context.text.displaySmall)
                    ?.copyWith(color: ink)),
          ),
          const SizedBox(height: Spacing.sm),
          Reveal(
            index: 1,
            child: Text(
                'Classes, marks, fees and GPA for UIU students, on your phone '
                'and on the web.',
                style: context.text.bodyLarge?.copyWith(color: ink)),
          ),
          const SizedBox(height: Spacing.xl),
          Expanded(child: preview),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/avatar.dart';
import '../../shared/widgets.dart';
import '../auth/auth_controller.dart';
import '../common/open_ucam.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/home_model.dart';
import 'settings_sections.dart';

/// Who is signed in, their details, and the settings.
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('This clears the saved data on this device.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Log out')),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(authControllerProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final home = ref.watch(homeProvider).dataOrNull;
    // Until the home page is there, the ID that was typed at sign-in. It is
    // empty after a restored session.
    final typed =
        auth is AuthSignedIn && auth.roll.isNotEmpty ? auth.roll : null;
    final danger = context.palette.tone(StatusTone.danger).ink;

    final account = RowGroup(
      title: 'Account',
      children: [
        ListRow(
          icon: AppIcons.password,
          title: 'Change password',
          subtitle: 'On UCAM',
          external: true,
          onTap: () => openUcam(context),
        ),
        ListRow(
          icon: AppIcons.logout,
          title: 'Log out',
          titleColor: danger,
          chevron: false,
          onTap: () => _logout(context, ref),
        ),
      ],
    );
    const privacy = InfoNote(
      icon: AppIcons.privacy,
      text: 'Your password is never saved. Our servers keep no copy of your '
          'data; the app saves your last view on this device only, and logging '
          'out clears it.',
    );

    return PageScaffold(
      title: 'Profile',
      body: TwoColumn(
        sideWidth: 420,
        main: Stacked(
          children: [
            Reveal(
              child: _Identity(
                name: home?.name ?? 'Student',
                roll: home?.roll ?? typed ?? '—',
                photo: ref.watch(avatarProvider).value,
              ),
            ),
            if (home != null && _Personal.has(home))
              Reveal(index: 1, child: _Personal(home)),
            Reveal(index: 2, child: account),
            const Reveal(index: 3, child: privacy),
          ],
        ),
        side: const Stacked(
          children: [
            Reveal(index: 1, child: AppearanceSection()),
            Reveal(index: 2, child: StorageSection()),
            Reveal(index: 3, child: ServerStatusSection()),
            Reveal(index: 4, child: AboutSection()),
          ],
        ),
      ),
    );
  }
}

class _Identity extends StatelessWidget {
  final String name;
  final String roll;
  final List<int>? photo;
  const _Identity({required this.name, required this.roll, this.photo});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final colors = context.palette.tone(StatusTone.accent);
    final ink = colors.onCard;
    return Panel(
      colors: colors,
      padding: const EdgeInsets.all(Spacing.xl),
      child: Row(
        children: [
          Container(
            width: 84,
            height: 84,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
                color: scheme.primary, shape: const CookieBorder()),
            child: Avatar(bytes: photo, radius: 32),
          ),
          const SizedBox(width: Spacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.headlineSmall?.copyWith(color: ink)),
                const SizedBox(height: Spacing.xxs),
                Text(roll,
                    style: context.text.bodyMedium
                        ?.copyWith(color: ink, fontFeatures: tabularFigures)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Personal extends StatelessWidget {
  final HomeSummary home;
  const _Personal(this.home);

  static List<(String, String)> _rows(HomeSummary home) => [
        for (final (label, value) in [
          ('Date of birth', home.dob),
          ('Blood group', home.bloodGroup),
          ('Phone', home.phone),
          ('Father', home.fatherName),
          ('Mother', home.motherName),
        ])
          if (value != null) (label, value),
      ];

  static bool has(HomeSummary home) => _rows(home).isNotEmpty;

  @override
  Widget build(BuildContext context) => Section(
        title: 'Personal details',
        child: Panel(
          child: Column(
            children: [
              for (final (label, value) in _rows(home))
                KeyValueRow(label: label, value: value),
            ],
          ),
        ),
      );
}

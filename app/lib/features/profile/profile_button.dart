import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/avatar.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import 'profile_page.dart';

/// The student's photo in the title bar, opening Profile. Only where the
/// navigation rail, which has it too, doesn't fit.
class ProfileButton extends ConsumerWidget {
  const ProfileButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      !Breakpoints.isCompact(context)
          ? const SizedBox.shrink()
          : IconButton(
              tooltip: 'Profile',
              onPressed: () => context.push(const ProfilePage()),
              icon: Avatar(bytes: ref.watch(avatarProvider).value, radius: 18),
            );
}

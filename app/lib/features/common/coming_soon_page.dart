import 'package:flutter/material.dart';

import '../../core/api/api_config.dart';
import '../../shared/widgets.dart';

/// Opens the UCAM portal, for what the app can't do itself.
Future<void> openUcam(BuildContext context) => openExternal(
    context, ApiConfig.ucamUrl,
    failure: 'Couldn’t open UCAM.');

/// Placeholder for a feature that isn't wired yet: a short message and a way
/// to do it on UCAM.
class ComingSoonPage extends StatelessWidget {
  final String title;
  final IconData icon;
  const ComingSoonPage({super.key, required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: title,
      body: Reveal(
        child: EmptyState(
          icon: icon,
          title: 'Not available in Open Campus yet',
          message:
              'This feature is still only on the UCAM portal. You can open it there.',
          actionLabel: 'Open UCAM',
          actionIcon: AppIcons.external,
          onAction: () => openUcam(context),
        ),
      ),
    );
  }
}

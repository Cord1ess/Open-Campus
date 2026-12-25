import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/advising_model.dart';
import '../common/course_names.dart';
import '../common/open_ucam.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';

/// The courses on offer for the next trimester, and which of them the student
/// already chose. Choosing itself happens on UCAM.
class AdvisingPage extends ConsumerWidget {
  const AdvisingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(
        title: 'Pre-advising',
        onRefresh: () => ref.refreshAll([advisingProvider]),
        body: ResourceView(
          provider: advisingProvider,
          loadingLabel: 'Loading the courses on offer…',
          errorTitle: 'Couldn’t load pre-advising',
          builder: _Content.new,
        ),
      );
}

class _Content extends StatelessWidget {
  final AdvisingData data;
  const _Content(this.data);

  static String _credits(double credits) =>
      '${credits.toStringAsFixed(credits % 1 == 0 ? 0 : 1)} cr';

  @override
  Widget build(BuildContext context) {
    final takenCodes = {
      for (final c in data.taken)
        if (c.code case final code?) normalizeCourseCode(code),
    };
    final open = [
      for (final c in data.offered)
        if (c.code == null ||
            !takenCodes.contains(normalizeCourseCode(c.code!)))
          c,
    ];
    final takenCredits =
        data.taken.fold<double>(0, (s, c) => s + (c.credit ?? 0));

    final note = InfoNote(
      tone: StatusTone.accent,
      icon: AppIcons.advising,
      title: 'Choose your courses on UCAM',
      text: 'Use this list to plan. Pre-advising itself can’t be done in the '
          'app.',
      action: FilledButton.icon(
        onPressed: () => openUcam(context),
        icon: const Icon(AppIcons.external, size: 18),
        label: const Text('Open UCAM'),
      ),
    );
    if (open.isEmpty && data.taken.isEmpty) {
      return Stacked(children: [
        const EmptyState(
          icon: AppIcons.advising,
          title: 'Nothing on offer right now',
          message: 'The courses appear here when pre-advising opens.',
        ),
        note,
      ]);
    }

    return TwoColumn(
      sideOnTop: true,
      side: Stacked(children: [
        Reveal(child: note),
        if (data.taken.isNotEmpty)
          Reveal(
            index: 1,
            child: RowGroup(
              title: 'You chose',
              trailing: Text(_credits(takenCredits)),
              children: [
                for (final c in data.taken)
                  RowFrame(
                    trailing: Icon(AppIcons.check,
                        size: 20,
                        color: context.palette.tone(StatusTone.success).ink),
                    child: _name(c),
                  ),
              ],
            ),
          ),
      ]),
      main: open.isEmpty
          ? const SizedBox()
          : Reveal(
              index: 2,
              child: RowGroup(
                title: 'On offer',
                trailing: Text('${open.length}'),
                children: [
                  for (final c in open)
                    RowFrame(
                      trailing: c.mandatory
                          ? const StatusBadge('Required',
                              tone: StatusTone.accent)
                          : null,
                      child: _name(c),
                    ),
                ],
              ),
            ),
    );
  }

  static Widget _name(OfferedCourse c) => CourseName(
        code: c.code ?? '—',
        title: c.title,
        extra: [
          if (c.credit case final credit?) _credits(credit),
          if (c.offeredTrimester case final term? when term.isNotEmpty) term,
        ].join(' · '),
      );
}

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'faculty_model.dart';

/// The search field above a list of teachers.
class TeacherSearch extends StatefulWidget {
  final ValueChanged<String> onChanged;
  final bool autofocus;
  const TeacherSearch(
      {super.key, required this.onChanged, this.autofocus = false});

  @override
  State<TeacherSearch> createState() => _TeacherSearchState();
}

class _TeacherSearchState extends State<TeacherSearch> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {});
    widget.onChanged(_text.text.trim());
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _text,
        autofocus: widget.autofocus,
        textInputAction: TextInputAction.search,
        onChanged: (_) => _changed(),
        decoration: InputDecoration(
          hintText: 'Name or initials',
          prefixIcon: const Icon(AppIcons.search),
          suffixIcon: _text.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(AppIcons.clear),
                  tooltip: 'Clear',
                  onPressed: () {
                    _text.clear();
                    _changed();
                  },
                ),
        ),
      );
}

/// The teachers that match [query], a few at a time.
class TeacherList extends StatelessWidget {
  final FacultyData faculty;
  final String query;
  final Widget Function(FacultyMember teacher) itemBuilder;
  const TeacherList({
    super.key,
    required this.faculty,
    required this.query,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    if (faculty.teachers.isEmpty) {
      return const EmptyState(
        icon: AppIcons.faculty,
        title: 'No schedules yet',
        message: 'UIU hasn’t published this trimester’s faculty schedules.',
      );
    }
    final shown = query.isEmpty
        ? faculty.teachers
        : [
            for (final t in faculty.teachers)
              if (t.matches(query)) t
          ];
    if (shown.isEmpty) {
      return EmptyState(
        icon: AppIcons.search,
        tone: StatusTone.neutral,
        title: 'No matches',
        message: 'No teacher matches “$query”.',
        compact: true,
      );
    }
    return LazyColumn(
      contents: query,
      chunk: 20,
      gap: groupGap,
      itemCount: shown.length,
      itemBuilder: (_, i) => GroupSlot(
          index: i, count: shown.length, child: itemBuilder(shown[i])),
    );
  }
}

/// A teacher's initials on the colour of other people.
class TeacherTile extends StatelessWidget {
  final String initials;
  final double size;
  const TeacherTile(this.initials, {super.key, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final colors = context.palette.tone(StatusTone.info);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(4),
        decoration:
            BoxDecoration(color: colors.container, shape: BoxShape.circle),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(initials,
              style: context.text.labelMedium
                  ?.copyWith(color: colors.onContainer)),
        ),
      ),
    );
  }
}

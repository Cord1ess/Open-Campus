import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/uiu_notices_model.dart';
import '../dashboard/dashboard_controller.dart';

/// The university's public notices, from uiu.ac.bd. Each opens on the website.
class NoticesPage extends ConsumerStatefulWidget {
  const NoticesPage({super.key});

  @override
  ConsumerState<NoticesPage> createState() => _NoticesPageState();
}

class _NoticesPageState extends ConsumerState<NoticesPage> {
  final _scroll = ScrollController();
  int _page = 1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show(int page) {
    setState(() => _page = page);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final provider = uiuNoticesProvider(_page);
    return PageScaffold(
      title: 'Notices',
      maxWidth: Breakpoints.readingMaxWidth,
      controller: _scroll,
      onRefresh: () async => ref.invalidate(provider),
      body: AnimatedSwitcher(
        duration: Motion.effectsTime,
        child: ref.watch(provider).when(
              loading: () => const LoadingState(label: 'Loading notices…'),
              error: (e, _) => ErrorState(
                title: 'Couldn’t load notices',
                message: '$e',
                onRetry: () => ref.invalidate(provider),
              ),
              data: (data) => data.notices.isEmpty
                  ? const EmptyState(
                      icon: AppIcons.notices, title: 'No notices')
                  : _list(data),
            ),
      ),
    );
  }

  Widget _list(UiuNoticesData data) => Stacked(
        key: ValueKey(data.page),
        gap: Spacing.lg,
        children: [
          RowGroup(
            title: 'From uiu.ac.bd',
            children: [
              for (final (i, n) in data.notices.indexed)
                Reveal(
                  index: Reveal.firstScreen(i),
                  child: ListRow(
                    title: n.title,
                    subtitle: n.dateText,
                    external: true,
                    onTap: () => openExternal(context, n.url,
                        failure: 'Couldn’t open the notice.'),
                  ),
                ),
            ],
          ),
          Row(
            children: [
              IconButton.filledTonal(
                tooltip: 'Newer',
                onPressed: _page > 1 ? () => _show(_page - 1) : null,
                icon: const Icon(AppIcons.chevronLeft),
              ),
              Expanded(
                child: Text('Page ${data.page} of ${data.totalPages}',
                    textAlign: TextAlign.center,
                    style: context.text.labelMedium
                        ?.copyWith(fontFeatures: tabularFigures)),
              ),
              IconButton.filledTonal(
                tooltip: 'Older',
                onPressed:
                    _page < data.totalPages ? () => _show(_page + 1) : null,
                icon: const Icon(AppIcons.chevron),
              ),
            ],
          ),
        ],
      );
}

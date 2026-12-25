import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/widgets.dart';
import 'dashboard_controller.dart';

/// Loads [provider] when it first appears and shows its state: a loader, an
/// error with a retry, or [builder] with the data. Cached data gets a
/// [FreshnessLine] above it, which says why if a refresh failed.
class ResourceView<T> extends ConsumerStatefulWidget {
  final ResourceProvider<T> provider;
  final Widget Function(T data) builder;
  final String? loadingLabel;
  final String errorTitle;
  final bool showFreshness;

  const ResourceView({
    super.key,
    required this.provider,
    required this.builder,
    this.loadingLabel,
    this.errorTitle = 'Couldn’t load',
    this.showFreshness = true,
  });

  @override
  ConsumerState<ResourceView<T>> createState() => _ResourceViewState<T>();
}

class _ResourceViewState<T> extends ConsumerState<ResourceView<T>> {
  @override
  void initState() {
    super.initState();
    ref.ensureLoaded([widget.provider]);
  }

  @override
  Widget build(BuildContext context) {
    void retry() => ref.refreshAll([widget.provider]);
    return switch (ref.watch(widget.provider)) {
      ResLoading<T>() => LoadingState(label: widget.loadingLabel),
      ResError<T>(:final message) =>
        ErrorState(title: widget.errorTitle, message: message, onRetry: retry),
      ResData<T>(:final loaded, :final staleReason) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.showFreshness && loaded.freshness == Freshness.cached)
              FreshnessLine(
                at: loaded.syncedAt,
                error: staleReason,
                onRetry: staleReason != null ? retry : null,
              ),
            widget.builder(loaded.data),
          ],
        ),
    };
  }
}

extension LoadResources on WidgetRef {
  /// For initState: loads what isn't loaded yet, after the first frame.
  void ensureLoaded(List<ResourceProvider<Object?>> providers) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      for (final p in providers) {
        read(p.notifier).ensureLoaded();
      }
    });
  }

  /// For pull-to-refresh and retry buttons: always asks the server.
  Future<void> refreshAll(List<ResourceProvider<Object?>> providers) =>
      Future.wait(
          [for (final p in providers) read(p.notifier).load(force: true)]);
}

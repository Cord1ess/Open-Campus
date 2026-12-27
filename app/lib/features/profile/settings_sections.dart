import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/app_info.dart';
import '../../core/cache/local_cache.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../../shared/widgets.dart';
import '../common/open_ucam.dart';

/// Reusable settings blocks shared by the Profile page (signed in) and the
/// login-screen Settings page (signed out). Each owns its own behaviour.

// ---------------------------------------------------------------------------
// Appearance
// ---------------------------------------------------------------------------

/// Accent colour swatches + Light / Dark / Black mode.
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(themeControllerProvider);
    final controller = ref.read(themeControllerProvider.notifier);
    return Section(
      title: 'Appearance',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Accent', style: context.text.labelMedium),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.md,
            runSpacing: Spacing.md,
            children: [
              for (final (name, color) in SeedSwatches.all)
                _Swatch(
                  name: name,
                  color: color,
                  brand: color.toARGB32() == SeedSwatches.custom.toARGB32(),
                  selected: prefs.seed.toARGB32() == color.toARGB32(),
                  onTap: () => controller.setSeed(color),
                ),
            ],
          ),
          const SizedBox(height: Spacing.lg),
          Text('Theme', style: context.text.labelMedium),
          const SizedBox(height: Spacing.sm),
          SegmentedControl<AppThemeMode>(
            value: prefs.mode,
            onChanged: controller.setMode,
            options: const [
              SegmentOption(AppThemeMode.light, 'Light', icon: AppIcons.light),
              SegmentOption(AppThemeMode.dark, 'Dark', icon: AppIcons.dark),
              SegmentOption(AppThemeMode.black, 'Black', icon: AppIcons.black),
            ],
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  final String name;
  final Color color;
  final bool brand;
  final bool selected;
  final VoidCallback onTap;
  const _Swatch({
    required this.name,
    required this.color,
    required this.brand,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    const size = 32.0;
    // The brand swatch is half orange / half blue, drawn as two clipped halves.
    final fill = brand
        ? Row(children: [
            Expanded(child: Container(color: AppColors.orange)),
            Expanded(child: Container(color: AppColors.blue)),
          ])
        : Container(color: color);
    return Semantics(
      button: true,
      selected: selected,
      label: '$name accent',
      child: Tooltip(
        message: name,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: size + 8,
            height: size + 8,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? scheme.onSurface : Colors.transparent,
                width: 2,
              ),
            ),
            child: ClipOval(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  fill,
                  if (selected)
                    Center(
                      child:
                          Icon(AppIcons.check, size: 18, color: onColor(color)),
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

// ---------------------------------------------------------------------------
// Storage
// ---------------------------------------------------------------------------

/// What is cached on this device, with a confirm-then-clear action.
class StorageSection extends ConsumerStatefulWidget {
  const StorageSection({super.key});

  @override
  ConsumerState<StorageSection> createState() => _StorageSectionState();
}

class _StorageSectionState extends ConsumerState<StorageSection> {
  CacheSummary? _cache;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await ref.read(localCacheProvider).summary();
    if (mounted) setState(() => _cache = s);
  }

  Future<void> _clear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear saved data?'),
        content: const Text(
          'This removes the saved copy of your data from this device. Your '
          'information stays safe in UCAM and will be fetched again next time '
          'you open the app or pull to refresh.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Clear')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _clearing = true);
    await ref.read(localCacheProvider).clearAll();
    await _load();
    if (mounted) {
      setState(() => _clearing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved data cleared.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cache = _cache;
    final empty = cache == null || cache.isEmpty;
    String summary;
    if (cache == null) {
      summary = 'Checking…';
    } else if (cache.isEmpty) {
      summary = 'Nothing yet';
    } else {
      final kb = cache.bytes / 1024;
      final size =
          kb < 1 ? '<1 KB' : '${kb.toStringAsFixed(kb < 10 ? 1 : 0)} KB';
      final synced = cache.lastSynced != null
          ? FreshnessLine.ago(cache.lastSynced!)
          : 'unknown';
      summary = '$size · updated $synced';
    }
    return RowGroup(
      title: 'Saved on this device',
      children: [
        ListRow(
          icon: AppIcons.storage,
          title: summary,
          subtitle: kIsWeb
              ? 'In this tab only. The server keeps nothing.'
              : 'So the app opens at once. The server keeps nothing.',
          subtitleLines: 2,
          trailing: TextButton(
            onPressed: empty || _clearing ? null : _clear,
            child: Text(_clearing ? 'Clearing…' : 'Clear'),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Server status
// ---------------------------------------------------------------------------

/// Live backend status with a re-check action.
class ServerStatusSection extends ConsumerStatefulWidget {
  const ServerStatusSection({super.key});

  @override
  ConsumerState<ServerStatusSection> createState() =>
      _ServerStatusSectionState();
}

class _ServerStatusSectionState extends ConsumerState<ServerStatusSection> {
  ServerStatus? _status;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _ping();
  }

  Future<void> _ping() async {
    setState(() => _checking = true);
    final s = await ref.read(apiClientProvider).healthCheck();
    if (mounted) {
      setState(() {
        _status = s;
        _checking = false;
      });
    }
  }

  (StatusTone, String, String) _present() {
    final s = _status;
    if (_checking) {
      return (
        StatusTone.neutral,
        'Checking…',
        'Pinging the server (a sleeping free-tier server can take up to a minute).'
      );
    }
    switch (s?.state) {
      case ServerState.online:
        return (
          StatusTone.success,
          'Online',
          'Responding normally${s?.latencyMs != null ? ' · ${s!.latencyMs} ms' : ''}.'
        );
      case ServerState.waking:
        return (
          StatusTone.warning,
          'Waking up',
          'The free-tier server is starting. Give it a minute, then retry.'
        );
      case ServerState.offline:
      default:
        return (
          StatusTone.danger,
          'Unreachable',
          'Couldn’t reach the server. Check your connection and retry.'
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final (tone, label, detail) = _present();
    final ink = context.palette.tone(tone).ink;
    return RowGroup(
      title: 'Server',
      children: [
        ListRow(
          leading: SizedBox(
            width: 24,
            child: Center(
              child: StatusDot(ink, size: 10),
            ),
          ),
          title: label,
          titleColor: tone == StatusTone.neutral ? null : ink,
          subtitle: detail,
          subtitleLines: 2,
          chevron: false,
          trailing: _checking
              ? const ExpressiveLoader(size: 22)
              : IconButton(
                  onPressed: _ping,
                  tooltip: 'Re-check',
                  icon: const Icon(AppIcons.refresh),
                ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// About
// ---------------------------------------------------------------------------

/// Version, links, and what this app is.
class AboutSection extends StatelessWidget {
  const AboutSection({super.key});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowGroup(
            title: 'About',
            children: [
              ListRow(
                icon: AppIcons.update,
                title: 'Check for updates',
                subtitle: 'You have version ${AppInfo.version}',
                external: true,
                onTap: () => openExternal(context, AppInfo.releasesUrl),
              ),
              ListRow(
                icon: AppIcons.report,
                title: 'Report a problem',
                subtitle: 'Public, on GitHub: leave out your ID and marks',
                subtitleLines: 2,
                external: true,
                onTap: () => openExternal(context, AppInfo.reportUrl),
              ),
              ListRow(
                icon: AppIcons.code,
                title: 'Source code',
                external: true,
                onTap: () => openExternal(context, AppInfo.repoUrl),
              ),
              ListRow(
                icon: AppIcons.link,
                title: 'UCAM portal',
                external: true,
                onTap: () => openUcam(context),
              ),
            ],
          ),
          const SizedBox(height: Spacing.md),
          Text(
            'Open Campus is an independent, unofficial companion for the UCAM '
            'student portal. It is not affiliated with or endorsed by the '
            'university. All names and marks belong to their owners.',
            style: context.text.bodySmall,
          ),
        ],
      );
}

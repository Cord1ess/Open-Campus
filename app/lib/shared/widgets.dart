/// Barrel for the design-system widgets. Import this one file from a screen.
library;

export '../core/theme/motion.dart'
    show CountUp, PressScale, PushPage, Reveal, appRoute, reduceMotion;
export 'app_icons.dart';
export 'check_mark.dart';
export 'choice_menu.dart';
export 'dates.dart';
export 'expressive_shape.dart';
export 'group.dart';
export 'info_note.dart';
export 'lazy_column.dart';
export 'list_row.dart';
export 'listed.dart';
export 'money.dart';
export 'month_calendar.dart';
export 'now.dart';
export 'open_external.dart';
export 'page_scaffold.dart';
export 'pane.dart';
export 'responsive.dart';
export 'secret_value.dart';
export 'segmented_control.dart';
export 'stat_block.dart';
export 'states.dart';
export 'status_badge.dart';
export 'trend_chart.dart';
export 'wavy_progress.dart';
export 'week_calendar.dart';

/// Freshness state for a resource (live vs. on-device copy).
enum Freshness { live, cached }

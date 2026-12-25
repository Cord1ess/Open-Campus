/// Barrel for the design-system widgets. Import this one file from a screen.
library;

export '../core/theme/motion.dart'
    show
        CountUp,
        IdleSpin,
        LiveDot,
        PressScale,
        PushPage,
        Reveal,
        appRoute,
        reduceMotion;
export 'app_icons.dart';
export 'charts.dart';
export 'dates.dart';
export 'expressive_shape.dart';
export 'info_note.dart';
export 'lazy_column.dart';
export 'list_row.dart';
export 'money.dart';
export 'now.dart';
export 'open_external.dart';
export 'page_scaffold.dart';
export 'responsive.dart';
export 'secret_value.dart';
export 'segmented_control.dart';
export 'simple_table.dart';
export 'stat_block.dart';
export 'states.dart';
export 'status_badge.dart';

/// Freshness state for a resource (live vs. on-device copy).
enum Freshness { live, cached }

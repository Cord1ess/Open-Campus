import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';

/// What happens to the user's password on this device, for the sign-in, first
/// run and profile texts.
final passwordNoteProvider = Provider((ref) => ref
        .watch(canSavePasswordProvider)
    ? 'Your password is only saved on this device, and only if you choose to '
        'stay signed in.'
    : 'Your password is never saved.');

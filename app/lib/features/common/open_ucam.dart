import 'package:flutter/widgets.dart';

import '../../core/api/api_config.dart';
import '../../shared/open_external.dart';

/// Opens UCAM itself, for what can only be done there.
Future<void> openUcam(BuildContext context) => openExternal(
    context, ApiConfig.ucamUrl,
    failure: 'Couldn’t open UCAM.');

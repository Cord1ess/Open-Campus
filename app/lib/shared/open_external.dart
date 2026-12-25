import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens [url] outside the app and shows [failure] when that isn't possible.
///
/// Many links come from scraped pages, so only the [schemes] a caller expects
/// are followed: web links unless it asks for something else.
Future<void> openExternal(
  BuildContext context,
  String url, {
  String failure = 'Could not open the link.',
  Set<String> schemes = const {'https', 'http'},
}) async {
  var opened = false;
  final uri = Uri.tryParse(url.trim());
  if (uri != null && schemes.contains(uri.scheme)) {
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {/* no app can handle it */}
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(failure)));
  }
}

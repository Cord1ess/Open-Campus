import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the platform's URL handling and returns the list that opened
/// URLs end up in.
List<String> fakeUrlLauncher(WidgetTester tester, {bool works = true}) {
  final opened = <String>[];
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    if (call.method == 'launch' && works) {
      opened.add((call.arguments as Map)['url'] as String);
    }
    return works;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return opened;
}

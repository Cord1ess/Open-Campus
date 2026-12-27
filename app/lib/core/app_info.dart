import 'package:flutter/foundation.dart';

/// Static app metadata shown on the About page. Keep [version] in sync with
/// pubspec.yaml on each release.
class AppInfo {
  static const name = 'Open Campus';
  static const version = '2.7.0';

  /// Public source / releases. Update-checking and "what's new" point here.
  static const repoUrl = 'https://github.com/Cord1ess/Open-Campus';
  static const releasesUrl = 'https://github.com/Cord1ess/Open-Campus/releases';

  /// The form in .github/ISSUE_TEMPLATE/problem.yml. It is given the version and
  /// nothing about the student.
  static const reportUrl = '$repoUrl/issues/new?template=problem.yml'
      '&version=$version%20${kIsWeb ? 'website' : 'app'}';
}

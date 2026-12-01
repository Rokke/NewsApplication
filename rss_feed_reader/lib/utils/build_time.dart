import 'dart:io';

import 'package:path/path.dart' as p;

/// Approximate build time of the running app: when the compiled Dart code
/// (`data/app.so` next to the exe, release/profile builds) was last written,
/// else the exe's own modified time. The exe is not relinked when only Dart
/// code changed, so `app.so` is the better clue. Null when neither is there.
DateTime? approximateBuildTime([String? executable]) {
  final exe = executable ?? Platform.resolvedExecutable;
  for (final path in [p.join(p.dirname(exe), 'data', 'app.so'), exe]) {
    try {
      final file = File(path);
      if (file.existsSync()) return file.lastModifiedSync();
    } catch (_) {}
  }
  return null;
}

/// `2026-12-01 19:04` in local time.
String formatBuildTime(DateTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  final t = time.toLocal();
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

/// Tooltip text for the version number in the app bar.
String buildTimeTooltip([String? executable]) {
  final time = approximateBuildTime(executable);
  return time == null ? 'Byggetid ukjent' : 'Bygget ${formatBuildTime(time)}';
}

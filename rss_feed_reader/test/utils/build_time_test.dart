import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rss_feed_reader/utils/build_time.dart';

void main() {
  late Directory dir;
  late String exe;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('build_time_test');
    exe = p.join(dir.path, 'rss_feed_reader.exe');
    File(exe).writeAsStringSync('exe');
    File(exe).setLastModifiedSync(DateTime(2026, 1, 2, 3, 4));
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('uses the exe when there is no app.so', () {
    expect(approximateBuildTime(exe), DateTime(2026, 1, 2, 3, 4));
    expect(buildTimeTooltip(exe), 'Bygget 2026-01-02 03:04');
  });

  test('prefers data/app.so over the exe', () {
    final so = File(p.join(dir.path, 'data', 'app.so'))..createSync(recursive: true);
    so.setLastModifiedSync(DateTime(2026, 12, 1, 19, 5));
    expect(approximateBuildTime(exe), DateTime(2026, 12, 1, 19, 5));
  });

  test('unknown when nothing is there', () {
    expect(approximateBuildTime(p.join(dir.path, 'missing.exe')), isNull);
    expect(buildTimeTooltip(p.join(dir.path, 'missing.exe')), 'Byggetid ukjent');
  });
}

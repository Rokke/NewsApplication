import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rss_feed_reader/providers/config_provider.dart';
import 'package:rss_feed_reader/utils/app_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_window.dart';

void main() {
  late FakeWindow window;
  late ApplicationConfiguration config;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'windowSize': '900.0,1024.0', 'windowPosition': '10.0,10.0'});
    config = ApplicationConfiguration();
    await config.initialize();
    AppWindow.debugUse(window = FakeWindow());
  });
  tearDown(() => AppWindow.debugUse(null));

  Future<(String?, String?)> saved() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString('windowSize'), prefs.getString('windowPosition'));
  }

  testWidgets('a move and resize are saved after the wait', (tester) async {
    window.fakePosition = const Offset(200, 50);
    window.fakeSize = const Size(800, 600);
    config.checkWindowSize();
    await tester.pump(const Duration(milliseconds: 900));
    expect(await saved(), ('900.0,1024.0', '10.0,10.0'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(await saved(), ('800.0,600.0', '200.0,50.0'));
  });

  testWidgets('maximized and minimized bounds are not saved', (tester) async {
    window.fakePosition = const Offset(-32000, -32000);
    window.maximized = true;
    config.checkWindowSize();
    window.maximized = false;
    window.minimized = true;
    config.checkWindowSize();
    await tester.pump(const Duration(seconds: 2));
    expect(await saved(), ('900.0,1024.0', '10.0,10.0'));
    expect(config.windowPosition, const Offset(10, 10));
  });
}

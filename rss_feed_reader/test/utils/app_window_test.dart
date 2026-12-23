import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rss_feed_reader/utils/app_window.dart';
import 'package:window_manager/window_manager.dart';

import '../helpers/fake_window.dart';

void main() {
  late FakeWindow window;
  final events = <AppWindowEvent>[];

  setUp(() {
    events.clear();
    window = FakeWindow();
    AppWindow.debugUse(window);
    AppWindow.addListener(events.add);
  });
  tearDown(() {
    AppWindow.removeListener(events.add);
    AppWindow.debugUse(null);
  });

  void minimize() {
    window.minimized = true;
    window.fire(const WindowMinimizedEvent(windowId: 1));
  }

  void maximize() {
    window.minimized = false;
    window.maximized = true;
    window.fire(const WindowMaximizedEvent(windowId: 1));
  }

  void restore({bool maximized = false}) {
    window.minimized = false;
    window.maximized = maximized;
    window.fire(const WindowRestoredEvent(windowId: 1));
  }

  test('restored after minimize is a restore', () {
    minimize();
    restore();
    expect(events, [AppWindowEvent.minimize, AppWindowEvent.restore]);
  });

  test('restored after maximize is an unmaximize', () {
    maximize();
    restore();
    expect(events, [AppWindowEvent.maximize, AppWindowEvent.unmaximize]);
  });

  test('a window minimized while maximized comes back maximized', () {
    maximize();
    minimize();
    restore(maximized: true);
    maximize();
    restore();
    expect(events, [
      AppWindowEvent.maximize,
      AppWindowEvent.minimize,
      AppWindowEvent.restore,
      AppWindowEvent.maximize,
      AppWindowEvent.unmaximize,
    ]);
  });

  test('a window already maximized when the listener is added can unmaximize', () {
    AppWindow.debugUse(window = FakeWindow()..maximized = true);
    restore();
    expect(events, [AppWindowEvent.unmaximize]);
  });

  test('a removed listener gets nothing', () {
    AppWindow.removeListener(events.add);
    expect(window.hasListener, isFalse);
    minimize();
    expect(events, isEmpty);
  });

  test('without a window every call does nothing', () {
    AppWindow.debugUse(null);
    AppWindow.prepare(size: const Size(1, 1), position: Offset.zero);
    AppWindow.startDragging();
    AppWindow.close();
    expect(AppWindow.size, isNull);
    expect(AppWindow.position, isNull);
    expect(AppWindow.isMaximized || AppWindow.isMinimized, isFalse);
  });
}

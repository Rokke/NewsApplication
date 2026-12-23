import 'dart:async';
import 'dart:ui' as ui;

import 'package:window_manager/window_manager.dart';

/// A native window in Dart only; nothing opens.
class FakeWindow extends Window {
  FakeWindow() : super.borrowed(0);

  bool minimized = false, maximized = false;
  ui.Size fakeSize = const ui.Size(900, 1024);
  ui.Offset fakePosition = const ui.Offset(10, 10);
  FutureOr<void> Function(WindowEvent)? _callback;

  @override
  bool get isMinimized => minimized;
  @override
  bool get isMaximized => maximized;
  @override
  get size => fakeSize.toNative();
  @override
  get position => fakePosition.toNative();

  @override
  ListenerId addListener(FutureOr<void> Function(WindowEvent) callback) {
    _callback = callback;
    return 1;
  }

  @override
  bool removeListener(ListenerId listenerId) {
    _callback = null;
    return true;
  }

  bool get hasListener => _callback != null;
  void fire(WindowEvent event) => _callback?.call(event);
}

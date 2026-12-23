import 'dart:ffi' show Pointer;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:window_manager/window_manager.dart';

enum AppWindowEvent { focus, blur, minimize, restore, maximize, unmaximize, moved, resized, enterFullScreen, leaveFullScreen, close }

typedef AppWindowListener = void Function(AppWindowEvent event);

/// The app's one native window. Until [bind] has found it (and in tests and on
/// other platforms, where nothing binds it) every call does nothing.
class AppWindow {
  static final _log = Logger('AppWindow');
  static const _channel = MethodChannel('rss_feed_reader/power');
  static const _bindTimeout = Duration(seconds: 2);

  /// Kept for the app's lifetime: the native events stop when it is garbage collected.
  static Window? _window;
  static ListenerId? _nativeListener;
  static final _listeners = <AppWindowListener>[];
  static bool _wasMinimized = false, _wasMaximized = false;

  /// Finds the window by the handle from the Windows runner
  /// (`windows/runner/display_watch.cpp`), as it is still hidden at start-up.
  /// `WindowManager.getCurrent()` takes any hidden window with a title then,
  /// also one of the process's input method windows, so it is only the fallback.
  static Future<void> bind() async {
    try {
      final handle = await _channel.invokeMethod<int>('windowHandle').timeout(_bindTimeout);
      if (handle != null && handle != 0) _window = Window.createWithNativeWindow(Pointer.fromAddress(handle));
    } catch (err, stack) {
      _log.warning('bind()-no window handle from the runner', err, stack);
    }
    if (_window == null) {
      _window = WindowManager.instance.getCurrent();
      _log.warning('bind()-fallback to the current window, found: ${_window != null}');
    }
  }

  @visibleForTesting
  static void debugUse(Window? window) {
    _detach();
    _window = window;
    if (_listeners.isNotEmpty) _attach();
  }

  /// Hides the title bar and places the window, before it is first shown.
  static void prepare({required Size size, required Offset position}) {
    final window = _window;
    if (window == null) return;
    window.titleBarStyle = TitleBarStyle.hidden;
    window.isWindowControlButtonsVisible = false;
    window.setSize(size.toNative(), false);
    window.position = position.toNative();
  }

  static bool get isMaximized => _window?.isMaximized ?? false;
  static bool get isMinimized => _window?.isMinimized ?? false;
  static Size? get size => _window?.size.toSize();
  static Offset? get position => _window?.position.toOffset();

  static void startDragging() => _window?.startDragging();
  static void close() => _window?.close();

  static void addListener(AppWindowListener listener) {
    _listeners.add(listener);
    _attach();
  }

  static void removeListener(AppWindowListener listener) {
    _listeners.remove(listener);
    if (_listeners.isEmpty) _detach();
  }

  static void _attach() {
    final window = _window;
    if (window == null || _nativeListener != null) return;
    _wasMinimized = window.isMinimized;
    _wasMaximized = window.isMaximized;
    _nativeListener = window.addListener(_onNativeEvent);
  }

  static void _detach() {
    final listener = _nativeListener;
    if (listener != null) _window?.removeListener(listener);
    _nativeListener = null;
  }

  static void _onNativeEvent(WindowEvent event) {
    final appEvent = _translate(event);
    if (appEvent == null) return;
    for (final listener in List.of(_listeners)) {
      listener(appEvent);
    }
  }

  static AppWindowEvent? _translate(WindowEvent event) {
    switch (event) {
      case WindowFocusedEvent():
        return AppWindowEvent.focus;
      case WindowBlurredEvent():
        return AppWindowEvent.blur;
      case WindowMinimizedEvent():
        _wasMinimized = true;
        return AppWindowEvent.minimize;
      case WindowMaximizedEvent():
        _wasMinimized = false;
        _wasMaximized = true;
        return AppWindowEvent.maximize;
      case WindowRestoredEvent():
        // Sent both for "no longer minimized" and "no longer maximized"
        final unmaximized = !_wasMinimized && _wasMaximized && !isMaximized;
        _wasMinimized = false;
        _wasMaximized = isMaximized;
        return unmaximized ? AppWindowEvent.unmaximize : AppWindowEvent.restore;
      case WindowMovedEvent():
        return AppWindowEvent.moved;
      case WindowResizedEvent():
        return AppWindowEvent.resized;
      case WindowEnteredFullScreenEvent():
        return AppWindowEvent.enterFullScreen;
      case WindowExitedFullScreenEvent():
        return AppWindowEvent.leaveFullScreen;
      case WindowCloseRequestedEvent():
        return AppWindowEvent.close;
      default:
        return null;
    }
  }
}

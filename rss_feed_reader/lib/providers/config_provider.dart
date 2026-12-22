// window_manager's legacy.dart is its 0.5 API, a deprecated bridge that finds the still hidden start-up window; the native API doesn't.
// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/legacy.dart';

final providerConfig = ChangeNotifierProvider<ApplicationConfiguration>((ref) => throw Exception('Must be existing ApplicationConfiguration()'));

class ApplicationConfiguration extends ChangeNotifier {
  final _log = Logger('ApplicationConfiguration');
  static const defaultLogDirectory = r'D:\Temp\logs\rss_feed_reader';
  late String socketServerInternal, socketServerExternal, socketSecret;

  /// Folder for the rotating log files. Takes effect on the next start.
  late String logDirectory;

  /// Folder for data files such as the IP blocklist. Stored under the old
  /// `logFilepath` key, which used to hold both the log and these files.
  late String dataFilepath;
  late Size _windowSize;
  late Offset _windowPosition;
  late double _firstPercentage;
  int _lastWindowOffsetChange = 0, _lastPercentageChange = 0;
  ApplicationConfiguration();
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    socketServerInternal = prefs.getString('socketInternal') ?? '';
    socketServerExternal = prefs.getString('socketExternal') ?? '';
    socketSecret = prefs.getString('socketSecret') ?? '';
    final size = prefs.getString('windowSize');
    _windowSize = size != null ? Size(double.parse(size.split(',')[0]), double.parse(size.split(',')[1])) : Size(900, 1024);
    final position = prefs.getString('windowPosition');
    _windowPosition = position != null ? Offset(double.parse(position.split(',')[0]), double.parse(position.split(',')[1])) : Offset(10, 10);
    _firstPercentage = prefs.getDouble('firstPercentage') ?? 0.5;
    logDirectory = prefs.getString('logDirectory') ?? defaultLogDirectory;
    dataFilepath = prefs.getString('logFilepath') ?? (kDebugMode ? 'D:\\Temp' : '');
  }

  Size get windowSize => _windowSize;
  Offset get windowPosition => _windowPosition;
  List<double> get percentages => [_firstPercentage, 1 - _firstPercentage];
  Future<void> updateSettings({String? socketServerInternal, String? socketServerExternal, String? socketSecret, String? logDirectory, String? dataFilepath}) async {
    final prefs = await SharedPreferences.getInstance();
    if (socketServerInternal != null && socketServerInternal != this.socketServerInternal) prefs.setString('socketInternal', this.socketServerInternal = socketServerInternal);
    if (socketServerExternal != null && socketServerExternal != this.socketServerExternal) prefs.setString('socketExternal', this.socketServerExternal = socketServerExternal);
    if (socketSecret != null && socketSecret != this.socketSecret) prefs.setString('socketSecret', this.socketSecret = socketSecret);
    if (logDirectory != null && logDirectory != this.logDirectory) prefs.setString('logDirectory', this.logDirectory = logDirectory);
    if (dataFilepath != null && dataFilepath != this.dataFilepath) prefs.setString('logFilepath', this.dataFilepath = dataFilepath);
    _log.info('updateSettings(): $this');
    notifyListeners();
  }

  // Future<void> updateWindowSize(Size size) async {
  //   final prefs = await SharedPreferences.getInstance();
  //   prefs.setString('windowSize', '${size.width},${size.height}');
  //   _windowSize = size;
  // }
  Future<void> updatePercentage(double percentage) async {
    _firstPercentage = percentage;
    final myChange = _lastPercentageChange = DateTime.now().millisecondsSinceEpoch;
    Future.delayed(Duration(seconds: 2), () async {
      if (_lastPercentageChange == myChange) {
        final prefs = await SharedPreferences.getInstance();
        prefs.setDouble('firstPercentage', _firstPercentage);
        _log.info('updatePercentage($percentage)');
      }
    });
  }

  void checkWindowSize() {
    if (!kIsWeb && Platform.isWindows) {
      () async {
        // The bridge reports maximizing and minimizing as a move and resize too; those bounds must not replace the user's own
        if (await windowManager.isMaximized() || await windowManager.isMinimized()) return;
        final currentSize = await windowManager.getSize();
        final currentPosition = await windowManager.getPosition();
        bool hasChanged = false;
        if (_windowSize != currentSize) {
          _windowSize = currentSize;
          hasChanged = true;
        }
        if (_windowPosition != currentPosition) {
          _windowPosition = currentPosition;
          hasChanged = true;
        }
        if (hasChanged) {
          final myChangeTime = _lastWindowOffsetChange = DateTime.now().millisecondsSinceEpoch;
          Future.delayed(Duration(seconds: 1), () async {
            if (myChangeTime == _lastWindowOffsetChange) {
              final prefs = await SharedPreferences.getInstance();
              prefs.setString('windowSize', '${_windowSize.width},${_windowSize.height}');
              prefs.setString('windowPosition', '${_windowPosition.dx},${_windowPosition.dy}');
              // Size and Offset print as "Instance of ..." in release builds.
              _log.info('checkWindowSize()-Saving window size: ${_windowSize.width}x${_windowSize.height}, position: ${_windowPosition.dx},${_windowPosition.dy}');
            }
          });
        }
      }();
    }
  }

  @override
  String toString() => 'ApplicationConfiguration($socketServerInternal,$socketServerExternal,log: $logDirectory, data: $dataFilepath)';
}

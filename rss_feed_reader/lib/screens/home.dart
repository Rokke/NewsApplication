import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:resizable_widget/resizable_widget.dart';
import 'package:rss_feed_reader/models/rss_tree.dart';
import 'package:rss_feed_reader/providers/config_provider.dart';
import 'package:rss_feed_reader/screens/widgets/appbar_widget.dart';
import 'package:rss_feed_reader/screens/widgets/article_widget.dart';
import 'package:rss_feed_reader/screens/widgets/details_widget.dart';
import 'package:rss_feed_reader/screens/widgets/feed_widget.dart';
import 'package:rss_feed_reader/utils/app_window.dart';
import 'package:rss_feed_reader/utils/frame_watch.dart';
import 'package:rss_feed_reader/utils/log_file.dart';

final applicationVersionProvider = FutureProvider<PackageInfo>((ref) {
  final rss = ref.watch(rssProvider);
  final pi = PackageInfo.fromPlatform();
  if (!rss.started) {
    if (kReleaseMode) {
      rss.startMonitoring(postponeStart: const Duration(seconds: 20));
    } else {
      // A new RSSHead (Settings saved) has no timer, so the old head's state must not stay on; after the build, as a provider must not change another while it builds
      var disposed = false;
      ref.onDispose(() => disposed = true);
      Future.microtask(() {
        if (!disposed && !rss.started) ref.read(monitoringRunning.notifier).state = false;
      });
    }
  }
  return pi;
});

// class AppInfo {
//   PackageInfo? _pInfo;
//   final _log = Logger('AppInfoNotifier');
//   AppInfoNotifier(RSSHead rss) {
//     _init(rss);
//   }

//   _init(RSSHead rss) async {
//     _pInfo = await PackageInfo.fromPlatform();
//     _log.info('App starting $this');
//     if (kReleaseMode) rss.startMonitoring(postponeStart: Duration(seconds: 20));
//   }

//   bool get initialized => _pInfo != null;
//   String? get appName => _pInfo?.appName;
//   String? get packageName => _pInfo?.packageName;
//   String? get buildNumber => _pInfo?.buildNumber;
//   String? get version => _pInfo?.version;
//   @override
//   String toString() {
//     return '$appName - $version.$buildNumber. $packageName';
//   }
// }

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
  static final _log = Logger('HomeScreen');
  @override
  void initState() {
    AppWindow.addListener(_onWindowEvent);
    WidgetsBinding.instance.addObserver(this);
    super.initState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppWindow.removeListener(_onWindowEvent);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _log.info('lifecycle: $state, ${FrameWatch.sinceLastFrame()}');
    if (state == AppLifecycleState.resumed) FrameWatch.forceFrame('resumed');
  }

  void _onWindowEvent(AppWindowEvent event) {
    switch (event) {
      case AppWindowEvent.focus:
        _log.info('window: focus, ${FrameWatch.sinceLastFrame()}');
        FrameWatch.forceFrame('window focus');
      case AppWindowEvent.restore:
        _log.info('window: restore, ${FrameWatch.sinceLastFrame()}');
        FrameWatch.forceFrame('window restore');
      case AppWindowEvent.blur || AppWindowEvent.minimize || AppWindowEvent.maximize || AppWindowEvent.unmaximize || AppWindowEvent.close:
        _log.info('window: ${event.name}');
      case AppWindowEvent.moved || AppWindowEvent.resized || AppWindowEvent.enterFullScreen || AppWindowEvent.leaveFullScreen:
        ref.read(providerConfig).checkWindowSize();
    }
  }

  Future<void> _exit(String reason) async {
    _log.info('ui: exit pressed ($reason)');
    await AppLog.shutdown(reason);
    AppWindow.close();
    exit(0);
  }

  @override
  Widget build(BuildContext context) {
    PackageInfo.fromPlatform().then((appVersion) => debugPrint('Future: ${appVersion.appName}-${appVersion.buildNumber}-${appVersion.packageName}-${appVersion.version}'));
    final appVersionFuture = ref.watch(applicationVersionProvider);
    final config = ref.watch(providerConfig);
    final screenSize = MediaQuery.sizeOf(context);
    return Scaffold(
      drawer: SizedBox(width: screenSize.width < 500 ? screenSize.width / 1.15 : 500, child: const Drawer(child: FeedView())),
      appBar: appVersionFuture.when(
        data: (appVersion) => PreferredSize(
          preferredSize: Size.fromHeight(Platform.isWindows ? 30 : 56),
          child: CustomAppBarWidget(appVersion),
        ),
        loading: () => AppBar(
          title: const Text('Starter...'),
          actions: [
            const CircularProgressIndicator(),
            IconButton(
                icon: const Icon(Icons.exit_to_app),
                onPressed: () => _exit('loading app bar')),
          ],
        ),
        error: (_, _) => AppBar(title: const Text('RSS Oversikt'), actions: [
          IconButton(
              icon: const Icon(Icons.exit_to_app),
              onPressed: () => _exit('error app bar')),
        ]),
      ),
      body: screenSize.height > 700
          ? ResizableWidget(
              separatorSize: 3,
              isHorizontalSeparator: true,
              percentages: config.percentages,
              onResized: (sizes) {
                _log.finer('ui: divider dragged to ${sizes.first.percentage}');
                config.updatePercentage(sizes.first.percentage);
              },
              children: const [
                ArticleView(),
                DetailStackWidget(),
              ],
            )
          : const ArticleView(),
    );
  }
}

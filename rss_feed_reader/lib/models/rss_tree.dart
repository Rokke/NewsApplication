import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:logging/logging.dart';
import 'package:rss_feed_reader/providers/config_provider.dart';
import 'package:rss_feed_reader/providers/feed_list.dart';
import 'package:rss_feed_reader/providers/network.dart';
import 'package:rss_feed_reader/providers/tweet_list.dart';

final monitoringRunning = StateProvider<bool>((ref) => false);
// const TTL_MS = 60000;

// class RSSTree {
//   // final List<RSSArticle> _articles = [1, 2, 3, 4, 5, 6, 7].map((e) => RSSArticle('url $e')).toList();
// }

class RSSHead {
  final _log = Logger('RSSHead');
  Timer? _timer;
  final Ref ref;
  bool busy = false, tweetsFailing = false;
  RSSHead(this.ref); // : super(RSSTree());
  /// Counts starts and stops, so a start that waited for [postponeStart] sees
  /// that it was stopped or overtaken in the meantime.
  int _generation = 0;
  bool _pending = false, _disposed = false;

  /// Starts the timer, a no-op while it runs or a postponed start is waiting.
  Future<void> startMonitoring({Duration? postponeStart}) async {
    if (started || _disposed) {
      _log.info('startMonitoring($postponeStart)-already started or disposed');
      return;
    }
    _log.info('startMonitoring($postponeStart)');
    ref.read(monitoringRunning.notifier).state = true;
    final feedProvider = ref.read(providerFeedHeader);
    final generation = ++_generation;
    if (postponeStart != null) {
      _pending = true;
      await Future.delayed(postponeStart);
      if (generation != _generation || _disposed) {
        _log.info('startMonitoring()-stopped or disposed while waiting');
        return;
      }
      _pending = false;
    }
    _timer = Timer.periodic(const Duration(seconds: 10), (_) async {
      if (!busy) {
        busy = true;
        try {
          if (await feedProvider.findFeedToUpdate() || tweetsFailing) return;
          if (_disposed) return; // Settings saved during the fetch: the ref may throw from here on
          await ref.read(providerTweetHeader).checkAndUpdateTweet(isAuto: true);
        } on NewsAppNetworkException catch (serr, stackTrace) {
          tweetsFailing = true;
          _log.warning('startMonitoring-error', serr, stackTrace);
        } catch (err, stack) {
          _log.severe('startMonitoring-Monitor error-${err.runtimeType}', err, stack);
          stopMonitoring();
        } finally {
          busy = false;
        }
      }
    });
  }

  /// The timer runs, or a postponed start is waiting for it.
  bool get started => _timer != null || _pending;

  // Future<bool> findTweetToUpdate() async {
  // }

  void stopMonitoring({bool ignoreProvider = false}) {
    _log.info('stopMonitoring($ignoreProvider)');
    _generation++;
    _pending = false;
    _timer?.cancel();
    _timer = null;
    // Disposed: the state belongs to the new head, and the ref may throw
    if (!ignoreProvider && !_disposed) ref.read(monitoringRunning.notifier).state = false;
  }

  /// Stops for good: the provider rebuilt (Settings saved), so its ref is no
  /// longer usable and a postponed start must not create the timer.
  void dispose() {
    _disposed = true;
    stopMonitoring(ignoreProvider: true);
  }
}

final rssProvider = Provider<RSSHead>((ref) {
  ref.watch(providerConfig);
  Logger('rssProvider').info('rebuild');
  final rssHead = RSSHead(ref);
  ref.onDispose(() {
    Logger('rssProvider').info('onDispose');
    rssHead.dispose();
  });
  return rssHead;
});

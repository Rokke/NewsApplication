import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rss_feed_reader/models/rss_tree.dart';
import 'package:rss_feed_reader/providers/config_provider.dart';
import 'package:rss_feed_reader/providers/feed_list.dart';

/// Counts the timer's ticks; returns true so a tick never goes on to the tweets.
class _CountingFeedList implements FeedListHeader {
  int ticks = 0;

  /// Set by a test that needs a fetch to be under way.
  Completer<bool>? fetch;
  @override
  Future<bool> findFeedToUpdate({int waitTimeSeconds = 0}) async {
    ticks++;
    return fetch?.future ?? true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _CountingFeedList feeds;
  late ProviderContainer container;
  late ApplicationConfiguration config;
  late RSSHead head;

  setUp(() {
    feeds = _CountingFeedList();
    config = ApplicationConfiguration();
    container = ProviderContainer(overrides: [
      providerFeedHeader.overrideWithValue(feeds),
      providerConfig.overrideWith((ref) => config),
    ]);
    head = container.read(rssProvider);
  });
  tearDown(() => container.dispose());

  // testWidgets runs in fake async: pump(duration) advances the timers
  testWidgets('a second start leaves one timer, which one stop ends', (tester) async {
    head.startMonitoring();
    head.startMonitoring();
    expect(container.read(monitoringRunning), isTrue);
    await tester.pump(const Duration(seconds: 25));
    expect(feeds.ticks, 2);
    head.stopMonitoring();
    expect(head.started, isFalse);
    expect(container.read(monitoringRunning), isFalse);
    await tester.pump(const Duration(seconds: 60));
    expect(feeds.ticks, 2);
  });

  testWidgets('a start while a postponed start waits is a no-op', (tester) async {
    head.startMonitoring(postponeStart: const Duration(seconds: 20));
    head.startMonitoring();
    expect(head.started, isTrue);
    await tester.pump(const Duration(seconds: 15));
    expect(feeds.ticks, 0);
    await tester.pump(const Duration(seconds: 20)); // 35 s: ticks at 30
    expect(feeds.ticks, 1);
    head.stopMonitoring();
    await tester.pump(const Duration(seconds: 60));
    expect(feeds.ticks, 1);
  });

  testWidgets('a stop during the postponed wait keeps the timer from starting', (tester) async {
    head.startMonitoring(postponeStart: const Duration(seconds: 20));
    await tester.pump(const Duration(seconds: 5));
    head.stopMonitoring();
    await tester.pump(const Duration(seconds: 60));
    expect(head.started, isFalse);
    expect(feeds.ticks, 0);
  });

  testWidgets('a head disposed during the postponed wait starts no timer', (tester) async {
    head.startMonitoring(postponeStart: const Duration(seconds: 20));
    await tester.pump(const Duration(seconds: 5));
    config.notifyListeners(); // as saving Settings does
    expect(container.read(rssProvider), isNot(same(head))); // rebuilt, so the old head is disposed
    await tester.pump(const Duration(seconds: 60));
    expect(head.started, isFalse);
    expect(feeds.ticks, 0);
  });

  // Riverpod 3 throws when a replaced head uses its ref; that would surface here as an uncaught error
  for (final (name, finish) in <(String, void Function(Completer<bool>))>[
    ('finds nothing due', (fetch) => fetch.complete(false)),
    ('fails', (fetch) => fetch.completeError(StateError('fetch failed'))),
  ]) {
    testWidgets('a fetch that $name after Settings were saved leaves the new head alone', (tester) async {
      final fetch = feeds.fetch = Completer<bool>();
      head.startMonitoring();
      await tester.pump(const Duration(seconds: 10));
      expect(feeds.ticks, 1);
      config.notifyListeners();
      final newHead = container.read(rssProvider);
      expect(newHead, isNot(same(head)));
      feeds.fetch = null;
      newHead.startMonitoring();
      finish(fetch);
      await tester.pump(const Duration(seconds: 10));
      expect(container.read(monitoringRunning), isTrue);
      expect(feeds.ticks, 2);
      newHead.stopMonitoring();
    });
  }

  // Riverpod 3 pauses what a covered page watches; Settings covers HomeScreen while it saves
  testWidgets('a page covered while Settings are saved gets the new head when it is back', (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    RSSHead? shown;
    PageRoute<void> page(Widget child) => PageRouteBuilder(pageBuilder: (_, _, _) => child);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: WidgetsApp(
        color: const Color(0xFF000000),
        navigatorKey: navigator,
        onGenerateRoute: (_) => page(Consumer(builder: (_, ref, _) {
          ref.watch(providerConfig);
          shown = ref.read(rssProvider);
          return const SizedBox();
        })),
      ),
    ));
    expect(shown, same(head));
    navigator.currentState!.push(page(const SizedBox()));
    await tester.pumpAndSettle();
    config.notifyListeners();
    await tester.pump();
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(shown, isNot(same(head)));
    head.startMonitoring(); // a no-op: disposed
    expect(head.started, isFalse);
  });
}

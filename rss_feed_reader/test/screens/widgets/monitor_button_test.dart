import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rss_feed_reader/models/rss_tree.dart';
import 'package:rss_feed_reader/screens/widgets/monitor_button.dart';

/// Sets the state only, with no timer.
class _FakeRSSHead extends RSSHead {
  int starts = 0, stops = 0;
  _FakeRSSHead(super.ref);
  @override
  Future<void> startMonitoring({Duration? postponeStart}) async {
    starts++;
    ref.read(monitoringRunning.notifier).state = true;
  }

  @override
  void stopMonitoring({bool ignoreProvider = false}) {
    stops++;
    ref.read(monitoringRunning.notifier).state = false;
  }
}

void main() {
  testWidgets('the icon follows the monitoring state', (tester) async {
    late _FakeRSSHead head;
    await tester.pumpWidget(ProviderScope(
      overrides: [rssProvider.overrideWith((ref) => head = _FakeRSSHead(ref))],
      child: const MaterialApp(home: Scaffold(body: MonitorButton())),
    ));
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);

    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    expect(head.starts, 1);

    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(head.stops, 1);
    expect(head.starts, 1);
  });
}

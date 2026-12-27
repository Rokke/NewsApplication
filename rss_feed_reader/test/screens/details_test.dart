import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:drift/drift.dart' show Value;
import 'package:rss_feed_reader/database/database.dart';
import 'package:rss_feed_reader/models/feed_encode.dart';
import 'package:rss_feed_reader/providers/feed_list.dart';
import 'package:rss_feed_reader/screens/widgets/article_widget.dart';
import 'package:rss_feed_reader/screens/widgets/details_widget.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDb db;
  late ProviderContainer container;

  Finder detailsTitle(String title) => find.descendant(of: find.byType(DetailWidget), matching: find.text(title));

  Future<FeedListHeader> pumpScreen(WidgetTester tester, {Future<void> Function(AppDb db)? beforeLoad}) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      db = openTestDb();
      await seedArticles(db, 8);
      await beforeLoad?.call(db);
    });
    container = ProviderContainer(overrides: [rssDatabase.overrideWithValue(db)]);
    addTearDown(container.dispose);
    late FeedListHeader header;
    await tester.runAsync(() async {
      header = container.read(providerFeedHeader);
      while (!header.isInitialized.value) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: Scaffold(
          body: Column(children: [Expanded(child: ArticleView()), Expanded(child: DetailWidget())]),
        ),
      ),
    ));
    await tester.pump();
    return header;
  }

  Future<void> settle(WidgetTester tester) async {
    // Let the description lookup finish, then run the 500 ms remove animation.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
  }

  testWidgets('seen shows the next article, also when the feed timer inserts during the remove animation', (tester) async {
    final header = await pumpScreen(tester);
    header.changeSelectedArticle = 4;
    await settle(tester);
    expect(detailsTitle('Article 4'), findsOneWidget);

    await tester.tap(find.byTooltip('Seen'));
    await tester.pump(const Duration(milliseconds: 100));
    // Mid-animation insert, the way the feed timer does it.
    await header.addArticleToList(ArticleEncode(id: 999, parent: header.feeds.first, title: 'New', pubDate: 2000, url: 'https://example.com/new', guid: 'new'));
    await settle(tester);

    expect(detailsTitle('Article 4'), findsNothing);
    expect(detailsTitle('Article 5'), findsOneWidget);
    expect(header.articles, hasLength(8));
    // The list shows exactly the model: the removed one is gone, the new one is there.
    final listed = find.descendant(of: find.byType(ArticleView), matching: find.byType(ListTile));
    expect(listed, findsNWidgets(8));
    expect(find.descendant(of: find.byType(ArticleView), matching: find.text('Article 4')), findsNothing);
    expect(find.descendant(of: find.byType(ArticleView), matching: find.text('New')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('seen on the last article shows no article without throwing', (tester) async {
    final header = await pumpScreen(tester);
    header.changeSelectedArticle = 7;
    await settle(tester);

    await tester.tap(find.byTooltip('Seen'));
    await settle(tester);

    expect(header.selectedArticle, isNull);
    expect(find.text('Ingen artikkel valgt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a stale selection shows "no article" instead of an error', (tester) async {
    final header = await pumpScreen(tester);
    header.selectedArticleIndexNotifier.value = 42;
    await settle(tester);

    expect(find.text('Ingen artikkel valgt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an HTML description is drawn by HtmlWidget', (tester) async {
    final header = await pumpScreen(tester, beforeLoad: (db) async {
      await (db.update(db.article)..where((t) => t.title.equals('Article 2')))
          .write(const ArticleCompanion(description: Value('<p>Hello <b>world</b></p><a href="https://example.com/link">link</a>')));
    });
    header.changeSelectedArticle = 2;
    await settle(tester);
    // The description lookup starts when the details pane rebuilds: let it finish.
    await settle(tester);

    expect(detailsTitle('Article 2'), findsOneWidget);
    expect(find.descendant(of: find.byType(DetailWidget), matching: find.byType(HtmlWidget)), findsOneWidget);
    expect(find.textContaining('Hello', findRichText: true), findsWidgets);
    expect(find.textContaining('world', findRichText: true), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('copy link puts the url on the clipboard and says so', (tester) async {
    final header = await pumpScreen(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    header.changeSelectedArticle = 3;
    await settle(tester);

    await tester.tap(find.byTooltip('Kopier lenke'));
    await tester.pump();

    expect(copied, header.selectedArticle!.url);
    expect(find.text('Lenken er kopiert'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a clipboard that refuses gives an error message', (tester) async {
    final header = await pumpScreen(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') throw PlatformException(code: 'Clipboard error');
      return null;
    });
    header.changeSelectedArticle = 3;
    await settle(tester);

    await tester.tap(find.byTooltip('Kopier lenke'));
    await tester.pump();

    expect(find.text('Kunne ikke kopiere lenken'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

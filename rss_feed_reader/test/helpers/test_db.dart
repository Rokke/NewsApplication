import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rss_feed_reader/database/database.dart';

AppDb openTestDb() {
  // Every test opens its own in-memory database.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDb.forTesting(NativeDatabase.memory());
}

/// One feed with [count] unread articles titled 'Article 0' .. 'Article n-1',
/// in that order (by pubDate). Returns the feed id.
Future<int> seedArticles(AppDb db, int count) async {
  final feedId = await db.into(db.feed).insert(FeedCompanion.insert(title: 'Feed', url: 'https://example.com/feed'));
  for (var i = 0; i < count; i++) {
    await db.into(db.article).insert(ArticleCompanion.insert(
          parent: feedId,
          title: 'Article $i',
          url: 'https://example.com/$i',
          guid: 'guid-$i',
          pubDate: Value(1000 + i),
          description: Value('Body $i'),
        ));
  }
  return feedId;
}

# rss_feed_reader (desktop app)

Code: `rss_feed_reader/lib/`, `rss_feed_reader/test/`, `rss_feed_reader/windows/runner/`

Windows-focused desktop app: fetches RSS feeds and tweets, stores them in a
Drift (SQLite) database, and serves unread items to the mobile client over a
socket (see [socket-protocol.md](socket-protocol.md)). Its log file, frame
watch and display/power events are in
[rss-feed-reader-diagnostics.md](rss-feed-reader-diagnostics.md).

## State management
Flutter Riverpod 3. `StateProvider` and `ChangeNotifierProvider` come from
`package:flutter_riverpod/legacy.dart`, `Override` from `misc.dart`. Most
providers are in `lib/providers/`; the rest are declared next to their class or
widget.

- `providerConfig` (`lib/providers/config_provider.dart`) — `ApplicationConfiguration`, a `ChangeNotifier`. The provider itself throws; `main()` loads the configuration and overrides it.
- `rssDatabase` (`lib/database/database.dart`) — the `AppDb`
- `rssProvider` (`lib/models/rss_tree.dart`) — `RSSHead`, the monitoring timer
- `monitoringRunning` (`lib/models/rss_tree.dart`) — whether monitoring is on
- `providerFeedHeader` (`lib/providers/feed_list.dart`) — `FeedListHeader`: feeds, unread articles, the selected article, fetching
- `providerTweetHeader` (`lib/providers/tweet_list.dart`) — `TweetListHeader`: tweet users and unread tweets
- `providerSocketServer` (`lib/providers/server_provider.dart`) — `SocketServerHandler`. Only `CustomAppBarWidget` (`lib/screens/widgets/appbar_widget.dart`) reads it, with `ref.read`, so the server is created when the app bar builds.
- `providerIPChecks` (`lib/providers/ipchecks.dart`) — `IPChecks`, the block list for incoming connections; null when `dataFilepath` is empty
- With their screens: `applicationVersionProvider` (`lib/screens/home.dart`), `providerErrorReported` (`lib/screens/widgets/details_widget.dart`), `providerCategories` (`lib/screens/widgets/popups/update_feed.dart`)

`rssProvider`, `providerSocketServer` and `providerIPChecks` watch
`providerConfig`, so saving Settings (`ApplicationConfiguration.updateSettings`)
disposes the `RSSHead` and the socket server. The next app bar build creates
the new server. A `Ref` throws once its provider was rebuilt, so `RSSHead` and
`SocketServerHandler` check `_disposed` after an `await` before using `ref`.

## RSS monitoring
`RSSHead` (`lib/models/rss_tree.dart`) only runs the timer: `startMonitoring`
sets `monitoringRunning` and starts a 10-second periodic timer,
`stopMonitoring` cancels it. `started` is true while the timer runs or a
postponed start waits; `startMonitoring` is then a no-op, so a second start
never leaves two timers. A `stopMonitoring` during the wait, or `dispose`
(from `rssProvider`'s `onDispose`, when Settings were saved), keeps the
waiting start from creating its timer. A tick, unless the previous one is still `busy`,
does one thing:

1. `FeedListHeader.findFeedToUpdate` takes the feed whose next check comes
   first (`FeedEncodeBase.earliestMillisecondsSinceEpoch`: `lastCheck` plus
   `ttl` minutes) and, when that time has passed, fetches it.
2. When no feed was due, `TweetListHeader.checkAndUpdateTweet` refreshes one
   tweet user.

A `NewsAppNetworkException` (from `getResponse` in `lib/providers/network.dart`,
which the tweet calls use) sets `tweetsFailing`: that `RSSHead` polls no more
tweets. Any other error stops monitoring.

Monitoring is started
- in release builds only, 20 s after launch: `applicationVersionProvider`
  (`lib/screens/home.dart`) calls `startMonitoring(postponeStart:)` under
  `kReleaseMode`. It watches `rssProvider`, so it starts the new `RSSHead`
  after Settings were saved too. In a debug build it instead sets
  `monitoringRunning` to false after its build (a provider must not change
  another while it builds), so the button shows the new head as stopped.
- by `MonitorButton` (`lib/screens/widgets/monitor_button.dart`), which also
  stops it. It watches `monitoringRunning` itself (watching `.notifier` would
  not rebuild it when the state changes)
- by the phone's `start_monitor` command

## Fetching a feed
`FeedListHeader.updateOrCreateFeed` serves the timer, the refresh button of a
feed and the add-feed popup (no feed, only a `url`):

1. `readFeed` (`lib/providers/network.dart`) downloads the XML and returns its
   first `channel` (RSS) or `feed` (Atom) element.
2. `ChannelMapper.fromXML` and `ItemMapper.fromXML` (`lib/models/xml_mapper/`)
   read the elements into plain fields.
3. `FeedFullDecode.fromChannel` (`lib/models/feed_encode.dart`) makes a
   `FeedEncode` and its `ArticleEncode` list; items without a link are dropped.
4. `FeedListHeader.addFetchedArticles` takes each item through these checks,
   in order:
   - the feed has categories (`feed_category`) and the item's `category`
     contains none of them: ignored
   - its url is among the feed's `activeArticles`: known, noted as still there
   - its guid, when no other item of the fetch has it, matches an article of
     the feed: the same article with a new link. `_reuseArticleWithGuid` moves
     the url; no row is added and the read status stays.
   - its `pubDate` is more than `oldItemAge` before the feed's newest known
     article: skipped
   - otherwise inserted and appended to `articles`

   Articles of the feed that were not in the fetch lose their `active` flag.

A fetch that fails gives null from `fetchFeedEncode`; the feed's `lastCheck` is
then set in memory, so it is tried again after its `ttl`.

## Tweets
`TweetListHeader` (`lib/providers/tweet_list.dart`) holds `tweetUsers` and the
unread `tweets`. `checkAndUpdateTweet` takes the user checked longest ago and,
when that is more than `twitterCheckInterval` back, calls
`refreshTweetsFromUser`: the Twitter API v2 with the user's `since_id`, decoded
by `TweetFullDecode` (`lib/models/tweet_encoding.dart`), new tweets stored with
`AppDb.insertTweet`. The token is `twitterBearerToken` in `lib/secret.dart`;
with an empty token nothing is fetched.

The tweets' `AnimatedList` (`tweetKey`, in `TwitterWidget`) is only mounted
when `HomeScreen.build` shows `DetailStackWidget` (window over 700 px
high), so `removeTweet` and `_insertNewTweetToList` go through
`currentState?.` and update `tweets` either way, as `FeedListHeader` does for
articles.

## Database
Drift ORM. Tables are in `lib/database/tables.drift`, the database class
`AppDb` (provider `rssDatabase`) in `lib/database/database.dart`.
`database.g.dart` is generated: after changing the schema run
`fvm dart run build_runner build --delete-conflicting-outputs` in
`rss_feed_reader`, raise `schemaVersion` and add the step to `migration`.

- SQLite is `sqlite3.dll` from the `sqlite3` package's build hook, which
  downloads a prebuilt binary from GitHub for builds and tests (network needed
  when it is not cached). It has double-quoted string literals off: custom SQL
  quotes strings with `'`.
- File: `_openConnection` uses `D:\Temp\AppDB` when that folder exists, else
  the documents folder; `rss_db.sqlite` in release builds,
  `rss_db_debug.sqlite` otherwise.
- `article.status` is an `ArticleTableStatus`, `tweet.status` a
  `TweetTableStatus`. `article.active` says the article was in the feed's
  latest fetch; `AppDb.cleanOldData` deletes read articles that are no longer
  active, and read tweets.
- `article` is unique on parent and url (`idx_article_id`).
- `AppDb.forTesting` takes an executor, for the in-memory test database.

## Config
`ApplicationConfiguration` (`lib/providers/config_provider.dart`) keeps these
SharedPreferences keys; `lib/screens/settings_screen.dart` edits the first
three:

- `socketSecret` — shared with the phone; empty means no socket server
- `logDirectory` — log folder, default `defaultLogDirectory`, used from the
  next start
- `logFilepath` — despite its name the field `dataFilepath`: the folder of the
  IP block list. Default `D:\Temp` in debug builds, empty otherwise.
- `windowSize`, `windowPosition` (`checkWindowSize`), `firstPercentage`
  (`updatePercentage`, the divider between list and details)
- `socketInternal`, `socketExternal` — loaded, used by nothing in this app

The block list (`IPChecks`, `lib/providers/ipchecks.dart`) is
`rss_ipblocklist.json` in `dataFilepath`: address prefixes, each with a reason.
A missing file is created from the older `rss_ipconnections.json` or with two
default prefixes. `isBlocked` is a `startsWith` on the remote address.

## Details pane
`DetailWidget` (`lib/screens/widgets/details_widget.dart`) draws the selected
article's description (`ArticleEncode.articleDescription`) with
`HtmlWidget` from `flutter_widget_from_html_core` in a `SingleChildScrollView`.
`onTapUrl` opens links through `launchURL` (`lib/utils/misc_functions.dart`);
`onErrorBuilder` logs a warning with the article id and shows a
`broken_image` icon. It must not set `providerErrorReported`: it runs during
build. Do not bring back `flutter_html`: it imports a file that `html` 0.15.7
removed, so it breaks the build on `pub upgrade`. The keyboard (Delete,
arrows) goes through the widget's own `KeyboardListener` focus node.

Its buttons for the article's link: open (`launchURL`), copy (`Clipboard`) and
Telegram (`shareWithTelegram`: `tg://msg_url`, which opens the chat picker of
Telegram Desktop, else `https://t.me/share/url` in the browser). All pass the
url through `completeUrl`, as some feeds leave out the scheme. The first two
functions and `completeUrl` are in `lib/utils/misc_functions.dart`.

## Version and build time
`CustomAppBarWidget` (`lib/screens/widgets/appbar_widget.dart`) shows
`version.buildNumber` from `PackageInfo` in the title. Its tooltip is
`buildTimeTooltip` (`lib/utils/build_time.dart`): the modified time of
`data/app.so` next to the exe (the compiled Dart code, rewritten by every
release build), else of the exe itself. The exe alone is not relinked when only
Dart code changed, so its date can be older than the build.

## Tests
`fvm flutter test` in `rss_feed_reader`; none opens a window.

- `test/helpers/test_db.dart`: `openTestDb` gives an in-memory `AppDb`
  (SQLite from the `sqlite3` build hook, see Database), `seedArticles`
  fills it. `test/screens/details_test.dart` overrides `rssDatabase` with it;
  `pumpScreen(beforeLoad:)` edits rows before the header loads (the HTML
  description test).
- `test/providers/server_provider_test.dart` runs a real `SocketServerHandler`
  on loopback with `sendFeedOnAuth: false`; left on, the first authenticated
  client makes it open the real database.
- `test/data/` holds the fixtures of `test/models/feed_encode_test.dart`.

## Gotchas
- Widgets come from `material_ui` (`import 'package:material_ui/material_ui.dart'`),
  never `package:flutter/material.dart` (deprecated in Flutter 3.47+). A
  plugin still on the old library gets the light fallback `Theme` and no old
  `Material`/`MaterialLocalizations`. `CategoryPopup`
  (`lib/screens/widgets/popups/color_picker.dart`) therefore wraps
  `flutter_colorpicker`'s `ColorPicker` in `MaterialUiCompatibilityBridge`
  plus a transparent `legacy.Material`; without them its dropdown throws and
  its labels go dark. `test/screens/widgets/color_picker_test.dart` covers it.
  Remove both once flutter_colorpicker moves to `material_ui`.
- Builds run from `rss_feed_reader` through fvm: `fvm dart run build_runner
  build --delete-conflicting-outputs` after a Drift schema change,
  `fvm dart run flutter_launcher_icons` for the icons, `fvm flutter build
  windows --release` for the EXE.
- The root `.gitignore` lists `windows/`, while the files under
  `rss_feed_reader/windows/` are tracked: a new file there needs `git add -f`.
- All window access goes through `AppWindow` (`lib/utils/app_window.dart`), on
  `window_manager`'s native API (never its deprecated `legacy.dart`). `main()`
  awaits `bind` and calls `prepare` before `runApp`, while the window is still
  hidden. `bind` gets the HWND from the runner (`windowHandle` on
  `rss_feed_reader/power`): `WindowManager.getCurrent()`, its fallback, then
  takes any hidden titled window, also the process's IME windows.
- `AppWindowEvent.moved`/`resized` fire on every change (maximizing and
  minimizing too), not once at the end of a drag; `checkWindowSize` skips a
  maximized or minimized window and waits 1 s before it saves. The native API
  has one restored event; `AppWindow` tells `restore` from `unmaximize`.
- Tests give `AppWindow.debugUse` a `Window.borrowed(0)` subclass
  (`test/helpers/fake_window.dart`); unbound, every `AppWindow` call does
  nothing.
- `lib/secret.dart` and `lib/database/database.g.dart` are gitignored and
  needed to compile.
- `MyHttpOverrides` (`lib/providers/network.dart`, set in `main()`) accepts
  any TLS certificate and logs a warning.
- Nothing uses `lib/providers/shared_prefs.dart` (commented out in full).
- The live instance on the author's PC is started at logon by a Startup-folder
  shortcut to `rss_feed_reader\build\windows\x64\runner\Release\rss_feed_reader.exe`,
  with that folder as working directory: a release build writes into the
  folder the running app was started from. (Not in the code. Source: agent
  memory note `desktop-app-restart`, 2026-10-30.)

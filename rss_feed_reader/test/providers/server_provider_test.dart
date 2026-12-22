import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:news_common/frame_decoder.dart';
import 'package:news_common/tweet_encode.dart';
import 'package:rss_feed_reader/models/feed_encode.dart';
import 'package:rss_feed_reader/models/tweet_encoding.dart';
import 'package:rss_feed_reader/providers/config_provider.dart';
import 'package:rss_feed_reader/providers/feed_list.dart';
import 'package:rss_feed_reader/providers/ipchecks.dart';
import 'package:rss_feed_reader/providers/server_provider.dart';
import 'package:rss_feed_reader/providers/tweet_list.dart';

// Short, for the tests about the timeout; the others keep the real 10 s, so a slow machine can't make them flaky
const _shortAuthTimeout = Duration(milliseconds: 300);

/// A free loopback port (loopback only, so Windows Firewall doesn't prompt).
Future<int> _freePort() async {
  final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = probe.port;
  await probe.close();
  return port;
}

/// sendFeedOnAuth: false, because the first feed would open the real database (D:\Temp\AppDB on the dev machine).
SocketServerHandler _createServer(int port, {Duration authTimeout = const Duration(seconds: 10), String secret = 'secret', List<Override> overrides = const []}) {
  final container = ProviderContainer(overrides: [providerIPChecks.overrideWithValue(null), ...overrides]);
  addTearDown(container.dispose);
  return container.read(Provider((ref) => SocketServerHandler(ref, port: port, secret: secret, bindAddress: InternetAddress.loopbackIPv4, authTimeout: authTimeout, sendFeedOnAuth: false)));
}

Future<(SocketServerHandler, int)> _startServer({Duration authTimeout = const Duration(seconds: 10), String secret = 'secret', List<Override> overrides = const []}) async {
  final port = await _freePort();
  final server = _createServer(port, authTimeout: authTimeout, secret: secret, overrides: overrides);
  addTearDown(server.dispose);
  return (server, port);
}

/// A connected test client that collects the server's greeting and what follows it, and notices when the server drops it.
class _Peer {
  _Peer(this.socket) {
    socket.listen((data) {
      if (!_greeting.isCompleted) {
        _greeting.complete(utf8.decode(data));
      } else {
        _received.addAll(data);
      }
    }, onError: (_) => _setClosed(), onDone: _setClosed);
  }
  final Socket socket;
  final _greeting = Completer<String>();
  final _received = <int>[];
  final _closed = Completer<void>();
  void _setClosed() {
    if (!_closed.isCompleted) _closed.complete();
  }

  Future<String> get greeting => _greeting.future.timeout(const Duration(seconds: 5));
  Future<void> get closed => _closed.future.timeout(const Duration(seconds: 5));
  bool get isClosed => _closed.isCompleted;
  void authenticate({String secret = 'secret', String version = socketVersion}) => socket.write('$socketHeadHello$version.$secret');

  /// Everything received after the greeting.
  String get received => utf8.decode(_received);

  /// The one `<length>:<json>` frame received after the greeting.
  Map<String, dynamic> get frame {
    final text = received;
    final colon = text.indexOf(':');
    expect(colon, greaterThan(0), reason: 'a frame starts with its length: "$text"');
    final json = text.substring(colon + 1);
    expect(json.length, int.parse(text.substring(0, colon)), reason: 'the length matches the JSON');
    return jsonDecode(json) as Map<String, dynamic>;
  }
}

/// Connects once the server listens: it binds asynchronously. [from] picks another loopback source address.
Future<_Peer> _connect(int port, {String? from}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (true) {
    try {
      final socket = await Socket.connect(InternetAddress.loopbackIPv4, port, sourceAddress: from, timeout: const Duration(seconds: 1));
      addTearDown(socket.destroy);
      return _Peer(socket);
    } on SocketException {
      if (DateTime.now().isAfter(deadline)) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}

/// Waits for the server to react to a socket event, which it does asynchronously.
Future<void> _until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('Condition not met within 5 s');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// The log messages written from now on, to check why a connection was dropped.
List<String> _captureLog() {
  final messages = <String>[];
  final subscription = Logger.root.onRecord.listen((record) => messages.add(record.message));
  addTearDown(subscription.cancel);
  return messages;
}

/// SO_LINGER {on, 0 s}: closing then sends a TCP reset instead of a FIN, like a
/// port scanner or a phone dropping off the network.
RawSocketOption _resetOnClose() => Platform.isWindows
    ? RawSocketOption(RawSocketOption.levelSocket, 0x0080, Uint8List.fromList([1, 0, 0, 0])) // u_short l_onoff, l_linger
    : RawSocketOption(RawSocketOption.levelSocket, Platform.isLinux ? 13 : 0x0080, Uint8List.fromList([1, 0, 0, 0, 0, 0, 0, 0])); // int l_onoff, l_linger

const _hello = '$socketHeadHello$socketVersion';

/// The real TweetListHeader and FeedListHeader open the database in their constructors; these hold only lists the test sets.
class _FakeTweetList implements TweetListHeader {
  _FakeTweetList(int count) {
    final user = TweetUserEncode(tweetUserId: 1, username: 'user', name: 'User');
    tweets.addAll(List.generate(count, (i) => TweetEncode(id: 100 + i, parentUser: user, text: 'tweet $i', createdAt: DateTime(2026, 11, 1 + i))));
  }
  @override
  final List<TweetEncode> tweets = [];
  @override
  Future<void> removeTweet(int twitterId) async => tweets.removeWhere((tweet) => tweet.id == twitterId);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFeedList implements FeedListHeader {
  @override
  List<ArticleEncode> articles = [];
  @override
  final selectedArticleIndexNotifier = SelectionNotifier();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// An authenticated phone on a server whose tweet list holds [tweetCount] tweets.
Future<(_Peer, _FakeTweetList)> _phoneWithTweets(int tweetCount) async {
  final tweets = _FakeTweetList(tweetCount);
  final (server, port) = await _startServer(overrides: [providerTweetHeader.overrideWithValue(tweets), providerFeedHeader.overrideWithValue(_FakeFeedList())]);
  final phone = await _connect(port);
  expect(await phone.greeting, _hello);
  phone.authenticate();
  await _until(() => server.isConnected.value == true);
  return (phone, tweets);
}

/// The frames received after the greeting.
List<Map<String, dynamic>> _frames(_Peer peer) {
  final frames = FrameDecoder().add(peer._received);
  return frames.map((frame) => jsonDecode(frame) as Map<String, dynamic>).toList();
}

void _sendCommand(_Peer peer, Map<String, dynamic> command) => peer.socket.add(utf8.encode(encodeFrame(command)));

void main() {
  test('no log record holds the secret, from the start to an authenticated client', () async {
    // Distinct from every word the server logs, so a hit can only be the secret
    const secret = 'zq7-not-in-any-log';
    final records = <LogRecord>[];
    final previousLevel = Logger.root.level;
    Logger.root.level = Level.ALL;
    addTearDown(() => Logger.root.level = previousLevel);
    final subscription = Logger.root.onRecord.listen(records.add);
    addTearDown(subscription.cancel);

    final (server, port) = await _startServer(secret: secret);
    final client = await _connect(port);
    expect(await client.greeting, _hello);
    // In two writes, so the buffer is logged both as an incomplete and as a complete handshake
    client.socket.write('$_hello.zq7');
    await client.socket.flush();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    client.socket.write('-not-in-any-log');
    await _until(() => server.isConnected.value == true);

    expect(records.where((r) => r.message.startsWith('Handshake buffer')), isNotEmpty, reason: 'the handshake is logged');
    for (final record in records) {
      expect('${record.message} ${record.error ?? ''}', isNot(contains('zq7')), reason: 'no part of the secret');
    }
  });

  test('a client resetting its connection does not wedge the server', () async {
    final (server, port) = await _startServer();

    final first = await _connect(port);
    expect(await first.greeting, _hello);
    expect(server.isConnected.value, isFalse, reason: 'not authenticated yet');
    expect(server.clientIP, '?');
    first.authenticate();
    await _until(() => server.isConnected.value == true);
    expect(server.clientIP, '127.0.0.1');
    expect(server.clientVersion, socketVersion);

    first.socket.setRawOption(_resetOnClose());
    first.socket.destroy();
    await _until(() => server.isConnected.value == false);

    final second = await _connect(port);
    expect(await second.greeting, _hello);
    second.authenticate();
    await _until(() => server.isConnected.value == true);
    expect(server.clientIP, '127.0.0.1');
  });

  test('a handshake that is not UTF-8 drops the client and the server keeps listening', () async {
    final log = _captureLog();
    final (server, port) = await _startServer();

    final probe = await _connect(port);
    probe.socket.add([0x16, 0x03, 0x01, 0xff, 0xfe]); // binary, like a TLS ClientHello from a scanner
    await probe.closed;
    expect(server.isConnected.value, isFalse);
    expect(server.clientIP, '?');
    expect(log, anyElement(contains('invalid handshake')));

    final next = await _connect(port);
    expect(await next.greeting, _hello);
  });

  test('a silent client is dropped after the auth timeout and never shows as connected', () async {
    final log = _captureLog();
    final (server, port) = await _startServer(authTimeout: _shortAuthTimeout);
    final changes = <bool?>[];
    server.isConnected.addListener(() => changes.add(server.isConnected.value));

    final silent = await _connect(port);
    expect(await silent.greeting, _hello);
    await silent.closed;
    expect(changes, isEmpty);
    expect(server.clientIP, '?');
    expect(log, anyElement(contains('no authentication')));
  });

  test('a client with the wrong secret is dropped after the auth timeout', () async {
    final log = _captureLog();
    final (server, port) = await _startServer(authTimeout: _shortAuthTimeout);

    final wrong = await _connect(port);
    expect(await wrong.greeting, _hello);
    wrong.authenticate(secret: 'guess');
    await wrong.closed;
    expect(server.isConnected.value, isFalse);
    expect(log, anyElement(contains('no authentication')));
  });

  test('a second client gets through while a silent one is still pending', () async {
    final log = _captureLog();
    // Long enough that the silent client is certainly still pending while the phone authenticates
    final (server, port) = await _startServer(authTimeout: const Duration(seconds: 2));

    final silent = await _connect(port);
    expect(await silent.greeting, _hello);

    final phone = await _connect(port);
    expect(await phone.greeting, _hello);
    phone.authenticate();
    await _until(() => server.isConnected.value == true);
    expect(silent.isClosed, isFalse, reason: 'the silent client is still pending');

    await silent.closed;
    expect(log, anyElement(contains('Dropped 127.0.0.1:${silent.socket.port}: no authentication')));
    expect(server.isConnected.value, isTrue);
    expect(phone.isClosed, isFalse);
  });

  test('a client that authenticates silently replaces a stale authenticated one from the same address', () async {
    final log = _captureLog();
    final (server, port) = await _startServer();

    final stale = await _connect(port);
    expect(await stale.greeting, _hello);
    stale.authenticate();
    await _until(() => server.isConnected.value == true);

    final phone = await _connect(port);
    expect(await phone.greeting, _hello, reason: 'the server keeps listening while a client is connected');
    phone.authenticate();
    await stale.closed;
    expect(stale.received, isEmpty, reason: 'the same phone reconnecting must not be told to stop');
    expect(log, anyElement(endsWith('Dropped 127.0.0.1:${stale.socket.port}: replaced by 127.0.0.1:${phone.socket.port}')));
    expect(server.isConnected.value, isTrue);
    expect(phone.isClosed, isFalse);
  });

  test('a client from another address is told the server is in use before it is replaced', () async {
    final log = _captureLog();
    final (server, port) = await _startServer();

    final phone = await _connect(port);
    expect(await phone.greeting, _hello);
    phone.authenticate();
    await _until(() => server.isConnected.value == true);

    final tablet = await _connect(port, from: '127.0.0.2');
    expect(await tablet.greeting, _hello);
    tablet.authenticate();
    await phone.closed;
    expect(phone.frame, {'code': codeAlreadyConnected, 'data': '127.0.0.2'});
    expect(log, anyElement('Dropped 127.0.0.1:${phone.socket.port}: replaced by 127.0.0.2:${tablet.socket.port} from another address, sent codeAlreadyConnected'));
    expect(server.isConnected.value, isTrue);
    expect(server.clientIP, '127.0.0.2');
    expect(tablet.isClosed, isFalse);
  });

  test('when too many connections are pending, the oldest one makes room', () async {
    final log = _captureLog();
    final (server, port) = await _startServer();

    final silent = <_Peer>[];
    for (var i = 0; i < 4; i++) {
      final peer = await _connect(port);
      expect(await peer.greeting, _hello); // in order, so the server registered them oldest first
      silent.add(peer);
    }

    final phone = await _connect(port);
    expect(await phone.greeting, _hello);
    await silent.first.closed; // the oldest pending one made room
    expect(log, anyElement(contains('too many pending connections')));
    phone.authenticate();
    await _until(() => server.isConnected.value == true);
  });

  test('a flood from one address does not push out the phone while it authenticates', () async {
    final log = _captureLog();
    final (server, port) = await _startServer();

    final phone = await _connect(port);
    expect(await phone.greeting, _hello);
    final flood = <_Peer>[];
    for (var i = 0; i < 3 * 4; i++) {
      final peer = await _connect(port, from: '127.0.0.2');
      expect(await peer.greeting, _hello);
      flood.add(peer);
    }
    await _until(() => flood.where((peer) => peer.isClosed).length == flood.length - 3); // the flood made room among its own
    expect(phone.isClosed, isFalse);
    expect(log.where((m) => m.contains('too many pending')), everyElement(startsWith('Dropped 127.0.0.2:')));

    phone.authenticate();
    await _until(() => server.isConnected.value == true);
    expect(server.clientIP, '127.0.0.1');
  });

  test('disposing the server drops pending and authenticated connections', () async {
    final log = _captureLog();
    final (server, port) = await _startServer();

    final pending = await _connect(port);
    expect(await pending.greeting, _hello);
    final client = await _connect(port);
    expect(await client.greeting, _hello);
    client.authenticate();
    await _until(() => server.isConnected.value == true);

    server.dispose();
    await pending.closed;
    await client.closed;
    expect(server.isConnected.value, isFalse);
    expect(log.where((m) => m.contains('server disposed')), hasLength(2));
  });

  // Unknown commands reach the switch's default branch, which logs them, without touching the database or the providers
  test('two commands in one read and one command split over two reads are all handled', () async {
    final log = _captureLog();
    final (server, port) = await _startServer();

    final phone = await _connect(port);
    expect(await phone.greeting, _hello);
    phone.authenticate();
    await _until(() => server.isConnected.value == true);

    phone.socket.add(utf8.encode(encodeFrame({'command': 'test_a'}) + encodeFrame({'command': 'test_b'})));
    await _until(() => log.any((m) => m.contains('invalid command: (test_b)')));
    expect(log, anyElement(contains('invalid command: (test_a)')));

    final split = utf8.encode(encodeFrame({'command': 'test_c', 'title': 'Blåbær'}));
    final cut = split.length - 3; // inside 'æ', so the second read also starts mid-character
    phone.socket.add(split.sublist(0, cut));
    await phone.socket.flush();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    phone.socket.add(split.sublist(cut));
    await _until(() => log.any((m) => m.contains('invalid command: (test_c)')));
    expect(phone.isClosed, isFalse);
    expect(server.isConnected.value, isTrue);
  });

  test('an unframed command drops the client and the server keeps listening', () async {
    final log = _captureLog();
    final (server, port) = await _startServer();

    final old = await _connect(port);
    expect(await old.greeting, _hello);
    old.authenticate();
    await _until(() => server.isConnected.value == true);
    old.socket.write('{"command":"next_feed"}');
    await old.closed;
    expect(log, anyElement('Dropped 127.0.0.1:${old.socket.port}: invalid command frame'));
    expect(server.isConnected.value, isFalse);

    final next = await _connect(port);
    expect(await next.greeting, _hello);
    next.authenticate();
    await _until(() => server.isConnected.value == true);
  });

  test('a client of another protocol major version is dropped at authentication', () async {
    final log = _captureLog();
    final (server, port) = await _startServer();
    final changes = <bool?>[];
    server.isConnected.addListener(() => changes.add(server.isConnected.value));

    final old = await _connect(port);
    expect(await old.greeting, _hello);
    old.authenticate(version: '1.0');
    await old.closed;
    expect(changes, isEmpty);
    expect(log, anyElement('Dropped 127.0.0.1:${old.socket.port}: protocol version 1.0, expected 2.x'));
  });

  for (final command in ['tweet', 'previous_tweet', 'next_tweet']) {
    test('$command with no unread tweets replies once with code -2', () async {
      final log = _captureLog();
      final (phone, _) = await _phoneWithTweets(0);
      _sendCommand(phone, {'command': command});
      await _until(() => _frames(phone).isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 200)); // nothing more follows
      expect(_frames(phone), hasLength(1));
      expect(_frames(phone).single, containsPair('code', -2));
      expect(_frames(phone).single, containsPair('tweetIndex', 0));
      expect(log, isNot(anyElement(contains('Uncaught'))));
      expect(phone.isClosed, isFalse);
    });
  }

  test('tweet_read on the last of three tweets replies with a tweet still in the list', () async {
    final (phone, tweets) = await _phoneWithTweets(3);
    _sendCommand(phone, {'command': 'previous_tweet'}); // wraps around to the last one
    await _until(() => _frames(phone).length == 1);
    expect((_frames(phone).last['data'] as Map)['id'], 102);

    _sendCommand(phone, {'command': 'tweet_read', 'id': 102});
    await _until(() => _frames(phone).length == 2);
    final reply = _frames(phone).last;
    expect(reply['code'], 2);
    expect(tweets.tweets.map((tweet) => tweet.id), contains((reply['data'] as Map)['id']));
    expect(reply['tweetCount'], 2);
    expect(reply['tweetIndex'], inInclusiveRange(0, 1));
  });

  test('tweet_read on a tweet before the current one keeps the current one', () async {
    final (phone, _) = await _phoneWithTweets(3);
    _sendCommand(phone, {'command': 'next_tweet'});
    await _until(() => _frames(phone).length == 1);
    expect((_frames(phone).last['data'] as Map)['id'], 101);

    _sendCommand(phone, {'command': 'tweet_read', 'id': 100});
    await _until(() => _frames(phone).length == 2);
    expect((_frames(phone).last['data'] as Map)['id'], 101);
    expect(_frames(phone).last['tweetIndex'], 0);
  });

  test('disposing the server while it is still binding leaves the port free', () async {
    final port = await _freePort();
    _createServer(port).dispose(); // the constructor's bind is still pending
    await Future<void>.delayed(const Duration(milliseconds: 500));

    final rebind = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
    await rebind.close();
  });

  test('saving Settings disposes the server, and the next read creates a new one', () {
    final config = ApplicationConfiguration()
      ..socketSecret = '' // no listener
      ..socketServerInternal = ''
      ..socketServerExternal = ''
      ..logDirectory = ''
      ..dataFilepath = '';
    final container = ProviderContainer(overrides: [providerConfig.overrideWith((ref) => config)]);
    addTearDown(container.dispose);
    final log = _captureLog();
    final server = container.read(providerSocketServer);
    config.notifyListeners();
    expect(log, contains('dispose')); // at once: nothing listens to the provider, the app bar only reads it
    expect(container.read(providerSocketServer), isNot(same(server)));
  });
}

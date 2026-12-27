import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rss_feed_reader/utils/misc_functions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Without a registered plugin url_launcher talks to this channel.
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final launched = <String>[];

  void mockLauncher({required bool telegramInstalled, bool telegramFails = false}) {
    launched.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      final url = (call.arguments as Map)['url'] as String;
      if (call.method == 'canLaunch') return telegramInstalled || !url.startsWith('tg:');
      if (telegramFails && call.method == 'launch' && url.startsWith('tg:')) throw PlatformException(code: 'open_error');
      if (call.method == 'launch') launched.add(url);
      return true;
    });
  }

  test('completeUrl adds a scheme only when it is missing', () {
    expect(completeUrl('https://example.com/a'), 'https://example.com/a');
    expect(completeUrl('example.com/a'), 'http://example.com/a');
  });

  test('completeUrl drops the whitespace around a link', () {
    expect(completeUrl('\n  https://example.com/a\n'), 'https://example.com/a');
  });

  test("falls back to Telegram's share page when the app does not start", () async {
    mockLauncher(telegramInstalled: true, telegramFails: true);
    await shareWithTelegram('https://example.com/a');
    expect(launched, ['https://t.me/share/url?url=https%3A%2F%2Fexample.com%2Fa']);
  });

  test("shares through Telegram's app, with the story's whole url as one parameter", () async {
    mockLauncher(telegramInstalled: true);
    await shareWithTelegram('https://example.com/a?b=1&c=2#d');
    expect(launched, hasLength(1));
    final uri = Uri.parse(launched.single);
    expect(uri.scheme, 'tg');
    expect(uri.host, 'msg_url');
    expect(uri.queryParameters, {'url': 'https://example.com/a?b=1&c=2#d'});
  });

  test("falls back to Telegram's share page without the app", () async {
    mockLauncher(telegramInstalled: false);
    await shareWithTelegram('https://example.com/a?b=1&c=2');
    expect(launched, hasLength(1));
    final uri = Uri.parse(launched.single);
    expect('${uri.scheme}://${uri.host}${uri.path}', 'https://t.me/share/url');
    expect(uri.queryParameters, {'url': 'https://example.com/a?b=1&c=2'});
  });
}

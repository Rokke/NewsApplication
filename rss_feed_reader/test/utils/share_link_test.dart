import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rss_feed_reader/utils/misc_functions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Without a registered plugin url_launcher talks to this channel.
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final launched = <String>[];

  void mockLauncher({required bool telegramInstalled}) {
    launched.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      final url = (call.arguments as Map)['url'] as String;
      if (call.method == 'canLaunch') return telegramInstalled || !url.startsWith('tg:');
      if (call.method == 'launch') launched.add(url);
      return true;
    });
  }

  test('completeUrl adds a scheme only when it is missing', () {
    expect(completeUrl('https://example.com/a'), 'https://example.com/a');
    expect(completeUrl('example.com/a'), 'http://example.com/a');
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

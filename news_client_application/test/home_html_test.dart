import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';

// HomePage draws article descriptions this way (lib/home.dart); the full page
// needs a live socket, so this covers the widget as it is used there.
void main() {
  testWidgets('HtmlWidget draws formatted description text', (tester) async {
    final tapped = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: HtmlWidget(
                    '<p>Hello <b>world</b></p><ul><li>one</li></ul><a href="https://example.com">link</a>',
                    onTapUrl: (u) {
                      tapped.add(u);
                      return true;
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Hello', findRichText: true), findsWidgets);
    expect(find.textContaining('world', findRichText: true), findsWidgets);
    expect(find.textContaining('one', findRichText: true), findsWidgets);
  });
}

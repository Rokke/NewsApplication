import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rss_feed_reader/database/database.dart';
import 'package:rss_feed_reader/screens/widgets/popups/color_picker.dart';

void main() {
  // The same dark theme lib/main.dart gives MaterialApp.theme.
  final appTheme = ThemeData(primarySwatch: Colors.deepPurple, brightness: Brightness.dark);

  testWidgets('colour picker labels follow the dark app theme', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // The test font's square glyphs overflow the picker's label row by a few pixels, with or without
    // material_ui; only that overflow is let through.
    final errors = <FlutterErrorDetails>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = errors.add;
    await tester.pumpWidget(MaterialApp(
      theme: appTheme,
      home: const Scaffold(body: CategoryPopup(1, CategoryData(id: 1, name: 'Nyheter', color: 0xFF2196F3))),
    ));
    FlutterError.onError = previousOnError;

    expect(errors.where((e) => !e.exceptionAsString().contains('RenderFlex overflowed')).map((e) => e.exceptionAsString()), isEmpty);
    expect(find.byType(ColorPicker), findsOneWidget);

    final labels = tester.widgetList<Text>(find.descendant(of: find.byType(ColorPicker), matching: find.byType(Text))).where((t) => t.style?.color != null).toList();
    expect(labels, isNotEmpty);
    for (final label in labels) {
      expect(label.style!.color!.computeLuminance(), greaterThan(0.5), reason: '"${label.data}" should be light on the dark popup');
    }
  });
}

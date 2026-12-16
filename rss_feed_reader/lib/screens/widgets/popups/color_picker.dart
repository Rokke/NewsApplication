// flutter_colorpicker is still built on package:flutter/material.dart: its dropdown needs that library's Material.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy show Material, MaterialType;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:rss_feed_reader/database/database.dart';
import 'package:rss_feed_reader/utils/ui_log.dart';

class CategoryPopup extends StatelessWidget {
  final CategoryData category;
  final int id;
  const CategoryPopup(this.id, this.category, {super.key});
  static const heroTag = 'popupHeroCategoryPopup';

  @override
  Widget build(BuildContext context) {
    int? color;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Material(
          color: Colors.purple,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: SingleChildScrollView(
            child: Container(
              constraints: const BoxConstraints.tightFor(width: 600, height: 700),
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Velg farge for ${category.name}'),
                    LayoutBuilder(
                        builder: (context, constraints) => constraints.maxWidth >= 500
                            // flutter_colorpicker still reads Theme and needs a Material from package:flutter/material.dart.
                            // The bridge hands it the app's theme (light labels), the transparent legacy Material keeps
                            // its dropdown working. Remove both once flutter_colorpicker moves to material_ui.
                            // ignore: deprecated_member_use
                            ? MaterialUiCompatibilityBridge(
                                child: legacy.Material(
                                    type: legacy.MaterialType.transparency,
                                    child: ColorPicker(pickerColor: category.color != null ? Color(category.color!) : Colors.black, onColorChanged: (c) => color = c.toARGB32())))
                            : Container()),
                    ElevatedButton(
                        onPressed: () {
                          logUi('color picker: change color');
                          Navigator.pop(context, color);
                        },
                        child: const Text('Endre farge')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

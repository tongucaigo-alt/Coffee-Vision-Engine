import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> capture(WidgetTester t, GlobalKey boundary, String name) async {
  final output =
      Platform.environment['ATLAS_UI_CAPTURE_DIR'] ??
      Platform.environment['UMAY_MOON_CAPTURE_DIR'];
  if (output == null) return;
  await t.runAsync(() async {
    final render =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(output).create(recursive: true);
    await File('$output/$name.png').writeAsBytes(png!.buffer.asUint8List());
    image.dispose();
  });
}

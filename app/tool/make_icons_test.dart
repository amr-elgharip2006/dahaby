// Draws the app icon PNGs from the in-app logo. Run, then generate the
// platform icons:
//   flutter test tool/make_icons_test.dart
//   dart run flutter_launcher_icons
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dahaby/ui/logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _write(String path, CustomPainter painter) async {
  const side = 1024.0;
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), const Size.square(side));
  final image = await recorder.endRecording().toImage(1024, 1024);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  test('app icons', () async {
    // Square: iOS and the web round it themselves.
    await _write(
      'assets/icon/icon.png',
      const DahabyLogoPainter(cornerRadius: 0),
    );
    // Android before 8: the rounded mark as it is.
    await _write('assets/icon/icon_round.png', const DahabyLogoPainter());
    // Android 8+: the mark alone in the middle; the launcher shapes the rest.
    await _write(
      'assets/icon/foreground.png',
      const DahabyLogoPainter(background: false, inset: 0.2),
    );
    // The adaptive background: the gold square edge to edge.
    await _write('assets/icon/background.png', const _Gold());
  });
}

class _Gold extends CustomPainter {
  const _Gold();
  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas.drawRect(
      box,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFFF6DC8C), Color(0xFFE9BE4C), Color(0xFFC99416)],
        ).createShader(box),
    );
  }

  @override
  bool shouldRepaint(_Gold oldDelegate) => false;
}

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

void main() async {
  // Create a simple bee icon
  final iconData = await createBeeIcon();

  // Save as PNG
  final file = File('assets/images/app_icon.png');
  await file.writeAsBytes(iconData);

  print('✅ Bee icon created successfully!');
}

Future<Uint8List> createBeeIcon() async {
  // Create a 512x512 canvas
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 512, 512));

  // Background circle
  final backgroundPaint = Paint()
    ..color =
        const Color(0xFFFFD700) // Gold
    ..style = PaintingStyle.fill;

  canvas.drawCircle(const Offset(256, 256), 240, backgroundPaint);

  // Bee body (yellow with black stripes)
  final beeBodyPaint = Paint()
    ..color = const Color(0xFFFFD700)
    ..style = PaintingStyle.fill;

  // Main body
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(256, 280), width: 90, height: 160),
    beeBodyPaint,
  );

  // Head
  canvas.drawCircle(const Offset(256, 200), 35, beeBodyPaint);

  // Black stripes
  final stripePaint = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.fill;

  for (int i = 0; i < 5; i++) {
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(256, 240 + (i * 20)),
        width: 72,
        height: 12,
      ),
      stripePaint,
    );
  }

  // Eyes (blue glowing)
  final eyePaint = Paint()
    ..color = const Color(0xFF00BFFF)
    ..style = PaintingStyle.fill;

  canvas.drawCircle(const Offset(240, 190), 12, eyePaint);
  canvas.drawCircle(const Offset(272, 190), 12, eyePaint);

  // White eye centers
  final whitePaint = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.fill;

  canvas.drawCircle(const Offset(240, 190), 6, whitePaint);
  canvas.drawCircle(const Offset(272, 190), 6, whitePaint);

  // Wings (transparent blue)
  final wingPaint = Paint()
    ..color = const Color(0x8000BFFF)
    ..style = PaintingStyle.fill;

  canvas.drawOval(
    Rect.fromCenter(center: const Offset(200, 220), width: 70, height: 50),
    wingPaint,
  );
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(312, 220), width: 70, height: 50),
    wingPaint,
  );

  // Antennae
  final antennaPaint = Paint()
    ..color = Colors.black
    ..strokeWidth = 4
    ..style = PaintingStyle.stroke;

  canvas.drawLine(const Offset(240, 170), const Offset(230, 150), antennaPaint);
  canvas.drawLine(const Offset(272, 170), const Offset(282, 150), antennaPaint);

  // Antennae tips (blue glowing)
  canvas.drawCircle(const Offset(230, 150), 4, eyePaint);
  canvas.drawCircle(const Offset(282, 150), 4, eyePaint);

  // Convert to image
  final picture = recorder.endRecording();
  final image = await picture.toImage(512, 512);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);

  return byteData!.buffer.asUint8List();
}

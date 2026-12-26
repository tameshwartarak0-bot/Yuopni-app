import 'dart:math';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

// naam, nishan, sticker, beauty
const camEffects = [
  ["Normal","✨","None",0.0], ["Chashma","🕶️","Glasses",0.7],
  ["iPhone","📱","None",0.6], ["Gora","🤍","None",1.0],
  ["Rosy","🌸","None",0.8], ["Crown","👑","Crown",0.7],
  ["Dog","🐶","Dog",0.5], ["Angel","😇","Angel",0.9],
  ["Dil","❤️","Heart",0.7], ["Chamak","⭐","Sparkle",0.8],
  ["Clear","💎","None",0.6], ["Fresh","🌿","None",0.6],
  ["Natural","🍃","None",0.3], ["Chashma Pro","😎","Glasses",0.9],
  ["Raja","🤴","Crown",0.9], ["Pyar","💕","Heart",1.0],
  ["Star","🌟","Sparkle",0.7], ["Soft","☁️","None",1.0],
  ["Hero","🔥","Glasses",0.6], ["Cutie","🥰","Dog",0.9],
  ["Glow","💡","Sparkle",1.0], ["VIP","👑","Glasses",1.0],
];

ColorFilter beautyFilter(double beauty) {
  double b = beauty * 28, s = 1.0 + beauty * 0.14;
  return ColorFilter.matrix([s,0,0,0,b, 0,s,0,0,b, 0,0,s,0,b, 0,0,0,1,0]);
}

// Chashma aankh ke hisab se, baaki sticker chehre ke hisab se
List<Widget> buildStickers({
  required Size screen, required List<Face> faces,
  required Size? imgSize, required String sticker,
  required List<CameraDescription> cameras, required int selCam,
}) {
  if (sticker == "None" || faces.isEmpty || imgSize == null) return [];
  bool front = cameras.isNotEmpty &&
      cameras[selCam].lensDirection == CameraLensDirection.front;
  double scale = max(screen.width / imgSize.width, screen.height / imgSize.height);
  double offX = (screen.width - imgSize.width * scale) / 2;
  double offY = (screen.height - imgSize.height * scale) / 2;
  List<Widget> out = [];

  for (var face in faces) {
    var le = face.landmarks[FaceLandmarkType.leftEye];
    var re = face.landmarks[FaceLandmarkType.rightEye];

    if (sticker == "Glasses" && le != null && re != null) {
      double lx = le.position.x * scale + offX, ly = le.position.y * scale + offY;
      double rx = re.position.x * scale + offX, ry = re.position.y * scale + offY;
      if (front) { lx = screen.width - lx; rx = screen.width - rx; }
      double dist = sqrt(pow(rx - lx, 2) + pow(ry - ly, 2));
      double w = dist * 2.9, h = w * 0.42;
      out.add(Positioned(
        left: (lx + rx) / 2 - w / 2, top: (ly + ry) / 2 - h / 2,
        width: w, height: h,
        child: Transform.rotate(angle: atan2(ry - ly, rx - lx),
          child: CustomPaint(painter: GlassesPainter()))));
      continue;
    }

    final r = face.boundingBox;
    double w = r.width * scale, h = r.height * scale;
    double left = r.left * scale + offX, top = r.top * scale + offY;
    if (front) left = screen.width - left - w;
    String emoji = {"Dog":"🐶","Crown":"👑","Heart":"❤️",
                    "Sparkle":"✨","Angel":"😇"}[sticker] ?? "";
    if (emoji.isEmpty) continue;
    out.add(Positioned(left: left, top: top - h * 0.45, width: w,
      child: Center(child: Text(emoji, style: TextStyle(fontSize: w * 0.7)))));
  }
  return out;
}

class GlassesPainter extends CustomPainter {
  @override void paint(Canvas canvas, Size size) {
    final frame = Paint()..color = Colors.black;
    final glass = Paint()..color = const Color(0xE61A2420);
    final shine = Paint()..color = Colors.white.withOpacity(0.18);
    double w = size.width, h = size.height;
    RRect left = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.02, h * 0.04, w * 0.42, h * 0.92),
      topLeft: Radius.circular(w * 0.04), topRight: Radius.circular(w * 0.04),
      bottomLeft: Radius.circular(w * 0.10), bottomRight: Radius.circular(w * 0.08));
    RRect right = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.56, h * 0.04, w * 0.42, h * 0.92),
      topLeft: Radius.circular(w * 0.04), topRight: Radius.circular(w * 0.04),
      bottomLeft: Radius.circular(w * 0.08), bottomRight: Radius.circular(w * 0.10));
    canvas.drawRect(Rect.fromLTWH(0, h * 0.10, w * 0.05, h * 0.16), frame);
    canvas.drawRect(Rect.fromLTWH(w * 0.95, h * 0.10, w * 0.05, h * 0.16), frame);
    canvas.drawRect(Rect.fromLTWH(w * 0.42, h * 0.16, w * 0.16, h * 0.14), frame);
    canvas.drawRRect(left, frame);
    canvas.drawRRect(right, frame);
    canvas.drawRRect(left.deflate(w * 0.018), glass);
    canvas.drawRRect(right.deflate(w * 0.018), glass);
    Path s1 = Path()..moveTo(w*0.10,h*0.85)..lineTo(w*0.24,h*0.12)
      ..lineTo(w*0.32,h*0.12)..lineTo(w*0.18,h*0.85)..close();
    Path s2 = Path()..moveTo(w*0.64,h*0.85)..lineTo(w*0.78,h*0.12)
      ..lineTo(w*0.86,h*0.12)..lineTo(w*0.72,h*0.85)..close();
    canvas.save(); canvas.clipRRect(left.deflate(w * 0.018));
    canvas.drawPath(s1, shine); canvas.restore();
    canvas.save(); canvas.clipRRect(right.deflate(w * 0.018));
    canvas.drawPath(s2, shine); canvas.restore();
  }
  @override bool shouldRepaint(covariant CustomPainter old) => false;
}
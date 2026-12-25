import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:http/http.dart' as http;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'upload_page.dart';

class StickerItem {
  String url;
  double x, y, size;
  StickerItem({required this.url, this.x = 100, this.y = 200, this.size = 120});
}

class ARFilterPage extends StatefulWidget {
  const ARFilterPage({super.key});
  @override State<ARFilterPage> createState() => _ARFilterPageState();
}

class _ARFilterPageState extends State<ARFilterPage> {
  CameraController? _cam;
  List<CameraDescription>? _cams;
  int _camIndex = 1;
  bool _camInit = false;
  String _camError = "";

  bool _aiMode = true;
  final FaceDetector _faceDetector = FaceDetector(options: FaceDetectorOptions(enableLandmarks: true, enableClassification: true, enableTracking: true, performanceMode: FaceDetectorMode.fast));
  bool _isDetecting = false;
  Rect? _faceRect;
  Size? _imageSize;

  String _aiFilter = "Glasses";
  List<StickerItem> _stickers = [];
  List<String> _stickerUrls = [];
  bool _loadingStickers = false;
  String _selectedColorFilter = "Beauty";

  static const String _giphyKey = "dc6zaTOxFJmzC";

  // ✅ Beauty = chamak + rang saaf + naram, sirf safed parda nahi
  List<double> get _matrix {
    switch (_selectedColorFilter) {
      case "Beauty":
        return [1.12, 0, 0, 0, 18, 0, 1.08, 0, 0, 12, 0, 0, 1.05, 0, 8, 0, 0, 0, 1, 0];
      case "Warm":
        return [1.15, 0, 0, 0, 10, 0, 1.02, 0, 0, 0, 0, 0, 0.88, 0, -10, 0, 0, 0, 1, 0];
      case "Cool":
        return [0.92, 0, 0, 0, -5, 0, 1.02, 0, 0, 0, 0, 0, 1.18, 0, 12, 0, 0, 0, 1, 0];
      case "Pink":
        return [1.14, 0, 0, 0, 14, 0, 0.98, 0, 0, 2, 0, 0, 1.06, 0, 10, 0, 0, 0, 1, 0];
      default:
        return [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0];
    }
  }

  @override void initState() {
    super.initState();
    _initCam();
    _getStickers("funny");
  }

  Future<void> _initCam() async {
    try {
      _cams = await availableCameras();
      if (_cams == null || _cams!.isEmpty) {
        if (mounted) setState(() => _camError = "Camera nahi mila");
        return;
      }
      int frontIdx = _cams!.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
      if (frontIdx != -1 && _cam == null) _camIndex = frontIdx;

      // ✅ FIX 1 - nv21 format, AI yahi samajhta hai
      _cam = CameraController(_cams![_camIndex], ResolutionPreset.medium, enableAudio: false, imageFormatGroup: ImageFormatGroup.nv21);
      await _cam!.initialize();
      if (mounted) setState(() => _camInit = true);
      if (_aiMode) _startFaceDetection();
    } catch (e) {
      if (mounted) setState(() => _camError = "Camera Permission do: $e");
    }
  }

  Future<void> _startFaceDetection() async {
    if (_cam == null || !_camInit) return;
    try {
      await _cam!.startImageStream((CameraImage image) async {
        if (_isDetecting || !_aiMode) return;
        _isDetecting = true;
        try {
          InputImage? input = _convertImage(image);
          if (input != null) {
            List<Face> faces = await _faceDetector.processImage(input);
            if (!mounted) return;
            if (faces.isNotEmpty) {
              setState(() {
                _faceRect = faces.first.boundingBox;
                // ✅ FIX 2 - Photo ghumi hui hai, lambai-chaudai ulta lo
                _imageSize = Size(image.height.toDouble(), image.width.toDouble());
              });
            } else {
              setState(() => _faceRect = null);
            }
          }
        } catch (_) {} finally {
          _isDetecting = false;
        }
      });
    } catch (_) {}
  }

  InputImage? _convertImage(CameraImage image) {
    try {
      // ✅ FIX 3 - Asli ghumaav batao AI ko, 0 nahi
      int sensor = _cams![_camIndex].sensorOrientation;
      final rotation = InputImageRotationValue.fromRawValue(sensor) ?? InputImageRotation.rotation270deg;
      final meta = InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: InputImageFormat.nv21,
        bytesPerRow: image.planes[0].bytesPerRow,
      );
      return InputImage.fromBytes(bytes: image.planes[0].bytes, metadata: meta);
    } catch (_) { return null; }
  }

  Future<void> _switchCam() async {
    if (_cams == null || _cams!.length < 2) return;
    try { await _cam?.stopImageStream(); } catch (_) {}
    _camIndex = _camIndex == 0 ? 1 : 0;
    await _cam?.dispose();
    _cam = null;
    if (mounted) setState(() { _camInit = false; _faceRect = null; });
    await _initCam();
  }

  Future<void> _toggleAi() async {
    setState(() { _aiMode = !_aiMode; _faceRect = null; });
    if (_aiMode) {
      _startFaceDetection();
    } else {
      try { await _cam?.stopImageStream(); } catch (_) {}
    }
  }

  Future<void> _getStickers(String q) async {
    setState(() => _loadingStickers = true);
    try {
      String query = q.isEmpty ? "funny" : q;
      final res = await http.get(Uri.parse("https://api.giphy.com/v1/stickers/search?api_key=$_giphyKey&q=${Uri.encodeComponent(query)}&limit=50&rating=g"));
      if (res.statusCode == 200) {
        List data = jsonDecode(res.body)['data'] ?? [];
        List<String> urls = [];
        for (var e in data) {
          String? u = e['images']?['fixed_width']?['url'] ?? e['images']?['original']?['url'];
          if (u != null && u.isNotEmpty) urls.add(u.toString());
        }
        if (mounted) setState(() => _stickerUrls = urls);
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _loadingStickers = false);
    }
  }

  void _openStickerSheet() {
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.black, builder: (_) {
      return StatefulBuilder(builder: (c, setM) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.75,
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[700], borderRadius: BorderRadius.circular(10))),
            const SizedBox(height: 12),
            const Text("Sticker Search karo 🎭", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            TextField(style: const TextStyle(color: Colors.white), decoration: InputDecoration(prefixIcon: const Icon(Icons.search, color: Colors.white54), hintText: "Funny, Love, Birthday...", hintStyle: const TextStyle(color: Colors.white54), filled: true, fillColor: Colors.white10, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))), onSubmitted: (v) { _getStickers(v); setM(() {}); }),
            const SizedBox(height: 10),
            Expanded(child: _loadingStickers ? const Center(child: CircularProgressIndicator(color: Colors.pink)) : _stickerUrls.isEmpty ? const Center(child: Text("Koi Sticker nahi mila", style: TextStyle(color: Colors.white54))) : GridView.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 8, mainAxisSpacing: 8), itemCount: _stickerUrls.length, itemBuilder: (_, i) => GestureDetector(onTap: () { setState(() => _stickers.add(StickerItem(url: _stickerUrls[i]))); Navigator.pop(context); }, child: Container(decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(10)), child: Image.network(_stickerUrls[i], fit: BoxFit.contain))))),
          ]),
        );
      });
    });
  }

  Widget _buildAiFilter() {
    if (!_aiMode || _faceRect == null || _imageSize == null) return const SizedBox.shrink();
    return LayoutBuilder(builder: (_, box) {
      double scaleX = box.maxWidth / _imageSize!.width;
      double scaleY = box.maxHeight / _imageSize!.height;
      double left = _faceRect!.left * scaleX;
      double top = _faceRect!.top * scaleY;
      double w = _faceRect!.width * scaleX;
      double h = _faceRect!.height * scaleY;
      // ✅ Front camera sheeshe jaisa dikhta hai, ulta karo
      if (_cams![_camIndex].lensDirection == CameraLensDirection.front) {
        left = box.maxWidth - left - w;
      }

      if (_aiFilter == "Glasses") {
        // ✅ Asli kaala chashma, emoji nahi. Aankhon wali jagah pe baithega
        return Positioned(
          left: left - w * 0.06, top: top + h * 0.24, width: w * 1.12, height: w * 0.42,
          child: CustomPaint(painter: _GlassesPainter()),
        );
      }
      if (_aiFilter == "Dog") {
        return Positioned(
          left: left - w * 0.1, top: top - h * 0.45, width: w * 1.2, height: h * 1.1,
          child: const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [Text("🐶", style: TextStyle(fontSize: 50)), Text("🐶", style: TextStyle(fontSize: 50))]),
        );
      }
      if (_aiFilter == "Crown") {
        return Positioned(left: left + w * 0.1, top: top - h * 0.35, width: w * 0.8, child: const Center(child: Text("👑", style: TextStyle(fontSize: 60))));
      }
      if (_aiFilter == "Cat") {
        return Positioned(left: left, top: top - h * 0.3, width: w, child: const Center(child: Text("🐱", style: TextStyle(fontSize: 60))));
      }
      if (_aiFilter == "Beauty") {
        return Positioned(left: left, top: top, width: w, height: h, child: Container(decoration: BoxDecoration(color: Colors.white.withOpacity(0.10), borderRadius: BorderRadius.circular(100))));
      }
      return const SizedBox.shrink();
    });
  }

  Future<void> _takePhoto() async {
    if (_cam == null || !_camInit) return;
    try {
      try { await _cam!.stopImageStream(); } catch (_) {}
      XFile f = await _cam!.takePicture();
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => UploadPage(prefile: File(f.path), isVideo: false))).then((_) {
        if (mounted && _aiMode) _startFaceDetection();
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  @override void dispose() { _faceDetector.close(); _cam?.dispose(); super.dispose(); }

  @override Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white), title: const Text("AI Camera 🤖", style: TextStyle(color: Colors.white)), actions: [
        TextButton.icon(onPressed: _toggleAi, icon: Icon(_aiMode ? Icons.smart_toy : Icons.smart_toy_outlined, color: _aiMode ? Colors.green : Colors.white54, size: 18), label: Text(_aiMode ? "AI ON" : "AI OFF", style: TextStyle(color: _aiMode ? Colors.green : Colors.white54, fontSize: 12, fontWeight: FontWeight.bold))),
        IconButton(icon: const Icon(Icons.switch_camera), onPressed: _switchCam),
      ]),
      body: Column(children: [
        Expanded(child: Stack(children: [
          _camError.isNotEmpty
              ? Center(child: Text(_camError, style: const TextStyle(color: Colors.white54)))
              : _camInit && _cam != null
                  // ✅ Beauty/rang pure camera pe lage
                  ? Positioned.fill(child: ColorFiltered(colorFilter: ColorFilter.matrix(_matrix), child: CameraPreview(_cam!)))
                  : const Center(child: CircularProgressIndicator(color: Colors.pink)),
          _buildAiFilter(),
          for (int i = 0; i < _stickers.length; i++)
            Positioned(left: _stickers[i].x, top: _stickers[i].y, child: GestureDetector(onPanUpdate: (d) => setState(() { _stickers[i].x += d.delta.dx; _stickers[i].y += d.delta.dy; }), onDoubleTap: () => setState(() => _stickers.removeAt(i)), child: Image.network(_stickers[i].url, width: _stickers[i].size, height: _stickers[i].size))),
          if (_aiMode && _faceRect == null)
            Positioned(top: 12, left: 0, right: 0, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: const Text("Chehra Camera ke saamne lao - AI dhoondh raha hai...", style: TextStyle(color: Colors.white, fontSize: 12))))),
          if (_aiMode && _faceRect != null)
            Positioned(top: 12, left: 0, right: 0, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.green.withOpacity(0.8), borderRadius: BorderRadius.circular(20)), child: const Text("AI Face Mil Gaya ✅ - Hil ke dekho", style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))))),
        ])),
        Container(height: 70, color: Colors.black, padding: const EdgeInsets.symmetric(vertical: 8), child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
          for (var f in ["None", "Glasses", "Dog", "Crown", "Cat", "Beauty"])
            GestureDetector(
              onTap: () => setState(() => _aiFilter = f),
              child: Container(margin: const EdgeInsets.only(right: 10), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: _aiFilter == f ? Colors.pink : Colors.white10, borderRadius: BorderRadius.circular(20)), child: Center(child: Text(f == "Glasses" ? "🕶️ Chashma" : f == "Dog" ? "🐶 Dog" : f == "Crown" ? "👑 Crown" : f == "Cat" ? "🐱 Cat" : f == "Beauty" ? "✨ Beauty" : "🚫 None", style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)))),
            ),
        ])),
        SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: ["Normal", "Beauty", "Warm", "Cool", "Pink"].map((f) => Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(f, style: const TextStyle(fontSize: 11)), selected: _selectedColorFilter == f, selectedColor: Colors.pink, onSelected: (_) => setState(() => _selectedColorFilter = f)))).toList())),
        Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), color: Colors.black, child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          Column(children: [IconButton(onPressed: _openStickerSheet, icon: const Icon(Icons.emoji_emotions, color: Colors.yellow, size: 30)), const Text("Sticker", style: TextStyle(color: Colors.white, fontSize: 11))]),
          GestureDetector(onTap: _takePhoto, child: Container(width: 70, height: 70, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.pink, width: 3)), child: const Icon(Icons.camera_alt, color: Colors.black, size: 30))),
          Column(children: [IconButton(onPressed: () => setState(() => _stickers.clear()), icon: const Icon(Icons.clear_all, color: Colors.white, size: 26)), const Text("Clear", style: TextStyle(color: Colors.white, fontSize: 11))]),
        ])),
      ]),
    );
  }
}

// ✅ Kaala chashma khud banaya hua, Instagram wale jaisa
class _GlassesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final frame = Paint()..color = Colors.black..style = PaintingStyle.fill;
    final glass = Paint()..color = const Color(0xE61A2420)..style = PaintingStyle.fill;
    final shine = Paint()..color = Colors.white.withOpacity(0.18)..style = PaintingStyle.fill;

    double w = size.width, h = size.height;
    double lensW = w * 0.42, lensH = h * 0.92;

    RRect leftLens = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.02, h * 0.04, lensW, lensH),
      topLeft: Radius.circular(w * 0.04), topRight: Radius.circular(w * 0.04),
      bottomLeft: Radius.circular(w * 0.10), bottomRight: Radius.circular(w * 0.08),
    );
    RRect rightLens = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.56, h * 0.04, lensW, lensH),
      topLeft: Radius.circular(w * 0.04), topRight: Radius.circular(w * 0.04),
      bottomLeft: Radius.circular(w * 0.08), bottomRight: Radius.circular(w * 0.10),
    );

    // Kaan wali dandi
    canvas.drawRect(Rect.fromLTWH(0, h * 0.10, w * 0.05, h * 0.16), frame);
    canvas.drawRect(Rect.fromLTWH(w * 0.95, h * 0.10, w * 0.05, h * 0.16), frame);
    // Beech wala pul
    canvas.drawRect(Rect.fromLTWH(w * 0.42, h * 0.16, w * 0.16, h * 0.14), frame);

    canvas.drawRRect(leftLens, frame);
    canvas.drawRRect(rightLens, frame);
    canvas.drawRRect(leftLens.deflate(w * 0.018), glass);
    canvas.drawRRect(rightLens.deflate(w * 0.018), glass);

    // Sheeshe pe chamak
    Path s1 = Path()
      ..moveTo(w * 0.10, h * 0.85)..lineTo(w * 0.24, h * 0.12)
      ..lineTo(w * 0.32, h * 0.12)..lineTo(w * 0.18, h * 0.85)..close();
    Path s2 = Path()
      ..moveTo(w * 0.64, h * 0.85)..lineTo(w * 0.78, h * 0.12)
      ..lineTo(w * 0.86, h * 0.12)..lineTo(w * 0.72, h * 0.85)..close();
    canvas.save();
    canvas.clipRRect(leftLens.deflate(w * 0.018));
    canvas.drawPath(s1, shine);
    canvas.restore();
    canvas.save();
    canvas.clipRRect(rightLens.deflate(w * 0.018));
    canvas.drawPath(s2, shine);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
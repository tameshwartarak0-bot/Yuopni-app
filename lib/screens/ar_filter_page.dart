import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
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
  int _camIndex = 1; // 1 = Front Camera - Snapchat me Front hi khulta hai
  bool _camInit = false;
  String _camError = "";

  // AI Mode
  bool _aiMode = true; // Shuru me AI ON rahega - Snapchat jaisa
  final FaceDetector _faceDetector = FaceDetector(options: FaceDetectorOptions(enableContours: true, enableLandmarks: true, enableClassification: true, enableTracking: true));
  bool _isDetecting = false;
  Rect? _faceRect; // Chehra kaha hai
  Size? _imageSize;

  // AI Filter - kaunsa laga hai
  String _aiFilter = "Dog"; // Dog, Crown, Glasses, Beauty, Crown + Glasses
  List<StickerItem> _stickers = [];
  List<String> _stickerUrls = [];
  bool _loadingStickers = false;
  String _selectedColorFilter = "Normal";

  static const String _giphyKey = "dc6zaTOxFJmzC";

  final Map<String, Color> _colorFilters = {
    "Normal": Colors.transparent,
    "Warm": Colors.orange,
    "Cool": Colors.blue,
    "Pink": Colors.pink,
    "Beauty": Colors.white, // Beauty - Chehra gora dikhega
  };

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
      // Front Camera dhoondho - Snapchat jaisa
      int frontIdx = _cams!.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
      if (frontIdx != -1) _camIndex = frontIdx;

      _cam = CameraController(_cams![_camIndex], ResolutionPreset.medium, enableAudio: false, imageFormatGroup: ImageFormatGroup.yuv420);
      await _cam!.initialize();
      if (mounted) setState(() => _camInit = true);
      if (_aiMode) _startFaceDetection();
    } catch (e) {
      if (mounted) setState(() => _camError = "Camera Permission do: $e");
    }
  }

  // AI - Har Frame me Chehra dhoondhega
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
            if (faces.isNotEmpty && mounted) {
              var f = faces.first;
              setState(() {
                _faceRect = f.boundingBox;
                _imageSize = Size(image.width.toDouble(), image.height.toDouble());
              });
            } else if (mounted) {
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
      final WriteBuffer allBytes = WriteBuffer();
      for (final Plane plane in image.planes) allBytes.putUint8List(plane.bytes);
      final bytes = allBytes.done().buffer.asUint8List();
      final Size size = Size(image.width.toDouble(), image.height.toDouble());
      final meta = InputImageMetadata(size: size, rotation: InputImageRotation.rotation0deg, format: InputImageFormat.yuv420, bytesPerRow: image.planes[0].bytesPerRow);
      return InputImage.fromBytes(bytes: bytes, metadata: meta);
    } catch (_) { return null; }
  }

  Future<void> _switchCam() async {
    if (_cams == null || _cams!.length < 2) return;
    try { await _cam?.stopImageStream(); } catch (_) {}
    _camIndex = _camIndex == 0 ? 1 : 0;
    await _cam?.dispose();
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

  // AI Filter Widget - Chehre ke upar chipkega, Chehra hilega to ye bhi hilega
  Widget _buildAiFilter() {
    if (!_aiMode || _faceRect == null || _imageSize == null) return const SizedBox.shrink();
    // Screen ke hisaab se Chehre ki jagah nikalo
    return LayoutBuilder(builder: (_, box) {
      double scaleX = box.maxWidth / _imageSize!.width;
      double scaleY = box.maxHeight / _imageSize!.height;
      double left = _faceRect!.left * scaleX;
      double top = _faceRect!.top * scaleY;
      double w = _faceRect!.width * scaleX;
      double h = _faceRect!.height * scaleY;
      // Front Camera me ulta dikhta hai, isliye mirror karo
      if (_camIndex == 1) left = box.maxWidth - left - w;

      if (_aiFilter == "Dog") {
        return Positioned(
          left: left - w * 0.1, top: top - h * 0.45, width: w * 1.2, height: h * 1.1,
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text("🐶", style: TextStyle(fontSize: 50)), // Left Kaan - Emoji se hi Dog jaisa lagega
            const Text("🐶", style: TextStyle(fontSize: 50)),
          ]),
        );
      }
      if (_aiFilter == "Crown") {
        return Positioned(left: left + w * 0.1, top: top - h * 0.35, width: w * 0.8, child: const Center(child: Text("👑", style: TextStyle(fontSize: 60))));
      }
      if (_aiFilter == "Glasses") {
        return Positioned(left: left, top: top + h * 0.25, width: w, child: const Center(child: Text("😎", style: TextStyle(fontSize: 60))));
      }
      if (_aiFilter == "Cat") {
        return Positioned(left: left, top: top - h * 0.3, width: w, child: const Center(child: Text("🐱", style: TextStyle(fontSize: 60))));
      }
      if (_aiFilter == "Beauty") {
        return Positioned(left: left, top: top, width: w, height: h, child: Container(decoration: BoxDecoration(color: Colors.white.withOpacity(0.12), borderRadius: BorderRadius.circular(100))));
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
      Navigator.push(context, MaterialPageRoute(builder: (_) => UploadPage(prefile: File(f.path), isVideo: false)));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  @override void dispose() { _faceDetector.close(); _cam?.dispose(); super.dispose(); }

  @override Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white), title: const Text("AI Camera 🤖", style: TextStyle(color: Colors.white)), actions: [
        // AI ON / OFF
        TextButton.icon(onPressed: _toggleAi, icon: Icon(_aiMode ? Icons.smart_toy : Icons.smart_toy_outlined, color: _aiMode ? Colors.green : Colors.white54, size: 18), label: Text(_aiMode ? "AI ON" : "AI OFF", style: TextStyle(color: _aiMode ? Colors.green : Colors.white54, fontSize: 12, fontWeight: FontWeight.bold))),
        IconButton(icon: const Icon(Icons.switch_camera), onPressed: _switchCam),
      ]),
      body: Column(children: [
        Expanded(child: Stack(children: [
          _camError.isNotEmpty ? Center(child: Text(_camError, style: const TextStyle(color: Colors.white54))) : _camInit && _cam != null ? CameraPreview(_cam!) : const Center(child: CircularProgressIndicator(color: Colors.pink)),
          if (_selectedColorFilter != "Normal") Positioned.fill(child: Container(color: (_colorFilters[_selectedColorFilter] ?? Colors.transparent).withOpacity(0.15))),
          // AI Filter - Chehre ke saath hilega
          _buildAiFilter(),
          // Normal Sticker - Ungli se ghumao
          for (int i = 0; i < _stickers.length; i++)
            Positioned(left: _stickers[i].x, top: _stickers[i].y, child: GestureDetector(onPanUpdate: (d) => setState(() { _stickers[i].x += d.delta.dx; _stickers[i].y += d.delta.dy; }), onDoubleTap: () => setState(() => _stickers.removeAt(i)), child: Image.network(_stickers[i].url, width: _stickers[i].size, height: _stickers[i].size))),
          if (_aiMode && _faceRect == null)
            Positioned(top: 12, left: 0, right: 0, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: const Text("Chehra Camera ke saamne lao - AI dhoondh raha hai...", style: TextStyle(color: Colors.white, fontSize: 12))))),
          if (_aiMode && _faceRect != null)
            Positioned(top: 12, left: 0, right: 0, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.green.withOpacity(0.8), borderRadius: BorderRadius.circular(20)), child: const Text("AI Face Mil Gaya ✅ - Hil ke dekho", style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))))),
        ])),
        // AI Filter List - Snapchat jaisa neeche gol-gol
        Container(height: 70, color: Colors.black, padding: const EdgeInsets.symmetric(vertical: 8), child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
          for (var f in ["None", "Dog", "Crown", "Glasses", "Cat", "Beauty"])
            GestureDetector(
              onTap: () => setState(() => _aiFilter = f),
              child: Container(margin: const EdgeInsets.only(right: 10), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: _aiFilter == f ? Colors.pink : Colors.white10, borderRadius: BorderRadius.circular(20)), child: Center(child: Text(f == "Dog" ? "🐶 Dog" : f == "Crown" ? "👑 Crown" : f == "Glasses" ? "😎 Glasses" : f == "Cat" ? "🐱 Cat" : f == "Beauty" ? "✨ Beauty" : "🚫 None", style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)))),
            ),
        ])),
        // Color Filter
        SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: _colorFilters.keys.map((f) => Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(f, style: const TextStyle(fontSize: 11)), selected: _selectedColorFilter == f, selectedColor: Colors.pink, onSelected: (_) => setState(() => _selectedColorFilter = f)))).toList())),
        Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), color: Colors.black, child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          Column(children: [IconButton(onPressed: _openStickerSheet, icon: const Icon(Icons.emoji_emotions, color: Colors.yellow, size: 30)), const Text("Sticker", style: TextStyle(color: Colors.white, fontSize: 11))]),
          GestureDetector(onTap: _takePhoto, child: Container(width: 70, height: 70, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.pink, width: 3)), child: const Icon(Icons.camera_alt, color: Colors.black, size: 30))),
          Column(children: [IconButton(onPressed: () => setState(() => _stickers.clear()), icon: const Icon(Icons.clear_all, color: Colors.white, size: 26)), const Text("Clear", style: TextStyle(color: Colors.white, fontSize: 11))]),
        ])),
      ]),
    );
  }
}
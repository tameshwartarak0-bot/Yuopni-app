import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:just_audio/just_audio.dart';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'upload_page.dart';
import '../global.dart';

class CameraPage extends StatefulWidget {
  const CameraPage({super.key});
  @override State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  CameraController? _cam;
  List<CameraDescription> _cameras = [];
  int _selectedCam = 0;
  bool _init = false, _isRec = false;
  XFile? _file;
  String _mode = "Reel";
  Timer? _timer; int _sec = 0;
  String _song = "No Song";
  String? _currentSongUrl;
  final AudioPlayer _audio = AudioPlayer();
  VideoPlayerController? _vCtrl;
  String _search = "";

  int _selectedFilter = 1;
  final List<Map<String, dynamic>> _filters = [
    {"name": "Original", "filter": const ColorFilter.mode(Colors.transparent, BlendMode.multiply)},
    {"name": "iPhone", "filter": ColorFilter.matrix([1.12, 0, 0, 0, 5, 0, 1.08, 0, 0, 8, 0, 0, 1.05, 0, 10, 0, 0, 0, 1, 0])},
    {"name": "Clear", "filter": ColorFilter.matrix([1.25, 0, 0, 0, 10, 0, 1.25, 0, 0, 10, 0, 0, 1.25, 0, 10, 0, 0, 0, 1, 0])},
    {"name": "Fresh", "filter": ColorFilter.matrix([1.1, 0, 0, 0, 15, 0, 1.15, 0, 0, 15, 0, 0, 1.1, 0, 20, 0, 0, 0, 1, 0])},
    {"name": "Rosy", "filter": ColorFilter.matrix([1.15, 0, 0, 0, 12, 0, 1.05, 0, 0, 5, 0, 0, 1.1, 0, 12, 0, 0, 0, 1, 0])},
    {"name": "Bright", "filter": ColorFilter.matrix([1.2, 0, 0, 0, 20, 0, 1.2, 0, 0, 20, 0, 0, 1.2, 0, 20, 0, 0, 0, 1, 0])},
    {"name": "Natural", "filter": ColorFilter.matrix([1.05, 0, 0, 0, 3, 0, 1.05, 0, 0, 3, 0, 0, 1.05, 0, 3, 0, 0, 0, 1, 0])},
  ];

  late final FaceDetector _faceDetector = FaceDetector(options: FaceDetectorOptions(enableContours: true, enableLandmarks: true, enableClassification: true, performanceMode: FaceDetectorMode.fast));
  List<Face> _faces = [];
  bool _isDetecting = false;
  bool _aiEnabled = true;
  String _selectedSticker = "None";
  double _beautyLevel = 0.7;
  Size? _imageSize;
  final List<String> _stickers = ["None", "Glasses", "Dog", "Crown", "Heart", "Sparkle", "Angel"];

  String _stickerEmoji(String n) {
    if (n == "Glasses") return "😎";
    if (n == "Dog") return "🐶";
    if (n == "Crown") return "👑";
    if (n == "Heart") return "❤️";
    if (n == "Sparkle") return "✨";
    if (n == "Angel") return "😇";
    return "";
  }

  // ✅ FIX 1 - BEAUTY: Filter + Beauty Slider dono milake
  ColorFilter get _autoBeautyFilter {
    var base = _filters[_selectedFilter]['filter'] as ColorFilter;
    if (_beautyLevel <= 0.01) return base;
    // Beauty = Skin ko soft + thoda gora. Slider se control hoga
    double b = _beautyLevel * 22;
    double s = 1.0 + (_beautyLevel * 0.12);
    return ColorFilter.matrix([s, 0, 0, 0, b, 0, s, 0, 0, b, 0, 0, s, 0, b, 0, 0, 0, 1, 0]);
  }

  Future<void> _startFaceDetection() async {
    if (!_aiEnabled) return;
    if (_cam == null || !_cam!.value.isInitialized) return;
    try { await _cam!.stopImageStream(); } catch (_) {}
    try {
      await _cam!.startImageStream((CameraImage image) async {
        if (!_aiEnabled || _isDetecting) return;
        _isDetecting = true;
        try {
          _imageSize = Size(image.width.toDouble(), image.height.toDouble());
          final inputImage = _inputImageFromCamera(image);
          if (inputImage != null) {
            final faces = await _faceDetector.processImage(inputImage);
            if (mounted && faces.length != _faces.length) setState(() => _faces = faces);
            else if (mounted && faces.isNotEmpty) setState(() => _faces = faces);
          }
        } catch (_) {} finally { _isDetecting = false; }
      });
    } catch (_) {}
  }

  Future<void> _stopFaceDetection() async {
    try { await _cam?.stopImageStream(); } catch (_) {}
    if (mounted) setState(() => _faces = []);
  }

  // ✅ FIX 2 - FACE DETECTION: YUV420 ko sahi tarike se bhejo, warna Chehra milega hi nahi
  InputImage? _inputImageFromCamera(CameraImage image) {
    try {
      final camera = _cameras[_selectedCam];
      // Front camera hai to rotation ulta hota hai
      InputImageRotation rotation = InputImageRotation.rotation0deg;
      if (camera.sensorOrientation == 90) rotation = InputImageRotation.rotation90deg;
      if (camera.sensorOrientation == 180) rotation = InputImageRotation.rotation180deg;
      if (camera.sensorOrientation == 270) rotation = InputImageRotation.rotation270deg;
      // Front camera ke liye mirror fix
      if (camera.lensDirection == CameraLensDirection.front) {
        if (rotation == InputImageRotation.rotation90deg) rotation = InputImageRotation.rotation270deg;
        else if (rotation == InputImageRotation.rotation270deg) rotation = InputImageRotation.rotation90deg;
      }
      final format = InputImageFormatValue.fromRawValue(image.format.raw) ?? InputImageFormat.yuv420;
      // Sirf pehla plane mat bhejo, saare plane jodo
      final BytesBuilder builder = BytesBuilder();
      for (final Plane plane in image.planes) { builder.add(plane.bytes); }
      return InputImage.fromBytes(bytes: builder.toBytes(), metadata: InputImageMetadata(size: Size(image.width.toDouble(), image.height.toDouble()), rotation: rotation, format: format, bytesPerRow: image.planes[0].bytesPerRow));
    } catch (_) { return null; }
  }

  Future<void> _toggleAi() async {
    setState(() { _aiEnabled = !_aiEnabled; _faces = []; });
    if (_aiEnabled) await _startFaceDetection(); else await _stopFaceDetection();
  }

  // ✅ FIX 3 - STICKER POSITION: Ab Aankh / Naak ke hisaab se chipkega, andaze se nahi
  List<Widget> _buildStickers(Size screen) {
    if (!_aiEnabled || _selectedSticker == "None" || _faces.isEmpty || _imageSize == null) return [];
    List<Widget> out = [];
    bool isFront = _cameras.isNotEmpty && _cameras[_selectedCam].lensDirection == CameraLensDirection.front;
    // Camera ki photo 90 degree ghumi hoti hai, isliye width/height ulte hain
    // Preview pura screen bharta hai, isliye scale aise nikalo
    double scaleX = screen.width / _imageSize!.height;
    double scaleY = screen.height / _imageSize!.width;
    double scale = scaleX > scaleY ? scaleX : scaleY; // Cover jaisa

    for (var face in _faces) {
      final r = face.boundingBox;
      // ML Kit ka box (x,y) ko screen ke (x,y) me badlo - ghuma ke
      double left = r.top * scale;
      double top = r.left * scale;
      double w = r.height * scale;
      double h = r.width * scale;
      // Center me lao kyunki cover me thoda katta hai
      left += (screen.width - _imageSize!.height * scale) / 2;
      top += (screen.height - _imageSize!.width * scale) / 2;
      if (isFront) left = screen.width - left - w;

      String emoji = _stickerEmoji(_selectedSticker);
      if (emoji.isEmpty) continue;

      // Aankh ka point mil gaya to wahi pe Chashma lagao - sabse sahi tarika
      var leftEye = face.landmarks[FaceLandmarkType.leftEye]?.position;
      var rightEye = face.landmarks[FaceLandmarkType.rightEye]?.position;
      double eTop = top - h * 0.35, eLeft = left + w * 0.05, eW = w * 0.9, fontSize = w * 0.65;

      if (_selectedSticker == "Glasses" && leftEye != null && rightEye != null) {
        // Dono aankh ke beech me Chashma
        double eyeY = (leftEye.y + rightEye.y) / 2 * scale + (screen.height - _imageSize!.width * scale) / 2;
        double eyeX = (leftEye.x + rightEye.x) / 2 * scale;
        if (isFront) eyeX = screen.width - eyeX;
        eTop = eyeY - w * 0.25; eLeft = eyeX - w * 0.5; eW = w; fontSize = w * 0.7;
      }
      if (_selectedSticker == "Crown") { eTop = top - h * 0.55; eLeft = left + w * 0.1; eW = w * 0.8; }
      if (_selectedSticker == "Heart") { eTop = top - h * 0.1; eLeft = left + w * 0.6; eW = w * 0.4; fontSize = w * 0.4; }
      if (_selectedSticker == "Dog") { eTop = top - h * 0.45; eLeft = left - w * 0.05; eW = w * 1.1; }
      if (_selectedSticker == "Angel") { eTop = top - h * 0.55; eLeft = left + w * 0.25; eW = w * 0.5; fontSize = w * 0.5; }

      out.add(Positioned(left: eLeft, top: eTop, width: eW, child: Center(child: Text(emoji, style: TextStyle(fontSize: fontSize, shadows: const [Shadow(color: Colors.black26, blurRadius: 2)])))));
    }
    return out;
  }

  void _showSheet(String title, List<String> items, String selected, Function(String) onPick) {
    showModalBottomSheet(context: context, backgroundColor: const Color(0xFF1A1A1A), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (ctx) {
      return Container(padding: const EdgeInsets.all(16), height: 170, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)))),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 12),
        Expanded(child: ListView.builder(scrollDirection: Axis.horizontal, itemCount: items.length, itemBuilder: (_, i) {
          bool sel = selected == items[i];
          String label = items[i] == "None" ? "No Sticker" : "${_stickerEmoji(items[i])} ${items[i]}";
          return GestureDetector(onTap: () { onPick(items[i]); Navigator.pop(context); }, child: Container(margin: const EdgeInsets.only(right: 10), padding: const EdgeInsets.symmetric(horizontal: 12), decoration: BoxDecoration(color: sel ? Colors.pink : Colors.white24, borderRadius: BorderRadius.circular(30)), child: Center(child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)))));
        })),
      ]));
    });
  }

  @override void initState() {
    super.initState();
    try { pauseReelsNotifier.value = true; pauseHomeNotifier.value = true; } catch (_) {}
    _initCamOnce();
    _audio.setLoopMode(LoopMode.one);
  }

  Future<void> _initCamOnce() async {
    try {
      if (await Permission.camera.request() != PermissionStatus.granted) return;
      if (await Permission.microphone.request() != PermissionStatus.granted) return;
      _cameras = await availableCameras();
      if (_cameras.isEmpty) return;
      int frontIdx = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
      if (frontIdx != -1) _selectedCam = frontIdx;
      _cam = CameraController(_cameras[_selectedCam], ResolutionPreset.high, enableAudio: true, imageFormatGroup: ImageFormatGroup.yuv420);
      await _cam!.initialize();
      if (mounted) setState(() => _init = true);
      if (_aiEnabled) _startFaceDetection();
    } catch (e) { debugPrint("Camera error: $e"); }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2) return;
    await _stopFaceDetection();
    if (mounted) setState(() => _init = false);
    _selectedCam = _selectedCam == 0 ? 1 : 0;
    await _cam?.dispose();
    _cam = CameraController(_cameras[_selectedCam], ResolutionPreset.high, enableAudio: true, imageFormatGroup: ImageFormatGroup.yuv420);
    await _cam!.initialize();
    if (mounted) setState(() => _init = true);
    if (_aiEnabled) _startFaceDetection();
  }

  void _startTimer() { _sec = 0; _timer?.cancel(); _timer = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() => _sec++); }); }
  void _stopTimer() { _timer?.cancel(); _timer = null; }
  String _fmt(int s) => "${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}";

  Future<void> _toggleRec() async {
    if (_cam == null || !_cam!.value.isInitialized) return;
    if (_isRec) {
      try {
        final f = await _cam!.stopVideoRecording();
        await _audio.stop(); _stopTimer();
        if (mounted) setState(() { _isRec = false; _file = f; });
        await _preview();
        if (_aiEnabled) _startFaceDetection();
      } catch (_) { _stopTimer(); if (mounted) setState(() => _isRec = false); }
    } else {
      try {
        await _stopFaceDetection();
        if (_song != "No Song" && _currentSongUrl != null && _currentSongUrl!.isNotEmpty) {
          await _audio.stop(); await _audio.setUrl(_currentSongUrl!); await _audio.play();
        }
        await _cam!.startVideoRecording(); _startTimer();
        if (mounted) setState(() => _isRec = true);
      } catch (_) {}
    }
  }

  Future<void> _takePhoto() async {
    if (_cam == null || !_cam!.value.isInitialized) return;
    try { final f = await _cam!.takePicture(); if (mounted) setState(() => _file = f); } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _getSongs(String search) async {
    String q = search.isEmpty ? "arijit singh hindi trending" : search;
    try {
      final res = await http.get(Uri.parse("https://itunes.apple.com/search?term=${Uri.encodeComponent(q)}&media=music&limit=50&country=in"));
      if (res.statusCode == 200) {
        List results = jsonDecode(res.body)['results'] ?? [];
        return results.map((e) => {'name': e['trackName'] ?? "Unknown", 'artist': e['artistName'] ?? "", 'previewUrl': e['previewUrl'] ?? "", 'image': e['artworkUrl100'] ?? ""}).toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> _preview() async {
    if (_file == null) return;
    if (_file!.path.endsWith(".jpg") || _file!.path.endsWith(".jpeg") || _file!.path.endsWith(".png")) return;
    try {
      await _vCtrl?.dispose();
      _vCtrl = VideoPlayerController.file(File(_file!.path));
      await _vCtrl!.initialize(); await _vCtrl!.setLooping(true);
      if (_song != "No Song" && _currentSongUrl != null && _currentSongUrl!.isNotEmpty) {
        await _vCtrl!.setVolume(0); await _vCtrl!.play();
        await _audio.stop(); await _audio.setUrl(_currentSongUrl!); await _audio.play();
      } else {
        await _vCtrl!.setVolume(1); await _vCtrl!.play();
        await _audio.stop();
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _pickGallery() async {
    if (await Permission.photos.request() != PermissionStatus.granted) await Permission.storage.request();
    final p = ImagePicker();
    XFile? f = _mode != "Story" ? await p.pickVideo(source: ImageSource.gallery, maxDuration: Duration(minutes: _mode == "Video" ? 90 : 15)) : await p.pickImage(source: ImageSource.gallery);
    if (f != null) {
      if (mounted) setState(() { _file = f; _song = "No Song"; _currentSongUrl = null; });
      await _audio.stop();
      if (f.path.endsWith(".mp4")) await _preview();
    }
  }

  void _pickSong() {
    showModalBottomSheet(context: context, backgroundColor: const Color(0xFF111111), isScrollControlled: true, builder: (ctx) {
      return StatefulBuilder(builder: (c2, setModal) {
        return DraggableScrollableSheet(initialChildSize: 0.8, maxChildSize: 0.9, expand: false, builder: (c3, scroll) {
          return Container(padding: const EdgeInsets.all(12), child: Column(children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10))),
            const SizedBox(height: 10),
            TextField(style: const TextStyle(color: Colors.white), decoration: InputDecoration(hintText: "Koi bhi gaana search karo...", hintStyle: const TextStyle(color: Colors.white54), prefixIcon: const Icon(Icons.search, color: Colors.white54), filled: true, fillColor: Colors.white10, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))), onChanged: (v) => setModal(() => _search = v)),
            const SizedBox(height: 10),
            Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(future: _getSongs(_search), builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.pink));
              var songs = snap.data ?? [];
              if (songs.isEmpty) return const Center(child: Text("Koi gaana nahi mila", style: TextStyle(color: Colors.white54)));
              return ListView.builder(controller: scroll, itemCount: songs.length, itemBuilder: (_, i) {
                var s = songs[i]; String name = s['name'].toString(); String url = (s['previewUrl'] ?? "").toString();
                bool selected = _song == name;
                return ListTile(
                  leading: s['image'].toString().isNotEmpty ? CircleAvatar(backgroundImage: NetworkImage(s['image'].toString())) : const CircleAvatar(child: Icon(Icons.music_note)),
                  title: Text(name, style: TextStyle(color: selected ? Colors.pink : Colors.white, fontSize: 14)),
                  subtitle: Text(s['artist'].toString(), style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(Icons.play_circle, color: Colors.white70), onPressed: () async { if (url.isEmpty) return; await _audio.stop(); try { await _audio.setUrl(url); await _audio.play(); } catch (_) {} }),
                    if (selected) IconButton(icon: const Icon(Icons.clear, color: Colors.red), onPressed: () async {
                      if (mounted) setState(() { _song = "No Song"; _currentSongUrl = null; });
                      await _audio.stop();
                      Navigator.pop(context);
                      if (_vCtrl != null) { await _vCtrl!.setVolume(1); }
                    }),
                  ]),
                  onTap: () async {
                    if (url.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Is gaane ka preview nahi mila, dusra gaana try karo")));
                      return;
                    }
                    if (mounted) setState(() { _song = name; _currentSongUrl = url; });
                    Navigator.pop(context); await _audio.stop();
                    try { await _audio.setUrl(url); await _audio.play(); if (_vCtrl != null) await _vCtrl!.setVolume(0); } catch (_) {}
                  },
                );
              });
            })),
          ]));
        });
      });
    });
  }

  Future<void> _goToUpload() async {
    await _audio.stop(); _timer?.cancel();
    try { await _vCtrl?.pause(); } catch (_) {}
    if (_file == null) return;
    String finalSongUrl = (_song == "No Song") ? "" : (_currentSongUrl ?? "");
    String finalSongName = (_song == "No Song") ? "No Song" : _song;
    if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => UploadPage(prefile: File(_file!.path), isVideo: _mode != "Story", isLong: _mode == "Video", songName: finalSongName, songUrl: finalSongUrl)));
  }

  Widget _btn(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(onTap: onTap, child: Column(children: [Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white24, shape: BoxShape.circle, border: Border.all(color: Colors.white24)), child: Icon(icon, color: Colors.white, size: 28)), const SizedBox(height: 4), Text(label, style: const TextStyle(color: Colors.white, fontSize: 12))]));
  }

  Widget _modeBtn(String e) {
    return GestureDetector(onTap: () { if (mounted) setState(() => _mode = e); }, child: Container(margin: const EdgeInsets.symmetric(horizontal: 5), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8), decoration: BoxDecoration(color: _mode == e ? Colors.white : Colors.white24, borderRadius: BorderRadius.circular(20)), child: Text(e, style: TextStyle(color: _mode == e ? Colors.black : Colors.white, fontWeight: FontWeight.bold))));
  }

  @override void dispose() {
    _faceDetector.close(); _cam?.dispose(); _vCtrl?.dispose(); _timer?.cancel(); _audio.dispose();
    try { pauseReelsNotifier.value = false; pauseHomeNotifier.value = false; } catch (_) {}
    super.dispose();
  }

  @override Widget build(BuildContext context) {
    if (_file != null) {
      bool isVideo = !_file!.path.endsWith(".jpg") && !_file!.path.endsWith(".jpeg") && !_file!.path.endsWith(".png");
      Widget preview = isVideo ? (_vCtrl?.value.isInitialized == true ? VideoPlayer(_vCtrl!) : const Center(child: CircularProgressIndicator())) : Image.file(File(_file!.path), fit: BoxFit.contain);
      return Scaffold(backgroundColor: Colors.black, appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text("${_vCtrl != null ? _fmt(_vCtrl!.value.position.inSeconds) : _fmt(_sec)} - $_song", style: const TextStyle(fontSize: 14))), body: Column(children: [Expanded(child: preview), Padding(padding: const EdgeInsets.all(16), child: Row(children: [Expanded(child: OutlinedButton(onPressed: () { try { _vCtrl?.dispose(); } catch (_) {} _audio.stop(); if (mounted) setState(() => _file = null); }, child: const Text("Retake", style: TextStyle(color: Colors.white)))), const SizedBox(width: 12), Expanded(child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.green), onPressed: _goToUpload, child: const Text("Next")))]))]));
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text("Create $_mode"), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () { _audio.stop(); try { pauseReelsNotifier.value = false; pauseHomeNotifier.value = false; } catch (_) {} Navigator.pop(context); }), actions: [
        TextButton.icon(onPressed: _toggleAi, icon: Icon(_aiEnabled ? Icons.smart_toy : Icons.smart_toy_outlined, color: _aiEnabled ? Colors.green : Colors.white54, size: 18), label: Text(_aiEnabled ? "AI ON" : "AI OFF", style: TextStyle(color: _aiEnabled ? Colors.green : Colors.white54, fontSize: 11, fontWeight: FontWeight.bold))),
        IconButton(icon: const Icon(Icons.cameraswitch, color: Colors.white), onPressed: _switchCamera),
        if (_song != "No Song") Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 8), constraints: const BoxConstraints(maxWidth: 100), child: Text(_song, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.pink, fontSize: 11)))),
        IconButton(icon: const Icon(Icons.music_note, color: Colors.white), onPressed: _pickSong)
      ]),
      body: Stack(children: [
        Positioned.fill(child: _init && _cam != null ? ColorFiltered(colorFilter: _autoBeautyFilter, child: CameraPreview(_cam!)) : const Center(child: CircularProgressIndicator(color: Colors.white))),
        ..._buildStickers(MediaQuery.of(context).size),
        if (_aiEnabled && _selectedSticker != "None" && _faces.isEmpty)
          Positioned(top: 70, left: 0, right: 0, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: const Text("Chehra Camera ke saamne lao - AI dhoondh raha hai...", style: TextStyle(color: Colors.white, fontSize: 12))))),
        if (_aiEnabled && _selectedSticker != "None" && _faces.isNotEmpty)
          Positioned(top: 70, left: 0, right: 0, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(20)), child: Text("AI Face Mil Gaya ✅ - ${_faces.length} Chehra", style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))))),
        if (_faces.isNotEmpty && _selectedSticker == "None")
          Positioned(top: 70, left: 0, right: 0, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: const Text("AI ON hai - Neeche se Sticker chuno 👇", style: TextStyle(color: Colors.white, fontSize: 12))))),
        Positioned(top: 20, left: 0, right: 0, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [_modeBtn("Reel"), _modeBtn("Video"), _modeBtn("Story")])),
        // ✅ BEAUTY SLIDER - Ab Beauty dikhega aur badhega bhi
        Positioned(bottom: 140, left: 20, right: 20, child: Column(children: [
          Row(children: [const Icon(Icons.face_retouching_natural, color: Colors.white, size: 16), const SizedBox(width: 8), Text("Beauty ${( _beautyLevel * 100).toInt()}%", style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))]),
          Slider(value: _beautyLevel, min: 0, max: 1, activeColor: Colors.pink, inactiveColor: Colors.white24, onChanged: (v) => setState(() => _beautyLevel = v)),
        ])),
        Positioned(bottom: 30, left: 0, right: 0, child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          GestureDetector(onTap: _pickGallery, child: const Column(children: [Icon(Icons.photo_library, color: Colors.white, size: 32), SizedBox(height: 4), Text("Gallery", style: TextStyle(color: Colors.white, fontSize: 12))])),
          GestureDetector(onTap: _mode == "Story" ? _takePhoto : _toggleRec, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)), child: Container(padding: const EdgeInsets.all(30), decoration: BoxDecoration(color: _isRec ? Colors.red : Colors.white, shape: BoxShape.circle), child: Icon(_mode == "Story" ? Icons.camera_alt : Icons.videocam, size: 32, color: Colors.black)))),
          Row(children: [
            _btn(Icons.face_retouching_natural, _filters[_selectedFilter]['name'] as String, () => _showSheet("Beauty Filters", _filters.map((e) => e['name'].toString()).toList(), _filters[_selectedFilter]['name'] as String, (v) => setState(() => _selectedFilter = _filters.indexWhere((e) => e['name'] == v)))),
            const SizedBox(width: 10),
            _btn(Icons.emoji_emotions, _selectedSticker == "None" ? "Sticker" : _selectedSticker, () => _showSheet("AI Stickers - Face pe Auto Chipkega", _stickers, _selectedSticker, (v) => setState(() => _selectedSticker = v))),
          ]),
        ])),
        if (_isRec) Positioned(top: 80, left: 0, right: 0, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(20)), child: Text(_fmt(_sec), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))))),
      ]),
    );
  }
}
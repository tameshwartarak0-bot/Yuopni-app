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
// ignore: unused_import
import 'main_screen.dart';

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

  late final FaceDetector _faceDetector = FaceDetector(options: FaceDetectorOptions(enableContours: false, enableLandmarks: true, enableClassification: false, performanceMode: FaceDetectorMode.fast));
  List<Face> _faces = [];
  bool _isDetecting = false;
  String _selectedSticker = "None";
  double _beautyLevel = 0.7;
  final List<String> _stickers = ["None", "Glasses", "Dog", "Crown", "Heart", "Sparkle", "Angel"];

  String _stickerText(String n) {
    if (n == "Glasses") return "GLASSES";
    if (n == "Dog") return "DOG";
    if (n == "Crown") return "CROWN";
    if (n == "Heart") return "LOVE";
    if (n == "Sparkle") return "STAR";
    if (n == "Angel") return "ANGEL";
    return "";
  }

  ColorFilter get _autoBeautyFilter {
    if (_faces.isEmpty) return _filters[_selectedFilter]['filter'] as ColorFilter;
    double b = _beautyLevel * 15;
    return ColorFilter.matrix([1.12, 0, 0, 0, 5 + b, 0, 1.08, 0, 0, 8 + b, 0, 0, 1.05, 0, 10 + b, 0, 0, 0, 1, 0]);
  }

  Future<void> _startFaceDetection() async {
    if (_cam == null || !_cam!.value.isInitialized) return;
    try {
      await _cam!.startImageStream((CameraImage image) async {
        if (_isDetecting || _isRec) return;
        _isDetecting = true;
        try {
          final inputImage = _inputImageFromCamera(image);
          if (inputImage != null) {
            final faces = await _faceDetector.processImage(inputImage);
            if (mounted) setState(() => _faces = faces);
          }
        } catch (_) {} finally { _isDetecting = false; }
      });
    } catch (_) {}
  }

  Future<void> _stopFaceDetection() async {
    try { await _cam?.stopImageStream(); } catch (_) {}
    if (mounted) setState(() => _faces = []);
  }

  // ✅ FIX 1 - WriteBuffer hata diya, BytesBuilder laga diya - ab Build Error nahi aayega
  InputImage? _inputImageFromCamera(CameraImage image) {
    try {
      final BytesBuilder builder = BytesBuilder();
      for (final Plane plane in image.planes) { builder.add(plane.bytes); }
      final Uint8List bytes = builder.toBytes();
      final camera = _cameras[_selectedCam];
      InputImageRotation rotation = InputImageRotation.rotation0deg;
      if (camera.sensorOrientation == 90) rotation = InputImageRotation.rotation90deg;
      if (camera.sensorOrientation == 180) rotation = InputImageRotation.rotation180deg;
      if (camera.sensorOrientation == 270) rotation = InputImageRotation.rotation270deg;
      final format = InputImageFormatValue.fromRawValue(image.format.raw);
      if (format == null) return null;
      return InputImage.fromBytes(bytes: bytes, metadata: InputImageMetadata(size: Size(image.width.toDouble(), image.height.toDouble()), rotation: rotation, format: format, bytesPerRow: image.planes[0].bytesPerRow));
    } catch (_) { return null; }
  }

  List<Widget> _buildStickers(Size screen) {
    if (_selectedSticker == "None" || _faces.isEmpty) return [];
    List<Widget> out = [];
    for (var face in _faces) {
      final r = face.boundingBox;
      double sx = screen.width / 720, sy = screen.height / 1280;
      double left = r.left * sx, top = r.top * sy, w = r.width * sx, h = r.height * sy;
      double eTop = top - h * 0.35, eLeft = left + w * 0.15;
      if (_selectedSticker == "Glasses") { eTop = top + h * 0.15; eLeft = left; }
      if (_selectedSticker == "Heart") { eTop = top - h * 0.25; eLeft = left + w * 0.7; }
      out.add(Positioned(left: eLeft, top: eTop, width: w * 0.8, height: h * 0.4, child: Container(alignment: Alignment.center, decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.yellow, width: 2)), child: Text(_stickerText(_selectedSticker), style: const TextStyle(color: Colors.yellow, fontSize: 18, fontWeight: FontWeight.bold)))));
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
          String label = items[i] == "None" ? "No Sticker" : items[i];
          return GestureDetector(onTap: () { onPick(items[i]); Navigator.pop(context); }, child: Container(margin: const EdgeInsets.only(right: 10), padding: const EdgeInsets.symmetric(horizontal: 12), decoration: BoxDecoration(color: sel ? Colors.pink : Colors.white24, borderRadius: BorderRadius.circular(30)), child: Center(child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)))));
        })),
      ]));
    });
  }

  @override void initState() {
    super.initState();
    try { pauseReelsNotifier.value = true; } catch (_) {}
    _initCamOnce();
    _audio.setLoopMode(LoopMode.one);
  }

  Future<void> _initCamOnce() async {
    try {
      if (await Permission.camera.request() != PermissionStatus.granted) return;
      if (await Permission.microphone.request() != PermissionStatus.granted) return;
      _cameras = await availableCameras();
      if (_cameras.isEmpty) return;
      _cam = CameraController(_cameras[0], ResolutionPreset.medium, enableAudio: true);
      await _cam!.initialize();
      if (mounted) setState(() => _init = true);
      _startFaceDetection();
    } catch (e) { debugPrint("Camera error: $e"); }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2) return;
    await _stopFaceDetection();
    if (mounted) setState(() => _init = false);
    _selectedCam = _selectedCam == 0 ? 1 : 0;
    await _cam?.dispose();
    _cam = CameraController(_cameras[_selectedCam], ResolutionPreset.medium, enableAudio: true);
    await _cam!.initialize();
    if (mounted) setState(() => _init = true);
    _startFaceDetection();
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
        await _preview(); _startFaceDetection();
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
      // ✅ FIX - Gallery se naya Video liya to purana Song hata do, warna purana gaana chipka rahega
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
                  // ✅ FIX 2 - Song select pe URL khali ho to select hi mat karo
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

  // ✅ FIX 3 - Upload pe sahi songUrl jayega, khali " " nahi jayega
  Future<void> _goToUpload() async {
    await _audio.stop(); _timer?.cancel();
    try { await _vCtrl?.pause(); } catch (_) {}
    if (_file == null) return;
    // Agar No Song hai to songUrl khali bhejo, warna Firestore me " " save hoga aur Home pe gaana kabhi nahi bajega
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
    try { pauseReelsNotifier.value = false; } catch (_) {}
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
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text("Create $_mode"), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () { _audio.stop(); try { pauseReelsNotifier.value = false; } catch (_) {} Navigator.pop(context); }), actions: [IconButton(icon: const Icon(Icons.cameraswitch, color: Colors.white), onPressed: _switchCamera), if (_song != "No Song") Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 8), constraints: const BoxConstraints(maxWidth: 100), child: Text(_song, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.pink, fontSize: 11)))), IconButton(icon: const Icon(Icons.music_note, color: Colors.white), onPressed: _pickSong)]),
      body: Stack(children: [
        Positioned.fill(child: _init && _cam != null ? ColorFiltered(colorFilter: _autoBeautyFilter, child: CameraPreview(_cam!)) : const Center(child: CircularProgressIndicator(color: Colors.white))),
        ..._buildStickers(MediaQuery.of(context).size),
        if (_faces.isNotEmpty) Positioned(top: 70, left: 16, right: 16, child: Row(children: [const Icon(Icons.auto_fix_high, color: Colors.white, size: 18), Expanded(child: Slider(value: _beautyLevel, min: 0, max: 1, activeColor: Colors.pink, onChanged: (v) => setState(() => _beautyLevel = v))), Text("${(_beautyLevel * 100).toInt()}%", style: const TextStyle(color: Colors.white, fontSize: 12))])),
        Positioned(top: 20, left: 0, right: 0, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [_modeBtn("Reel"), _modeBtn("Video"), _modeBtn("Story")])),
        Positioned(bottom: 30, left: 0, right: 0, child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          GestureDetector(onTap: _pickGallery, child: const Column(children: [Icon(Icons.photo_library, color: Colors.white, size: 32), SizedBox(height: 4), Text("Gallery", style: TextStyle(color: Colors.white, fontSize: 12))])),
          GestureDetector(onTap: _mode == "Story" ? _takePhoto : _toggleRec, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)), child: Container(padding: const EdgeInsets.all(30), decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: Icon(_mode == "Story" ? Icons.camera_alt : Icons.videocam, size: 32, color: Colors.black)))),
          Row(children: [
            _btn(Icons.face_retouching_natural, _filters[_selectedFilter]['name'] as String, () => _showSheet("Beauty Filters", _filters.map((e) => e['name'].toString()).toList(), _filters[_selectedFilter]['name'] as String, (v) => setState(() => _selectedFilter = _filters.indexWhere((e) => e['name'] == v)))),
            const SizedBox(width: 10),
            _btn(Icons.emoji_emotions, _selectedSticker, () => _showSheet("AI Stickers - Face pe Auto Chipkega", _stickers, _selectedSticker, (v) => setState(() => _selectedSticker = v))),
          ]),
        ])),
        if (_isRec) Positioned(top: 80, left: 0, right: 0, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(20)), child: Text(_fmt(_sec), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))))),
      ]),
    );
  }
}
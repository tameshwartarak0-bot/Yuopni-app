import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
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
import 'package:ffmpeg_kit_flutter_min/ffmpeg_kit.dart';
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
  double _songStart = 0;
  final AudioPlayer _audio = AudioPlayer();
  bool _songPlaying = false;
  VideoPlayerController? _vCtrl;
  String _search = "";
  Map<String, String> _cacheUrls = {};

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

  String _stickerText(String name) {
    if (name == "Glasses") return "GLASSES";
    if (name == "Dog") return "DOG";
    if (name == "Crown") return "CROWN";
    if (name == "Heart") return "LOVE";
    if (name == "Sparkle") return "STAR";
    if (name == "Angel") return "ANGEL";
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

  InputImage? _inputImageFromCamera(CameraImage image) {
    try {
      final WriteBuffer allBytes = WriteBuffer();
      for (final Plane plane in image.planes) { allBytes.putUint8List(plane.bytes); }
      final bytes = allBytes.done().buffer.asUint8List();
      final Size imageSize = Size(image.width.toDouble(), image.height.toDouble());
      final camera = _cameras[_selectedCam];
      final sensorOrientation = camera.sensorOrientation;
      InputImageRotation rotation = InputImageRotation.rotation0deg;
      if (sensorOrientation == 90) rotation = InputImageRotation.rotation90deg;
      if (sensorOrientation == 180) rotation = InputImageRotation.rotation180deg;
      if (sensorOrientation == 270) rotation = InputImageRotation.rotation270deg;
      final format = InputImageFormatValue.fromRawValue(image.format.raw);
      if (format == null) return null;
      return InputImage.fromBytes(bytes: bytes, metadata: InputImageMetadata(size: imageSize, rotation: rotation, format: format, bytesPerRow: image.planes[0].bytesPerRow));
    } catch (_) { return null; }
  }

  List<Widget> _buildStickers(Size screen) {
    if (_selectedSticker == "None" || _faces.isEmpty) return [];
    List<Widget> out = [];
    for (var face in _faces) {
      final rect = face.boundingBox;
      double scaleX = screen.width / 720;
      double scaleY = screen.height / 1280;
      double left = rect.left * scaleX;
      double top = rect.top * scaleY;
      double w = rect.width * scaleX;
      double h = rect.height * scaleY;
      double eTop = top - h * 0.35;
      double eLeft = left + w * 0.15;
      if (_selectedSticker == "Glasses") { eTop = top + h * 0.15; eLeft = left; }
      if (_selectedSticker == "Heart") { eTop = top - h * 0.25; eLeft = left + w * 0.7; }
      out.add(Positioned(
        left: eLeft,
        top: eTop,
        width: w * 0.8,
        height: h * 0.4,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.yellow, width: 2)),
          child: Text(_stickerText(_selectedSticker), style: const TextStyle(color: Colors.yellow, fontSize: 18, fontWeight: FontWeight.bold)),
        ),
      ));
    }
    return out;
  }

  void _showStickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (BuildContext ctx) {
        return Container(
          padding: const EdgeInsets.all(16),
          height: 170,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)))),
              const SizedBox(height: 12),
              const Text("AI Stickers - Face pe Auto Chipkega", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _stickers.length,
                  itemBuilder: (BuildContext c2, int i) {
                    bool sel = _selectedSticker == _stickers[i];
                    String label = _stickers[i];
                    if (label == "None") label = "No Sticker";
                    return GestureDetector(
                      onTap: () {
                        setState(() => _selectedSticker = _stickers[i]);
                        Navigator.pop(context);
                      },
                      child: Container(
                        margin: const EdgeInsets.only(right: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(color: sel ? Colors.pink : Colors.white24, borderRadius: BorderRadius.circular(30), border: Border.all(color: sel ? Colors.pinkAccent : Colors.transparent, width: 2)),
                        child: Center(child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold))),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override void initState() {
    super.initState();
    try { pauseReelsNotifier.value = true; } catch (_) {}
    _initCamOnce();
    _audio.setLoopMode(LoopMode.one);
  }

  Future<void> _initCamOnce() async {
    try {
      var camStatus = await Permission.camera.status;
      var micStatus = await Permission.microphone.status;
      if (camStatus != PermissionStatus.granted) camStatus = await Permission.camera.request();
      if (micStatus != PermissionStatus.granted) micStatus = await Permission.microphone.request();
      if (camStatus.isGranted && micStatus.isGranted) {
        _cameras = await availableCameras();
        if (_cameras.isEmpty) return;
        _selectedCam = 0;
        _cam = CameraController(_cameras[_selectedCam], ResolutionPreset.medium, enableAudio: true);
        await _cam!.initialize();
        if (mounted) setState(() => _init = true);
        _startFaceDetection();
      }
    } catch (e) {
      debugPrint("Camera init error: $e");
    }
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
        await _audio.stop();
        _stopTimer();
        if (mounted) setState(() { _isRec = false; _file = f; });
        await _preview();
        _startFaceDetection();
      } catch (e) { _stopTimer(); if (mounted) setState(() => _isRec = false); }
    } else {
      try {
        await _stopFaceDetection();
        if (_song != "No Song") {
          String url = _currentSongUrl ?? await _getRealUrl(_song);
          _currentSongUrl = url;
          await _audio.stop();
          await _audio.setUrl(url);
          await _audio.seek(Duration(seconds: _songStart.toInt()));
          await _audio.play();
        }
        await _cam!.startVideoRecording();
        _startTimer();
        if (mounted) setState(() => _isRec = true);
      } catch (e) {}
    }
  }

  Future<void> _takePhoto() async {
    if (_cam == null || !_cam!.value.isInitialized) return;
    try {
      final f = await _cam!.takePicture();
      if (mounted) setState(() => _file = f);
    } catch (e) {}
  }

  Future<String> _getRealUrl(String name) async {
    if (_cacheUrls.containsKey(name)) return _cacheUrls[name]!;
    if (_currentSongUrl != null && _currentSongUrl!.isNotEmpty) return _currentSongUrl!;
    try {
      final res = await http.get(Uri.parse("https://itunes.apple.com/search?term=${Uri.encodeComponent(name)}&media=music&limit=1&country=in"));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['results'] != null && data['results'].length > 0 && data['results'][0]['previewUrl'] != null) {
          String url = data['results'][0]['previewUrl'];
          _cacheUrls[name] = url;
          return url;
        }
      }
    } catch (_) {}
    return "https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3";
  }

  // iTunes se LIVE - Instagram jaisa, sabhi gaane
  Future<List<Map<String, dynamic>>> _getSongsFromFirebase(String search) async {
    String q = search.isEmpty ? "arijit singh hindi trending" : search;
    try {
      final res = await http.get(Uri.parse("https://itunes.apple.com/search?term=${Uri.encodeComponent(q)}&media=music&limit=50&country=in"));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        List results = data['results'] ?? [];
        return results.map((e) {
          return {
            'name': e['trackName'] ?? "Unknown",
            'artist': e['artistName'] ?? "",
            'previewUrl': e['previewUrl'] ?? "",
            'image': e['artworkUrl100'] ?? "",
          };
        }).toList();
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
      await _vCtrl!.initialize();
      await _vCtrl!.setLooping(true);
      if (_song != "No Song") {
        await _vCtrl!.setVolume(0);
        await _vCtrl!.play();
        if (mounted) setState(() {});
        await _playSongWithVideo();
      } else {
        await _vCtrl!.setVolume(1);
        await _vCtrl!.play();
        if (mounted) setState(() {});
      }
    } catch (e) {}
  }

  Future<void> _playSongWithVideo() async {
    try {
      String url = _currentSongUrl ?? await _getRealUrl(_song);
      _currentSongUrl = url;
      await _audio.stop();
      await _audio.setUrl(url);
      await _audio.seek(Duration(seconds: _songStart.toInt()));
      await _audio.play();
      if (mounted) setState(() => _songPlaying = true);
    } catch (e) {}
  }

  Future<void> _pickGallery() async {
    if (await Permission.photos.status != PermissionStatus.granted) {
      await Permission.photos.request();
      if (await Permission.storage.status != PermissionStatus.granted) await Permission.storage.request();
    }
    final p = ImagePicker();
    XFile? f = _mode != "Story" ? await p.pickVideo(source: ImageSource.gallery, maxDuration: Duration(minutes: _mode == "Video" ? 90 : 15)) : await p.pickImage(source: ImageSource.gallery);
    if (f != null) { if (mounted) setState(() => _file = f); if (f.path.endsWith(".mp4")) await _preview(); }
  }

  void _pickSong() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF111111),
      isScrollControlled: true,
      builder: (BuildContext ctx) {
        return StatefulBuilder(
          builder: (BuildContext c2, StateSetter setModal) {
            return DraggableScrollableSheet(
              initialChildSize: 0.8,
              maxChildSize: 0.9,
              expand: false,
              builder: (BuildContext c3, ScrollController scroll) {
                return Container(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10))),
                      const SizedBox(height: 10),
                      TextField(
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(hintText: "Koi bhi gaana search karo...", hintStyle: const TextStyle(color: Colors.white54), prefixIcon: const Icon(Icons.search, color: Colors.white54), filled: true, fillColor: Colors.white10, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
                        onChanged: (v) { setModal(() { _search = v; }); },
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: FutureBuilder<List<Map<String, dynamic>>>(
                          future: _getSongsFromFirebase(_search),
                          builder: (context, snap) {
                            if (snap.connectionState == ConnectionState.waiting) {
                              return const Center(child: CircularProgressIndicator(color: Colors.pink));
                            }
                            var songs = snap.data ?? [];
                            if (songs.isEmpty) {
                              return const Center(child: Text("Koi gaana nahi mila, dusra naam likho", style: TextStyle(color: Colors.white54)));
                            }
                            return ListView.builder(
                              controller: scroll,
                              itemCount: songs.length,
                              itemBuilder: (BuildContext c4, int i) {
                                var s = songs[i];
                                String name = (s['name'] ?? "Unknown").toString();
                                String url = (s['previewUrl'] ?? "").toString();
                                bool selected = _song == name;
                                return ListTile(
                                  leading: (s['image'] ?? "").toString().isNotEmpty ? CircleAvatar(backgroundImage: NetworkImage((s['image']).toString())) : const CircleAvatar(child: Icon(Icons.music_note)),
                                  title: Text(name, style: TextStyle(color: selected ? Colors.pink : Colors.white, fontSize: 14)),
                                  subtitle: Text((s['artist'] ?? "").toString(), style: const TextStyle(color: Colors.white54, fontSize: 12)),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.play_circle, color: Colors.white70),
                                    onPressed: () async {
                                      if (url.isEmpty) return;
                                      await _audio.stop();
                                      try { await _audio.setUrl(url); await _audio.play(); } catch (_) {}
                                    },
                                  ),
                                  onTap: () async {
                                    if (mounted) setState(() { _song = name; _currentSongUrl = url; });
                                    Navigator.pop(context);
                                    await _audio.stop();
                                    try {
                                      await _audio.setUrl(url);
                                      await _audio.play();
                                      if (_file != null && _vCtrl != null) await _vCtrl!.setVolume(0);
                                    } catch (_) {}
                                  },
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void _showBeautyFilters() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (BuildContext ctx) {
        return Container(
          padding: const EdgeInsets.all(16),
          height: 140,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)))),
              const SizedBox(height: 12),
              const Text("Beauty Filters", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _filters.length,
                  itemBuilder: (BuildContext c2, int i) {
                    bool sel = _selectedFilter == i;
                    return GestureDetector(
                      onTap: () { if (mounted) setState(() => _selectedFilter = i); Navigator.pop(context); },
                      child: Container(
                        margin: const EdgeInsets.only(right: 10),
                        child: Column(
                          children: [
                            Container(width: 60, height: 60, decoration: BoxDecoration(color: sel ? Colors.pink : Colors.white24, shape: BoxShape.circle, border: Border.all(color: sel ? Colors.pinkAccent : Colors.transparent, width: 2)), child: Icon(Icons.face_retouching_natural, color: sel ? Colors.white : Colors.white70)),
                            const SizedBox(height: 5),
                            Text(_filters[i]['name'], style: TextStyle(color: sel ? Colors.pink : Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _goToUpload() async {
    await _audio.stop();
    _timer?.cancel();
    try { await _vCtrl?.pause(); } catch (_) {}
    if (_file == null) return;
    try {
      File fileToSend = File(_file!.path);
      if (_song != "No Song" && _mode != "Story") {
        try {
          String songUrl = _currentSongUrl ?? await _getRealUrl(_song);
          final songFile = File("${Directory.systemTemp.path}/song_${DateTime.now().millisecondsSinceEpoch}.mp3");
          final res = await http.get(Uri.parse(songUrl));
          await songFile.writeAsBytes(res.bodyBytes);
          final outPath = "${Directory.systemTemp.path}/mixed_${DateTime.now().millisecondsSinceEpoch}.mp4";
          String cmd = "-i ${_file!.path} -i ${songFile.path} -c:v copy -map 0:v:0 -map 1:a:0 -shortest $outPath";
          await FFmpegKit.execute(cmd);
          if (await File(outPath).exists()) fileToSend = File(outPath);
        } catch (_) {}
      } else {
        if (_mode != "Story") {
          final newPath = "${Directory.systemTemp.path}/${DateTime.now().millisecondsSinceEpoch}.mp4";
          fileToSend = await File(_file!.path).copy(newPath);
        }
      }
      if (mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => UploadPage(prefile: fileToSend, isVideo: _mode != "Story", isLong: _mode == "Video", songName: _song, songUrl: _currentSongUrl ?? "")));
      }
    } catch (e) {
      if (mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => UploadPage(prefile: File(_file!.path), isVideo: _mode != "Story", isLong: _mode == "Video", songName: _song, songUrl: _currentSongUrl ?? "")));
      }
    }
  }

  Widget _galleryBtn() {
    return GestureDetector(
      onTap: _pickGallery,
      child: const Column(
        children: [
          Icon(Icons.photo_library, color: Colors.white, size: 32),
          SizedBox(height: 4),
          Text("Gallery", style: TextStyle(color: Colors.white, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _recordBtn() {
    return GestureDetector(
      onTap: _mode == "Story" ? _takePhoto : _toggleRec,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)),
        child: Container(
          padding: const EdgeInsets.all(30),
          decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          child: Icon(_mode == "Story" ? Icons.camera_alt : Icons.videocam, size: 32, color: Colors.black),
        ),
      ),
    );
  }

  Widget _rightBtns() {
    return Row(
      children: [
        GestureDetector(
          onTap: _showBeautyFilters,
          child: Column(
            children: [
              Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white24, shape: BoxShape.circle, border: Border.all(color: Colors.pink, width: 1)), child: const Icon(Icons.face_retouching_natural, color: Colors.white, size: 28)),
              const SizedBox(height: 4),
              Text(_filters[_selectedFilter]['name'] as String, style: const TextStyle(color: Colors.white, fontSize: 12)),
            ],
          ),
        ),
        const SizedBox(width: 10),
        GestureDetector(
          onTap: _showStickerSheet,
          child: Column(
            children: [
              Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white24, shape: BoxShape.circle, border: Border.all(color: Colors.yellow, width: 1)), child: const Icon(Icons.emoji_emotions, color: Colors.white, size: 28)),
              const SizedBox(height: 4),
              Text(_selectedSticker, style: const TextStyle(color: Colors.white, fontSize: 12)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _modeBtn(String e) {
    return GestureDetector(
      onTap: () { if (mounted) setState(() => _mode = e); },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 5),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(color: _mode == e ? Colors.white : Colors.white24, borderRadius: BorderRadius.circular(20)),
        child: Text(e, style: TextStyle(color: _mode == e ? Colors.black : Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  @override void dispose() {
    _faceDetector.close();
    _cam?.dispose();
    try { _vCtrl?.pause(); } catch (_) {}
    _vCtrl?.dispose();
    _timer?.cancel();
    try { _audio.stop(); } catch (_) {}
    _audio.dispose();
    try { pauseReelsNotifier.value = false; } catch (_) {}
    super.dispose();
  }

  @override Widget build(BuildContext context) {
    if (_file != null) {
      bool isVideoFile = !_file!.path.endsWith(".jpg") && !_file!.path.endsWith(".jpeg") && !_file!.path.endsWith(".png");
      Widget previewWidget;
      if (isVideoFile) {
        if (_vCtrl?.value.isInitialized == true) {
          previewWidget = VideoPlayer(_vCtrl!);
        } else {
          previewWidget = const Center(child: CircularProgressIndicator());
        }
      } else {
        previewWidget = Image.file(File(_file!.path), fit: BoxFit.contain);
      }
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text("${_vCtrl != null ? _fmt(_vCtrl!.value.position.inSeconds) : _fmt(_sec)} - $_song", style: const TextStyle(fontSize: 14))),
        body: Column(
          children: [
            Expanded(child: previewWidget),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(child: OutlinedButton(onPressed: () { try { _vCtrl?.dispose(); } catch (_) {} _audio.stop(); if (mounted) setState(() => _file = null); }, child: const Text("Retake", style: TextStyle(color: Colors.white)))),
                  const SizedBox(width: 12),
                  Expanded(child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.green), onPressed: _goToUpload, child: const Text("Next"))),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text("Create $_mode"),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () { _audio.stop(); try { pauseReelsNotifier.value = false; } catch (_) {} Navigator.pop(context); }),
        actions: [
          IconButton(icon: const Icon(Icons.cameraswitch, color: Colors.white), onPressed: _switchCamera),
          if (_song != "No Song") Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 8), constraints: const BoxConstraints(maxWidth: 100), child: Text(_song, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.pink, fontSize: 11)))),
          IconButton(icon: const Icon(Icons.music_note, color: Colors.white), onPressed: _pickSong),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(child: _init && _cam != null ? ColorFiltered(colorFilter: _autoBeautyFilter, child: CameraPreview(_cam!)) : const Center(child: CircularProgressIndicator(color: Colors.white))),
          ..._buildStickers(MediaQuery.of(context).size),
          if (_faces.isNotEmpty) Positioned(top: 70, left: 16, right: 16, child: Row(children: [const Icon(Icons.auto_fix_high, color: Colors.white, size: 18), Expanded(child: Slider(value: _beautyLevel, min: 0, max: 1, activeColor: Colors.pink, onChanged: (v) => setState(() => _beautyLevel = v))), Text("${(_beautyLevel * 100).toInt()}%", style: const TextStyle(color: Colors.white, fontSize: 12))])),
          Positioned(top: 20, left: 0, right: 0, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [_modeBtn("Reel"), _modeBtn("Video"), _modeBtn("Story")])),
          Positioned(
            bottom: 30,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [_galleryBtn(), _recordBtn(), _rightBtns()],
            ),
          ),
          if (_isRec) Positioned(top: 80, left: 0, right: 0, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(20)), child: Text(_fmt(_sec), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))))),
        ],
      ),
    );
  }
}
import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:just_audio/just_audio.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'upload_page.dart';
import 'camera_effects.dart';
import 'camera_songs.dart';
import '../global.dart';

class CameraPage extends StatefulWidget {
  const CameraPage({super.key});
  @override State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  CameraController? _cam;
  List<CameraDescription> _cameras = [];
  int _selCam = 0;
  bool _init = false, _isRec = false, _ai = true, _detecting = false;
  XFile? _file;
  String _mode = "Reel", _song = "No Song", _sticker = "Glasses";
  String? _songUrl;
  Timer? _timer; int _sec = 0, _effect = 1;
  double _beauty = 0.7;
  Size? _imgSize;
  List<Face> _faces = [];
  final _audio = AudioPlayer();
  VideoPlayerController? _vCtrl;
  final _detector = FaceDetector(options: FaceDetectorOptions(
    enableLandmarks: true, performanceMode: FaceDetectorMode.fast));

  @override void initState() {
    super.initState();
    try { pauseReelsNotifier.value = true; pauseHomeNotifier.value = true; } catch (_) {}
    _audio.setLoopMode(LoopMode.one);
    _startCam();
  }

  CameraController _makeCam() => CameraController(
    _cameras[_selCam], ResolutionPreset.high,
    enableAudio: true, imageFormatGroup: ImageFormatGroup.nv21);

  Future<void> _startCam() async {
    try {
      if (await Permission.camera.request() != PermissionStatus.granted) return;
      await Permission.microphone.request();
      _cameras = await availableCameras();
      if (_cameras.isEmpty) return;
      int f = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
      if (f != -1) _selCam = f;
      _cam = _makeCam();
      await _cam!.initialize();
      if (mounted) setState(() => _init = true);
      _startDetect();
    } catch (e) { debugPrint("Camera error: $e"); }
  }

  Future<void> _switchCam() async {
    if (_cameras.length < 2) return;
    try { await _cam?.stopImageStream(); } catch (_) {}
    if (mounted) setState(() => _init = false);
    _selCam = _selCam == 0 ? 1 : 0;
    await _cam?.dispose();
    _cam = _makeCam();
    await _cam!.initialize();
    if (mounted) setState(() => _init = true);
    _startDetect();
  }

  void _startDetect() async {
    if (!_ai || _cam == null || !_cam!.value.isInitialized) return;
    try { await _cam!.stopImageStream(); } catch (_) {}
    try {
      await _cam!.startImageStream((image) async {
        if (!_ai || _detecting) return;
        _detecting = true;
        try {
          _imgSize = Size(image.height.toDouble(), image.width.toDouble());
          final rot = InputImageRotationValue.fromRawValue(
            _cameras[_selCam].sensorOrientation) ?? InputImageRotation.rotation270deg;
          final input = InputImage.fromBytes(bytes: image.planes[0].bytes,
            metadata: InputImageMetadata(
              size: Size(image.width.toDouble(), image.height.toDouble()),
              rotation: rot, format: InputImageFormat.nv21,
              bytesPerRow: image.planes[0].bytesPerRow));
          final faces = await _detector.processImage(input);
          if (mounted) setState(() => _faces = faces);
        } catch (_) {} finally { _detecting = false; }
      });
    } catch (_) {}
  }

  String _fmt(int s) => "${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}";

  Future<void> _toggleRec() async {
    if (_cam == null || !_cam!.value.isInitialized) return;
    if (_isRec) {
      try {
        final f = await _cam!.stopVideoRecording();
        await _audio.stop(); _timer?.cancel();
        if (mounted) setState(() { _isRec = false; _file = f; });
        _preview();
      } catch (_) { if (mounted) setState(() => _isRec = false); }
    } else {
      try {
        try { await _cam!.stopImageStream(); } catch (_) {}
        if (_song != "No Song" && _songUrl != null) {
          await _audio.stop(); await _audio.setUrl(_songUrl!); await _audio.play();
        }
        await _cam!.startVideoRecording();
        _sec = 0; _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1),
            (_) { if (mounted) setState(() => _sec++); });
        if (mounted) setState(() => _isRec = true);
      } catch (_) {}
    }
  }

  Future<void> _photo() async {
    if (_cam == null || !_cam!.value.isInitialized || _isRec) return;
    try {
      final f = await _cam!.takePicture();
      if (mounted) setState(() => _file = f);
    } catch (_) {}
  }

  Future<void> _preview() async {
    if (_file == null || !_file!.path.endsWith(".mp4")) return;
    try {
      await _vCtrl?.dispose();
      _vCtrl = VideoPlayerController.file(File(_file!.path));
      await _vCtrl!.initialize();
      await _vCtrl!.setLooping(true);
      if (_song != "No Song" && _songUrl != null) {
        await _vCtrl!.setVolume(0);
        await _vCtrl!.play();
        await _audio.stop(); await _audio.setUrl(_songUrl!); await _audio.play();
      } else {
        await _vCtrl!.setVolume(1);
        await _vCtrl!.play();
        await _audio.stop();
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _gallery() async {
    final p = ImagePicker();
    XFile? f = _mode == "Story"
        ? await p.pickImage(source: ImageSource.gallery)
        : await p.pickVideo(source: ImageSource.gallery,
            maxDuration: Duration(minutes: _mode == "Video" ? 90 : 15));
    if (f != null) {
      if (mounted) setState(() { _file = f; _song = "No Song"; _songUrl = null; });
      await _audio.stop();
      _preview();
    }
  }

  Future<void> _next() async {
    await _audio.stop(); _timer?.cancel();
    try { await _vCtrl?.pause(); } catch (_) {}
    if (_file == null || !mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) =>
      UploadPage(prefile: File(_file!.path),
        isVideo: _file!.path.endsWith(".mp4"),
        isLong: _mode == "Video",
        songName: _song, songUrl: _songUrl ?? "")));
  }

  @override void dispose() {
    _detector.close(); _cam?.dispose(); _vCtrl?.dispose();
    _timer?.cancel(); _audio.dispose();
    try { pauseReelsNotifier.value = false; pauseHomeNotifier.value = false; } catch (_) {}
    super.dispose();
  }

  Widget _modeBtn(String e) => GestureDetector(
    onTap: () => setState(() => _mode = e),
    child: Container(margin: const EdgeInsets.symmetric(horizontal: 5),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: BoxDecoration(color: _mode == e ? Colors.white : Colors.white24,
        borderRadius: BorderRadius.circular(20)),
      child: Text(e, style: TextStyle(
        color: _mode == e ? Colors.black : Colors.white,
        fontWeight: FontWeight.bold))));

  @override Widget build(BuildContext context) {
    if (_file != null) {
      bool isVideo = _file!.path.endsWith(".mp4");
      return Scaffold(backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white,
          title: Text("$_song", style: const TextStyle(fontSize: 14)),
          actions: [IconButton(icon: const Icon(Icons.music_note),
            onPressed: () => showSongPicker(context, _audio, _song,
              (name, url) { setState(() { _song = name; _songUrl = url; }); _preview(); }))]),
        body: Column(children: [
          Expanded(child: isVideo
            ? (_vCtrl?.value.isInitialized == true
                ? VideoPlayer(_vCtrl!)
                : const Center(child: CircularProgressIndicator()))
            : Image.file(File(_file!.path), fit: BoxFit.contain)),
          Padding(padding: const EdgeInsets.all(16), child: Row(children: [
            Expanded(child: OutlinedButton(
              onPressed: () { _vCtrl?.dispose(); _vCtrl = null; _audio.stop();
                setState(() => _file = null); _startDetect(); },
              child: const Text("Retake", style: TextStyle(color: Colors.white)))),
            const SizedBox(width: 12),
            Expanded(child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
              onPressed: _next, child: const Text("Next"))),
          ])),
        ]));
    }

    return Scaffold(backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white,
        title: Text("Create $_mode"),
        actions: [
          TextButton(onPressed: () { setState(() { _ai = !_ai; _faces = []; });
              if (_ai) _startDetect(); },
            child: Text(_ai ? "AI ON" : "AI OFF",
              style: TextStyle(color: _ai ? Colors.green : Colors.white54,
                fontWeight: FontWeight.bold))),
          IconButton(icon: const Icon(Icons.cameraswitch), onPressed: _switchCam),
          IconButton(icon: const Icon(Icons.music_note),
            onPressed: () => showSongPicker(context, _audio, _song,
              (name, url) => setState(() { _song = name; _songUrl = url; }))),
        ]),
      body: Stack(children: [
        Positioned.fill(child: _init && _cam != null
          ? ColorFiltered(colorFilter: beautyFilter(_beauty),
              child: CameraPreview(_cam!))
          : const Center(child: CircularProgressIndicator(color: Colors.white))),
        if (_ai) ...buildStickers(screen: MediaQuery.of(context).size,
          faces: _faces, imgSize: _imgSize, sticker: _sticker,
          cameras: _cameras, selCam: _selCam),
        Positioned(top: 20, left: 0, right: 0, child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [_modeBtn("Reel"), _modeBtn("Video"), _modeBtn("Story")])),
        if (_song != "No Song") Positioned(top: 65, left: 0, right: 0,
          child: Center(child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: Colors.black54,
              borderRadius: BorderRadius.circular(20)),
            child: Text("🎵 $_song", style: const TextStyle(
              color: Colors.pink, fontSize: 12))))),
        if (_isRec) Positioned(top: 100, left: 0, right: 0, child: Center(
          child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: Colors.red,
              borderRadius: BorderRadius.circular(20)),
            child: Text(_fmt(_sec), style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold))))),
        Positioned(bottom: 215, left: 20, right: 20, child: Column(children: [
          Row(children: [const Icon(Icons.face_retouching_natural,
              color: Colors.white, size: 16), const SizedBox(width: 8),
            Text("Beauty ${(_beauty * 100).toInt()}%",
              style: const TextStyle(color: Colors.white,
                fontSize: 12, fontWeight: FontWeight.bold))]),
          Slider(value: _beauty, min: 0, max: 1, activeColor: Colors.pink,
            inactiveColor: Colors.white24,
            onChanged: (v) => setState(() => _beauty = v)),
        ])),
        Positioned(bottom: 125, left: 0, right: 0, height: 82, child: Column(children: [
          Text(camEffects[_effect][0] as String, style: const TextStyle(
            color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Expanded(child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(
              horizontal: MediaQuery.of(context).size.width / 2 - 28),
            itemCount: camEffects.length,
            itemBuilder: (_, i) {
              bool sel = i == _effect;
              return GestureDetector(
                onTap: () => setState(() { _effect = i;
                  _sticker = camEffects[i][2] as String;
                  _beauty = (camEffects[i][3] as num).toDouble(); }),
                child: Container(width: 56, height: 56,
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(shape: BoxShape.circle,
                    color: sel ? Colors.pink : Colors.black54,
                    border: Border.all(color: sel ? Colors.white : Colors.white38,
                      width: sel ? 3 : 1.5)),
                  child: Center(child: Text(camEffects[i][1] as String,
                    style: TextStyle(fontSize: sel ? 26 : 21)))));
            })),
        ])),
        Positioned(bottom: 95, left: 0, right: 0, child: Center(
          child: Text(_isRec ? "Video ban raha hai, phir dabao band karne ko"
                              : "Tap = Photo  |  Daba ke rakho = Video",
            style: const TextStyle(color: Colors.white70, fontSize: 11)))),
        Positioned(bottom: 30, left: 0, right: 0, child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          GestureDetector(onTap: _gallery, child: const Column(children: [
            Icon(Icons.photo_library, color: Colors.white, size: 32),
            SizedBox(height: 4),
            Text("Gallery", style: TextStyle(color: Colors.white, fontSize: 12))])),
          GestureDetector(onTap: _photo, onLongPress: _toggleRec,
            child: Container(padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 4)),
              child: Container(padding: const EdgeInsets.all(30),
                decoration: BoxDecoration(
                  color: _isRec ? Colors.red : Colors.white,
                  shape: BoxShape.circle),
                child: Icon(_isRec ? Icons.stop : Icons.camera_alt,
                  size: 32, color: Colors.black)))),
          const SizedBox(width: 50),
        ])),
      ]));
  }
}
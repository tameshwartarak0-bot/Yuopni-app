import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_compress/video_compress.dart';
import 'package:http/http.dart' as http;
import '../global.dart';
import 'ar_filter_page.dart';

class UploadPage extends StatefulWidget {
  final File? prefile;
  final bool? isVideo;
  final bool? isLong;
  final String? songName;
  final String? songUrl;
  const UploadPage({super.key, this.prefile, this.isVideo, this.isLong, this.songName, this.songUrl});
  @override State<UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<UploadPage> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  File? _file;
  bool _isVideo = false;
  bool _isLongVideo = false;
  bool _isUploading = false;
  bool _isCompressing = false;
  double _progress = 0;
  VideoPlayerController? _previewCtrl;
  String _song = "No Song";
  String _songUrl = "";
  String _search = "";
  double _startValue = 0.0;
  double _endValue = 0.0;
  bool _showTrimmer = false;
  final AudioPlayer _audioPlayer = AudioPlayer();

  static const String cloudName = "b7qkm3lk";
  static const String uploadPreset = "yuopni_upload";
  final FlutterLocalNotificationsPlugin _notif = FlutterLocalNotificationsPlugin();

  @override
  void initState() {
    super.initState();
    _initNotif();
    _audioPlayer.setLoopMode(LoopMode.one);
    if (widget.prefile != null) {
      _file = widget.prefile;
      _isVideo = widget.isVideo ?? false;
      _isLongVideo = widget.isLong ?? false;
      _song = widget.songName ?? "No Song";
      _songUrl = widget.songUrl ?? "";
      if (_isVideo && _file != null) _loadVideo(_file!);
      _descCtrl.text = _song != "No Song" ? "Song: $_song" : "";
    }
  }

  Future<void> _initNotif() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _notif.initialize(const InitializationSettings(android: android));
  }

  Future<void> _updateNotif(double p, String msg) async {
    if (p < 0) p = 0; if (p > 100) p = 100;
    try { globalUploadProgress.value = p; isUploadingGlobal.value = p < 100; } catch (_) {}
    try {
      await _notif.show(0, 'Yuopni - ${p.toStringAsFixed(0)}% $msg', msg, NotificationDetails(android: AndroidNotificationDetails('yuopni_upload', 'Yuopni Uploads', importance: Importance.low, ongoing: p < 100, autoCancel: p >= 100, showProgress: true, maxProgress: 100, progress: p.toInt(), onlyAlertOnce: true)));
    } catch (_) {}
  }

  Future<File> _compressVideo(File file) async {
    setState(() => _isCompressing = true);
    await _updateNotif(5, "Compressing video...");
    try {
      var quality = file.lengthSync() > 30 * 1024 * 1024 ? VideoQuality.LowQuality : VideoQuality.MediumQuality;
      final info = await VideoCompress.compressVideo(file.path, quality: quality, deleteOrigin: false, includeAudio: true);
      if (info != null && info.path != null) {
        File compressed = File(info.path!);
        double comp = compressed.lengthSync() / 1024 / 1024;
        debugPrint("Compress: ${file.lengthSync() / 1024 / 1024}MB -> ${comp}MB");
        if (comp > 15 && quality == VideoQuality.MediumQuality) {
          VideoCompress.deleteAllCache();
          final info2 = await VideoCompress.compressVideo(compressed.path, quality: VideoQuality.LowQuality, deleteOrigin: false);
          if (info2 != null && info2.path != null) compressed = File(info2.path!);
        }
        setState(() => _isCompressing = false);
        return compressed;
      }
    } catch (e) { debugPrint("Compress error $e"); }
    setState(() => _isCompressing = false);
    return file;
  }

  String _fmt(int sec) { final m = sec ~/ 60; final s = sec % 60; return "$m:${s.toString().padLeft(2, '0')}"; }

  Future<void> _loadVideo(File file) async {
    _previewCtrl?.dispose();
    _previewCtrl = VideoPlayerController.file(file);
    await _previewCtrl!.initialize();
    if (mounted) {
      if (!_isLongVideo) {
        setState(() {
          _showTrimmer = true;
          _endValue = _previewCtrl!.value.duration.inSeconds > 30 ? 30 : _previewCtrl!.value.duration.inSeconds.toDouble();
          _startValue = 0;
        });
      } else {
        setState(() => _showTrimmer = false);
      }
      _previewCtrl!.setLooping(true);
      _previewCtrl!.play();
      setState(() {});
    }
  }

  Future<void> _pickImage() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 50);
    if (x != null) { _previewCtrl?.dispose(); _previewCtrl = null; setState(() { _file = File(x.path); _isVideo = false; _isLongVideo = false; _showTrimmer = false; }); }
  }

  Future<void> _pickVideo() async {
    final x = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(seconds: 90));
    if (x != null) { File f = File(x.path); setState(() { _file = f; _isVideo = true; _isLongVideo = false; }); await _loadVideo(f); }
  }

  Future<void> _pickLongVideo() async {
    final x = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (x != null) { File f = File(x.path); setState(() { _file = f; _isVideo = true; _isLongVideo = true; _showTrimmer = false; }); await _loadVideo(f); }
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

  Future<void> _selectSong() async {
    _audioPlayer.stop();
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.black, builder: (_) {
      return StatefulBuilder(builder: (c, setM) {
        return Container(height: MediaQuery.of(context).size.height * 0.85, padding: const EdgeInsets.all(12), child: Column(children: [
          Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[700], borderRadius: BorderRadius.circular(10))),
          const SizedBox(height: 12),
          TextField(style: const TextStyle(color: Colors.white), decoration: InputDecoration(prefixIcon: const Icon(Icons.search, color: Colors.white54), hintText: "Koi bhi gaana search karo...", hintStyle: const TextStyle(color: Colors.white54), filled: true, fillColor: Colors.white10, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))), onChanged: (v) => setM(() => _search = v)),
          const SizedBox(height: 10),
          Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(future: _getSongs(_search), builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.pink));
            var songs = snap.data ?? [];
            if (songs.isEmpty) return const Center(child: Text("Koi gaana nahi mila", style: TextStyle(color: Colors.white54)));
            return ListView.builder(itemCount: songs.length, itemBuilder: (ctx, i) {
              var s = songs[i]; String name = s['name'].toString(); String url = s['previewUrl'].toString();
              bool selected = _song == name;
              return ListTile(
                leading: s['image'].toString().isNotEmpty ? CircleAvatar(backgroundImage: NetworkImage(s['image'].toString())) : const CircleAvatar(child: Icon(Icons.music_note)),
                title: Text(name, style: TextStyle(color: selected ? Colors.pink : Colors.white, fontSize: 14)),
                subtitle: Text(s['artist'].toString(), style: const TextStyle(color: Colors.white54, fontSize: 12)),
                trailing: IconButton(icon: const Icon(Icons.play_circle, color: Colors.white70), onPressed: () async { if (url.isEmpty) return; await _audioPlayer.stop(); try { await _audioPlayer.setUrl(url); await _audioPlayer.play(); } catch (_) {} }),
                onTap: () async {
                  setState(() { _song = name; _songUrl = url; _descCtrl.text = "Song: $name"; });
                  Navigator.pop(context); await _audioPlayer.stop();
                  try { await _audioPlayer.setUrl(url); await _audioPlayer.play(); if (_previewCtrl != null) await _previewCtrl!.setVolume(0); } catch (_) {}
                },
              );
            });
          })),
          ListTile(leading: const CircleAvatar(child: Icon(Icons.music_off)), title: const Text("No Song", style: TextStyle(color: Colors.white)), onTap: () { setState(() { _song = "No Song"; _songUrl = ""; }); Navigator.pop(context); _audioPlayer.stop(); }),
        ]));
      });
    });
  }

  // FIX - 100% pe atakne wali galti yahi thi
  Future<String> _uploadToCloudinary(File file, bool isVideo, Function(double) onProgress) async {
    dio.Dio dioClient = dio.Dio();
    dioClient.options.connectTimeout = const Duration(minutes: 5);
    dioClient.options.receiveTimeout = const Duration(minutes: 5);
    dioClient.options.sendTimeout = const Duration(minutes: 5);

    dio.FormData formData = dio.FormData.fromMap({
      'upload_preset': uploadPreset,
      'file': await dio.MultipartFile.fromFile(file.path),
      // eager wali 2 line HATA DI - yahi 100% pe atka rahi thi
      // Cloudinary ko Video badalne ko mat bolo, seedha URL le lo
    });

    debugPrint("Cloudinary Upload Start: ${file.path} isVideo=$isVideo");
    var res = await dioClient.post(
      "https://api.cloudinary.com/v1_1/$cloudName/${isVideo ? "video" : "image"}/upload",
      data: formData,
      onSendProgress: (s, t) {
        if (t != 0) {
          double p = s / t * 100;
          if (p > 100) p = 100;
          onProgress(p);
          _updateNotif(p, "Uploading...");
        }
      },
    );
    debugPrint("Cloudinary Response: ${res.statusCode} ${res.data}");
    String url = (res.data?['secure_url'] ?? "").toString();
    if (url.isEmpty) {
      throw "Cloudinary se URL nahi mila. Preset 'yuopni_upload' ko Unsigned karo. Error: ${res.data}";
    }
    return url;
  }

  Future<void> _upload() async {
    if (_file == null || _titleCtrl.text.trim().isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Title aur file dono chahiye"))); return; }
    if (_isUploading) return;
    setState(() { _isUploading = true; _progress = 0; });
    try { isUploadingGlobal.value = true; } catch (_) {}
    await _updateNotif(0, "Starting...");
    try {
      File fileToUpload = _file!;
      if (_isVideo) {
        debugPrint("Compress start...");
        fileToUpload = await _compressVideo(fileToUpload);
        debugPrint("Compress done: ${fileToUpload.path}");
      }

      debugPrint("Cloudinary upload start...");
      String url = await _uploadToCloudinary(fileToUpload, _isVideo, (p) { if (mounted) setState(() => _progress = p); });
      debugPrint("Cloudinary upload done: $url");

      await _updateNotif(95, "Saving...");
      DocumentReference docRef = FirebaseFirestore.instance.collection('posts').doc();
      String docId = docRef.id;
      await docRef.set({
        'uid': FirebaseAuth.instance.currentUser!.uid, 'title': _titleCtrl.text.trim(), 'title_search': _titleCtrl.text.trim().toLowerCase(), 'title_lower': _titleCtrl.text.trim().toLowerCase(),
        'description': _descCtrl.text.trim(), 'songName': _song, 'songUrl': _songUrl,
        'mediaUrl': url, 'videoUrl': url, 'imageUrl': url, 'thumbnail': url,
        'isVideo': _isVideo, 'isLongVideo': _isLongVideo,
        'duration': _endValue > 0 ? (_endValue - _startValue).toInt() : _previewCtrl?.value.duration.inSeconds ?? 0,
        'username': FirebaseAuth.instance.currentUser!.displayName ?? "User", 'userPhoto': FirebaseAuth.instance.currentUser!.photoURL ?? "",
        'createdAt': FieldValue.serverTimestamp(), 'timestamp': FieldValue.serverTimestamp(),
        'likes': [], 'views': 0, 'views_count': 0, 'viewsCount': 0, 'likes_count': 0, 'comments_count': 0,
        'docId': docId, 'shareLink': "https://yuopni.com/video?id=$docId", 'type': _isVideo ? (_isLongVideo ? 'video' : 'reel') : 'post',
        'compressed': true, 'quality': '480p',
      });
      debugPrint("Firestore save done ✅");

      await _notif.cancel(0);
      try { isUploadingGlobal.value = false; globalUploadProgress.value = 0; } catch (_) {}
      _audioPlayer.stop();
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Upload ho gaya! ✅"))); Navigator.pop(context); }
    } catch (e) {
      debugPrint("Upload Error: $e");
      await _notif.cancel(0);
      try { isUploadingGlobal.value = false; } catch (_) {}
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red, duration: const Duration(seconds: 5)));
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override void dispose() { _previewCtrl?.dispose(); _audioPlayer.dispose(); _titleCtrl.dispose(); _descCtrl.dispose(); VideoCompress.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(!_isVideo ? "Upload Photo" : _isLongVideo ? "Upload Video" : "Upload Reel"), backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(children: [
        TextField(controller: _titleCtrl, style: const TextStyle(color: Colors.white), decoration: InputDecoration(labelText: "Title *", labelStyle: const TextStyle(color: Colors.white54), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)))),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: OutlinedButton.icon(icon: const Icon(Icons.music_note, color: Colors.pink), label: Text(_song == "No Song" ? "iTunes se Gaana Add Karo 🎵" : "Song: $_song", style: const TextStyle(color: Colors.pink)), onPressed: _selectSong)),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: OutlinedButton.icon(icon: const Icon(Icons.face_retouching_natural, color: Colors.cyan), label: const Text("AR Filter Camera 📸", style: TextStyle(color: Colors.cyan, fontWeight: FontWeight.bold)), style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.cyan)), onPressed: () { Navigator.push(context, MaterialPageRoute(builder: (_) => const ARFilterPage())); })),
        const SizedBox(height: 12),
        Container(height: 220, width: double.infinity, decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(12)), child: _file == null ? const Icon(Icons.videocam, size: 60, color: Colors.green) : _isVideo ? (_previewCtrl?.value.isInitialized == true ? Stack(alignment: Alignment.center, children: [ClipRRect(borderRadius: BorderRadius.circular(12), child: AspectRatio(aspectRatio: _previewCtrl!.value.aspectRatio, child: VideoPlayer(_previewCtrl!))), GestureDetector(onTap: () { setState(() { _previewCtrl!.value.isPlaying ? _previewCtrl!.pause() : _previewCtrl!.play(); }); }, child: Icon(_previewCtrl!.value.isPlaying ? Icons.pause_circle : Icons.play_circle, size: 50, color: Colors.white70))]) : Center(child: Text(_file!.path.split('/').last, style: const TextStyle(color: Colors.white70)))) : ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(_file!, fit: BoxFit.cover, width: double.infinity))),
        const SizedBox(height: 12),
        if (_showTrimmer && _previewCtrl != null) Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text("Start: ${_fmt(_startValue.toInt())}", style: const TextStyle(color: Colors.white70, fontSize: 12)), Text("End: ${_fmt(_endValue.toInt())}", style: const TextStyle(color: Colors.white70, fontSize: 12))]),
          RangeSlider(min: 0, max: _previewCtrl!.value.duration.inSeconds.toDouble(), values: RangeValues(_startValue, _endValue), activeColor: Colors.pink, onChanged: (v) { setState(() { _startValue = v.start; _endValue = v.end; }); }),
          const Text("Trim note: Full video upload hoga", style: TextStyle(color: Colors.white38, fontSize: 10)),
        ]),
        if (_isCompressing) const Column(children: [LinearProgressIndicator(color: Colors.cyan), SizedBox(height: 8), Text("Compressing - data bacha raha hu...", style: TextStyle(color: Colors.cyan))]),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: _isUploading ? null : _pickImage, child: const Text("Photo"))),
          const SizedBox(width: 6),
          Expanded(child: OutlinedButton(onPressed: _isUploading ? null : _pickVideo, child: const Text("Reel"))),
          const SizedBox(width: 6),
          Expanded(child: OutlinedButton(onPressed: _isUploading ? null : _pickLongVideo, style: OutlinedButton.styleFrom(foregroundColor: Colors.red), child: const Text("Video"))),
        ]),
        const SizedBox(height: 20),
        if (_isUploading) Column(children: [LinearProgressIndicator(value: _progress / 100, minHeight: 8, color: _isLongVideo ? Colors.red : Colors.green, backgroundColor: Colors.white24), const SizedBox(height: 10), Text("${_progress.toStringAsFixed(0)}% Upload ho raha hai...", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))]),
        const SizedBox(height: 10),
        SizedBox(width: double.infinity, child: ElevatedButton(onPressed: _isUploading ? null : _upload, style: ElevatedButton.styleFrom(backgroundColor: _isLongVideo ? Colors.red : Colors.white, foregroundColor: _isLongVideo ? Colors.white : Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)), child: Text(_isUploading ? "${_progress.toStringAsFixed(0)}%..." : "Upload Karo"))),
      ])),
    );
  }
}
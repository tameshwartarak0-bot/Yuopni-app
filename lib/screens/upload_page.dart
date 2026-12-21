import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_compress/video_compress.dart';
import 'package:http/http.dart' as http;
import 'upload_service.dart';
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
  VideoPlayerController? _previewCtrl;
  String _song = "No Song";
  String _songUrl = "";
  String _search = "";
  double _startValue = 0.0;
  double _endValue = 0.0;
  bool _showTrimmer = false;
  bool _isCompressing = false;
  final AudioPlayer _audioPlayer = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _audioPlayer.setLoopMode(LoopMode.one);
    if (widget.prefile != null) {
      _file = widget.prefile;
      _isVideo = widget.isVideo ?? false;
      _isLongVideo = widget.isLong ?? false;
      _song = widget.songName ?? "No Song";
      _songUrl = (_song == "No Song") ? "" : (widget.songUrl ?? "").trim();
      if (_songUrl == " ") _songUrl = "";
      if (_isVideo && _file != null) _loadVideo(_file!);
      _descCtrl.text = _song != "No Song" ? "Song: $_song" : "";
    }
  }

  String _fmt(int sec) { final m = sec ~/ 60; final s = sec % 60; return "$m:${s.toString().padLeft(2, '0')}"; }

  Future<void> _playPreviewWithSong() async {
    if (_previewCtrl == null) return;
    try {
      if (_song != "No Song" && _songUrl.isNotEmpty) {
        await _previewCtrl!.setVolume(0);
        await _audioPlayer.stop();
        await _audioPlayer.setUrl(_songUrl);
        await _audioPlayer.play();
      } else {
        await _previewCtrl!.setVolume(1.0);
        await _audioPlayer.stop();
      }
    } catch (_) {}
  }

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
      await _playPreviewWithSong();
      await _previewCtrl!.play();
      setState(() {});
    }
  }

  Future<void> _pickImage() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (x != null) {
      await _audioPlayer.stop();
      _previewCtrl?.dispose(); _previewCtrl = null;
      setState(() { _file = File(x.path); _isVideo = false; _isLongVideo = false; _showTrimmer = false; });
    }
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
              var s = songs[i]; String name = s['name'].toString(); String url = (s['previewUrl'] ?? "").toString();
              bool selected = _song == name;
              return ListTile(
                leading: s['image'].toString().isNotEmpty ? CircleAvatar(backgroundImage: NetworkImage(s['image'].toString())) : const CircleAvatar(child: Icon(Icons.music_note)),
                title: Text(name, style: TextStyle(color: selected ? Colors.pink : Colors.white, fontSize: 14)),
                subtitle: Text(s['artist'].toString(), style: const TextStyle(color: Colors.white54, fontSize: 12)),
                trailing: IconButton(icon: const Icon(Icons.play_circle, color: Colors.white70), onPressed: () async { if (url.isEmpty) return; await _audioPlayer.stop(); try { await _audioPlayer.setUrl(url); await _audioPlayer.play(); } catch (_) {} }),
                onTap: () async {
                  if (url.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Is gaane ka preview nahi mila, dusra gaana try karo")));
                    return;
                  }
                  setState(() { _song = name; _songUrl = url; _descCtrl.text = "Song: $name"; });
                  Navigator.pop(context); await _audioPlayer.stop();
                  try { await _audioPlayer.setUrl(url); await _audioPlayer.play(); if (_previewCtrl != null) await _previewCtrl!.setVolume(0); } catch (_) {}
                },
              );
            });
          })),
          ListTile(leading: const CircleAvatar(child: Icon(Icons.music_off)), title: const Text("No Song", style: TextStyle(color: Colors.white)), onTap: () {
            setState(() { _song = "No Song"; _songUrl = ""; _descCtrl.text = ""; });
            Navigator.pop(context); _audioPlayer.stop();
            _previewCtrl?.setVolume(1.0);
          }),
        ]));
      });
    });
  }

  // ✅ UPLOAD - Pehle Trim + Compress, fir Upload. Isse Data + Time dono bachega
  Future<void> _upload() async {
    if (_file == null || _titleCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Title aur file dono chahiye")));
      return;
    }
    setState(() => _isCompressing = true);
    try {
      File file = _file!;
      // 1. TRIM - Agar Reel hai aur Trim kiya hai to utna hi hissa lo
      if (_isVideo && !_isLongVideo && _showTrimmer && _endValue > _startValue) {
        try {
          var trimmed = await VideoCompress.trimVideo(file.path, startTime: _startValue.toInt(), endTime: _endValue.toInt());
          if (trimmed != null && trimmed.path != null) file = File(trimmed.path!);
        } catch (_) {}
      }
      // 2. COMPRESS - Video ko Medium Quality me chota karo - 50MB -> 10MB
      if (_isVideo) {
        try {
          var compressed = await VideoCompress.compressVideo(file.path, quality: VideoQuality.MediumQuality, deleteOrigin: false, includeAudio: true);
          if (compressed != null && compressed.path != null) file = File(compressed.path!);
        } catch (_) {}
      }

      bool isV = _isVideo;
      bool isLong = _isLongVideo;
      String title = _titleCtrl.text.trim();
      String desc = _descCtrl.text.trim();
      String sName = (_song == "No Song") ? "No Song" : _song;
      String sUrl = (_song == "No Song") ? "" : _songUrl.trim();
      int dur = _endValue > 0 ? (_endValue - _startValue).toInt() : _previewCtrl?.value.duration.inSeconds ?? 0;

      UploadService.startUpload(
        file: file, isVideo: isV, isLongVideo: isLong,
        title: title, desc: desc, songName: sName, songUrl: sUrl, duration: dur,
      );

      _audioPlayer.stop();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Upload Background me chal raha hai ✅ - Notification me dekho")));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally {
      if (mounted) setState(() => _isCompressing = false);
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
        Container(height: 220, width: double.infinity, decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(12)), child: _file == null ? const Icon(Icons.videocam, size: 60, color: Colors.green) : _isVideo ? (_previewCtrl?.value.isInitialized == true ? Stack(alignment: Alignment.center, children: [ClipRRect(borderRadius: BorderRadius.circular(12), child: AspectRatio(aspectRatio: _previewCtrl!.value.aspectRatio, child: VideoPlayer(_previewCtrl!))), GestureDetector(onTap: () async {
          if (_previewCtrl!.value.isPlaying) { await _previewCtrl!.pause(); await _audioPlayer.pause(); } else { await _previewCtrl!.play(); if (_song != "No Song" && _songUrl.isNotEmpty) await _audioPlayer.play(); }
          setState(() {});
        }, child: Icon(_previewCtrl!.value.isPlaying ? Icons.pause_circle : Icons.play_circle, size: 50, color: Colors.white70))]) : Center(child: Text(_file!.path.split('/').last, style: const TextStyle(color: Colors.white70)))) : ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(_file!, fit: BoxFit.cover, width: double.infinity))),
        const SizedBox(height: 12),
        if (_showTrimmer && _previewCtrl != null) Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text("Start: ${_fmt(_startValue.toInt())}", style: const TextStyle(color: Colors.white70, fontSize: 12)), Text("End: ${_fmt(_endValue.toInt())}", style: const TextStyle(color: Colors.white70, fontSize: 12))]),
          RangeSlider(min: 0, max: _previewCtrl!.value.duration.inSeconds.toDouble(), values: RangeValues(_startValue, _endValue), activeColor: Colors.pink, onChanged: (v) { setState(() { _startValue = v.start; _endValue = v.end; }); }),
          const Text("✅ Trim wala hissa hi Upload hoga", style: TextStyle(color: Colors.green, fontSize: 11, fontWeight: FontWeight.bold)),
        ]),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: _pickImage, child: const Text("Photo"))),
          const SizedBox(width: 6),
          Expanded(child: OutlinedButton(onPressed: _pickVideo, child: const Text("Reel"))),
          const SizedBox(width: 6),
          Expanded(child: OutlinedButton(onPressed: _pickLongVideo, style: OutlinedButton.styleFrom(foregroundColor: Colors.red), child: const Text("Video"))),
        ]),
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: ElevatedButton(onPressed: _isCompressing ? null : _upload, style: ElevatedButton.styleFrom(backgroundColor: _isLongVideo ? Colors.red : Colors.white, foregroundColor: _isLongVideo ? Colors.white : Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)), child: Text(_isCompressing ? "Compress ho raha hai... Ruko ⏳" : "Upload Karo"))),
      ])),
    );
  }
}
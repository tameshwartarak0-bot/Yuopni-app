import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';
import 'package:visibility_detector/visibility_detector.dart';
import '../global.dart';
import 'reel_page.dart';

// ✅ FIX 3 - DATA BACHANE WALA FUNCTION
// Cloudinary ka link aate hi usko chota kar dega
String optimizeCloudinaryUrl(String url, {bool isVideo = false}) {
  if (url.isEmpty) return url;
  if (!url.contains('res.cloudinary.com')) return url;
  if (url.contains('q_auto')) return url; // Pehle se fix hai to dobara mat lagao
  // /upload/ ke baad transform lagao
  if (isVideo) {
    return url.replaceFirst('/upload/', '/upload/q_auto,f_auto,w_720,c_limit/');
  } else {
    return url.replaceFirst('/upload/', '/upload/q_auto,f_auto,w_800,c_limit/');
  }
}

// Ek hi Video chalega - jo Screen me hai, uski ID yaha hogi
ValueNotifier<String?> currentPlayingId = ValueNotifier<String?>(null);

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Column(
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: isUploadingGlobal,
            builder: (_, uploading, __) {
              if (!uploading) return const SizedBox.shrink();
              return ValueListenableBuilder<double>(
                valueListenable: globalUploadProgress,
                builder: (_, p, __) {
                  return Container(
                    color: Colors.green.withOpacity(0.2),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Column(children: [
                      Row(children: [
                        const Icon(Icons.cloud_upload, color: Colors.green, size: 16),
                        const SizedBox(width: 8),
                        Expanded(child: Text("${p.toStringAsFixed(0)}% Upload ho raha hai...", style: const TextStyle(color: Colors.green, fontSize: 12, fontWeight: FontWeight.bold))),
                        Text("${p.toStringAsFixed(0)}%", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ]),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: p / 100, minHeight: 4, color: Colors.green, backgroundColor: Colors.white24),
                    ]),
                  );
                },
              );
            },
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('posts').orderBy('createdAt', descending: true).limit(15).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.white));
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return const Center(child: Text("Abhi koi Post nahi", style: TextStyle(color: Colors.white)));
                var docs = snapshot.data!.docs;
                return ListView.builder(
                  addAutomaticKeepAlives: false,
                  cacheExtent: 300, // ✅ FIX - 500 se 300 kiya, kam data preload hoga
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    var data = docs[i].data() as Map<String, dynamic>;
                    String videoUrlRaw = (data['videoUrl'] ?? data['mediaUrl'] ?? '').toString().trim();
                    String mediaUrlRaw = (data['mediaUrl'] ?? data['videoUrl'] ?? '').toString().trim();
                    String thumbUrlRaw = (data['thumbnail'] ?? data['imageUrl'] ?? mediaUrl).toString().trim();

                    bool isVideo = data['isVideo'] == true;
                    if (!isVideo && videoUrlRaw.toLowerCase().contains('.mp4')) isVideo = true;
                    if (isVideo && videoUrlRaw.isEmpty) isVideo = false;

                    // ✅ FIX - Yaha URL ko chota karke bheja
                    String videoUrl = optimizeCloudinaryUrl(videoUrlRaw, isVideo: true);
                    String mediaUrl = optimizeCloudinaryUrl(mediaUrlRaw, isVideo: isVideo);
                    String thumbUrl = optimizeCloudinaryUrl(thumbUrlRaw, isVideo: false);
                    if (thumbUrl.toLowerCase().contains('.mp4')) thumbUrl = "";

                    String title = (data['title'] ?? data['caption'] ?? '').toString();
                    String displayName = (data['username'] ?? 'User').toString();
                    if (displayName.contains('@')) displayName = 'User';
                    String photoUrl = (data['userPhoto'] ?? '').toString();
                    String songName = (data['songName'] ?? '').toString();
                    String songUrl = (data['songUrl'] ?? '').toString().trim();

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      color: Colors.grey[900],
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        ListTile(
                          leading: CircleAvatar(backgroundColor: Colors.grey[800], backgroundImage: photoUrl.startsWith('http') ? NetworkImage(photoUrl) : null),
                          title: Text(displayName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                          subtitle: Text(title, style: const TextStyle(color: Colors.white70, fontSize: 12), maxLines: 2),
                        ),
                        if (isVideo)
                          AutoPlayVideoCard(videoUrl: videoUrl, thumbUrl: thumbUrl, songUrl: songUrl, songName: songName, docs: docs, index: i, docId: docs[i].id)
                        else
                          CachedNetworkImage(imageUrl: mediaUrl, width: double.infinity, height: 420, fit: BoxFit.cover, memCacheHeight: 800, memCacheWidth: 800),
                        if (songName.isNotEmpty && songName != "No Song")
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            child: Row(children: [
                              const Icon(Icons.music_note, color: Colors.pink, size: 14),
                              const SizedBox(width: 5),
                              Expanded(child: Text(songName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12))),
                              const Icon(Icons.volume_up, color: Colors.green, size: 14),
                              const SizedBox(width: 4),
                              const Text("Gaana baj raha hai", style: TextStyle(color: Colors.white54, fontSize: 11)),
                            ]),
                          ),
                      ]),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class AutoPlayVideoCard extends StatefulWidget {
  final String videoUrl, thumbUrl, docId;
  final String songUrl, songName;
  final List<QueryDocumentSnapshot> docs;
  final int index;
  const AutoPlayVideoCard({super.key, required this.videoUrl, required this.thumbUrl, required this.docs, required this.index, required this.docId, this.songUrl = "", this.songName = "No Song"});
  @override State<AutoPlayVideoCard> createState() => _AutoPlayVideoCardState();
}

class _AutoPlayVideoCardState extends State<AutoPlayVideoCard> {
  VideoPlayerController? _controller;
  final AudioPlayer _songPlayer = AudioPlayer();
  bool _initialized = false;
  bool _isError = false;
  bool _isInitializing = false;
  bool _isVisible = false;
  String _currentSongUrl = "";

  bool get _hasSong => widget.songUrl.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _songPlayer.setLoopMode(LoopMode.one);
    pauseHomeNotifier.addListener(_handleGlobalPause);
    currentPlayingId.addListener(_handleCurrentChange);
  }

  void _handleCurrentChange() {
    if (!mounted || _controller == null || !_initialized) return;
    if (currentPlayingId.value != widget.docId) {
      if (_controller!.value.isPlaying) _controller!.pause();
      _songPlayer.pause();
    } else {
      if (!_controller!.value.isPlaying && _isVisible && !pauseHomeNotifier.value) {
        _playWithSong();
      }
    }
  }

  Future<void> _playWithSong() async {
    if (_controller == null || !mounted) return;
    if (pauseHomeNotifier.value) return;
    try {
      if (_hasSong) {
        await _controller!.setVolume(0);
        if (_currentSongUrl != widget.songUrl.trim()) {
          _currentSongUrl = widget.songUrl.trim();
          await _songPlayer.stop();
          await _songPlayer.setUrl(_currentSongUrl);
        }
        // ✅ FIX 2 - SONG SYNC: Video jaha se chalega, Song wahi se chalega
        // Dono ko ek saath play karo
        await _controller!.play();
        if (!_songPlayer.playing) {
          await _songPlayer.seek(Duration.zero);
          await _songPlayer.play();
        }
      } else {
        await _controller!.setVolume(1.0);
        await _songPlayer.stop();
        _currentSongUrl = "";
        await _controller!.play();
      }
    } catch (_) {
      try { await _controller!.play(); } catch (_) {}
    }
  }

  Future<void> _pauseAll() async {
    try { await _controller?.pause(); } catch (_) {}
    try { await _songPlayer.pause(); } catch (_) {}
  }

  Future<void> _initVideo() async {
    if (_isInitializing || _initialized || _isError) return;
    if (widget.videoUrl.isEmpty || !widget.videoUrl.startsWith('http')) {
      if (mounted) setState(() => _isError = true);
      return;
    }
    _isInitializing = true;
    try {
      final controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl));
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(_hasSong ? 0 : 1.0);
      if (!mounted) { controller.dispose(); return; }
      _controller = controller;
      setState(() { _initialized = true; _isInitializing = false; });
      if (_isVisible && currentPlayingId.value == widget.docId && !pauseHomeNotifier.value) {
        _playWithSong();
      }
    } catch (e) {
      _isInitializing = false;
      if (mounted) setState(() => _isError = true);
    }
  }

  void _handleGlobalPause() {
    if (!_initialized || _controller == null) return;
    if (pauseHomeNotifier.value) {
      _pauseAll();
    } else if (_isVisible && currentPlayingId.value == widget.docId) {
      _playWithSong();
    }
  }

  void _onVisibilityChanged(VisibilityInfo info) {
    bool nowVisible = info.visibleFraction > 0.6;
    if (nowVisible == _isVisible && nowVisible) return;
    _isVisible = nowVisible;
    if (nowVisible) {
      currentPlayingId.value = widget.docId;
      if (!_initialized && !_isError) {
        _initVideo();
      } else if (_initialized && !pauseHomeNotifier.value) {
        _playWithSong();
      }
    } else {
      if (currentPlayingId.value == widget.docId) currentPlayingId.value = null;
      _pauseAll();
    }
  }

  @override
  void dispose() {
    if (currentPlayingId.value == widget.docId) currentPlayingId.value = null;
    pauseHomeNotifier.removeListener(_handleGlobalPause);
    currentPlayingId.removeListener(_handleCurrentChange);
    _controller?.dispose();
    _songPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return VisibilityDetector(
      key: Key(widget.docId),
      onVisibilityChanged: _onVisibilityChanged,
      child: InkWell(
        onTap: () {
          _pauseAll();
          pauseHomeNotifier.value = true;
          pauseReelsNotifier.value = false;
          currentPlayingId.value = null;
          Navigator.push(context, MaterialPageRoute(builder: (_) => ReelPage(myReels: widget.docs, initialIndex: widget.index))).then((_) {
            pauseReelsNotifier.value = true;
            pauseHomeNotifier.value = false;
            if (_isVisible) currentPlayingId.value = widget.docId;
          });
        },
        child: Container(
          height: 420,
          width: double.infinity,
          color: Colors.black,
          child: _isError
              ? const Icon(Icons.broken_image, color: Colors.white24)
              : _initialized
                  ? Stack(children: [
                      // ✅ FIX 1 - FULL SCREEN: AspectRatio hataya, FittedBox + cover lagaya
                      // Ab video pura box bharega, aadha nahi dikhega
                      SizedBox.expand(
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: _controller!.value.size.width,
                            height: _controller!.value.size.height,
                            child: VideoPlayer(_controller!),
                          ),
                        ),
                      ),
                      if (_hasSong) const Positioned(top: 10, right: 10, child: Row(children: [Icon(Icons.music_note, color: Colors.white, size: 14), SizedBox(width: 4), Text("Song 🎵", style: TextStyle(color: Colors.white, fontSize: 11))])),
                    ])
                  : Stack(alignment: Alignment.center, children: [
                      if (widget.thumbUrl.isNotEmpty) CachedNetworkImage(imageUrl: widget.thumbUrl, width: double.infinity, height: 420, fit: BoxFit.cover, memCacheHeight: 600, memCacheWidth: 800, errorWidget: (_, __, ___) => Container(height: 420, color: Colors.grey[900])) else Container(height: 420, color: Colors.grey[900]),
                      const Positioned(bottom: 10, right: 10, child: Icon(Icons.play_circle_fill, color: Colors.white70, size: 30)),
                      if (_isInitializing) const CircularProgressIndicator(color: Colors.white),
                    ]),
        ),
      ),
    );
  }
}
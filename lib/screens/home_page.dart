import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';
import '../global.dart';
import 'reel_page.dart';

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
                  cacheExtent: 500,
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    var data = docs[i].data() as Map<String, dynamic>;
                    String mediaUrl = (data['mediaUrl'] ?? data['videoUrl'] ?? '').toString();
                    String thumbUrl = (data['thumbnail'] ?? mediaUrl).toString();
                    bool isVideo = data['isVideo'] == true || mediaUrl.toLowerCase().contains(".mp4");
                    String title = (data['title'] ?? data['caption'] ?? '').toString();
                    String displayName = (data['username'] ?? 'User').toString();
                    if (displayName.contains('@')) displayName = 'User';
                    String photoUrl = (data['userPhoto'] ?? '').toString();
                    String songName = (data['songName'] ?? '').toString();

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
                          AutoPlayVideoCard(videoUrl: mediaUrl, thumbUrl: thumbUrl, docs: docs, index: i, docId: docs[i].id)
                        else
                          CachedNetworkImage(imageUrl: mediaUrl, width: double.infinity, height: 420, fit: BoxFit.cover, memCacheHeight: 800),
                        if (songName.isNotEmpty && songName != "No Song")
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            child: Row(children: [
                              const Icon(Icons.music_note, color: Colors.pink, size: 14),
                              const SizedBox(width: 5),
                              Expanded(child: Text(songName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12))),
                              const Icon(Icons.volume_off, color: Colors.white54, size: 14),
                              const SizedBox(width: 4),
                              const Text("Tap karke gaana suno", style: TextStyle(color: Colors.white54, fontSize: 11)),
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
  final List<QueryDocumentSnapshot> docs;
  final int index;
  const AutoPlayVideoCard({super.key, required this.videoUrl, required this.thumbUrl, required this.docs, required this.index, required this.docId});
  @override State<AutoPlayVideoCard> createState() => _AutoPlayVideoCardState();
}

class _AutoPlayVideoCardState extends State<AutoPlayVideoCard> {
  VideoPlayerController? _controller;
  bool _initialized = false;
  bool _isError = false;
  bool _isInitializing = false;
  bool _isVisible = false;

  @override
  void initState() {
    super.initState();
    pauseReelsNotifier.addListener(_handleGlobalPause);
    currentPlayingId.addListener(_handleCurrentChange);
  }

  // Dusra Video Screen me aaya to ye band ho jayega - yahi main fix hai
  void _handleCurrentChange() {
    if (!mounted || _controller == null || !_initialized) return;
    if (currentPlayingId.value != widget.docId) {
      if (_controller!.value.isPlaying) _controller!.pause();
    } else {
      if (!_controller!.value.isPlaying && _isVisible && !pauseReelsNotifier.value) _controller!.play();
    }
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
      await controller.setVolume(0);
      if (!mounted) { controller.dispose(); return; }
      _controller = controller;
      setState(() { _initialized = true; _isInitializing = false; });
      // Sirf tabhi Play karo jab ye abhi bhi Screen me hai aur ye hi Current hai
      if (_isVisible && currentPlayingId.value == widget.docId && !pauseReelsNotifier.value) {
        _controller?.play();
      }
    } catch (e) {
      _isInitializing = false;
      if (mounted) setState(() => _isError = true);
    }
  }

  void _handleGlobalPause() {
    if (!_initialized || _controller == null) return;
    if (pauseReelsNotifier.value) _controller!.pause();
    else if (_isVisible && currentPlayingId.value == widget.docId) _controller!.play();
  }

  void _onVisibilityChanged(VisibilityInfo info) {
    bool nowVisible = info.visibleFraction > 0.6; // 60% dikha to hi chalega
    if (nowVisible == _isVisible && nowVisible) return;
    _isVisible = nowVisible;
    if (nowVisible) {
      currentPlayingId.value = widget.docId; // Main ab Screen me hu, baaki sab band
      if (!_initialized && !_isError) {
        _initVideo();
      } else if (_initialized && !pauseReelsNotifier.value) {
        _controller?.play();
      }
    } else {
      if (currentPlayingId.value == widget.docId) currentPlayingId.value = null;
      _controller?.pause();
    }
  }

  @override
  void dispose() {
    if (currentPlayingId.value == widget.docId) currentPlayingId.value = null;
    pauseReelsNotifier.removeListener(_handleGlobalPause);
    currentPlayingId.removeListener(_handleCurrentChange);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return VisibilityDetector(
      key: Key(widget.docId),
      onVisibilityChanged: _onVisibilityChanged,
      child: InkWell(
        onTap: () {
          _controller?.pause();
          pauseReelsNotifier.value = true;
          currentPlayingId.value = null;
          Navigator.push(context, MaterialPageRoute(builder: (_) => ReelPage(myReels: widget.docs, initialIndex: widget.index))).then((_) {
            pauseReelsNotifier.value = false;
            // Wapas aaye to fir se check karo kaun Screen me hai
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
                  ? AspectRatio(aspectRatio: _controller!.value.aspectRatio, child: VideoPlayer(_controller!))
                  : Stack(alignment: Alignment.center, children: [
                      CachedNetworkImage(imageUrl: widget.thumbUrl, width: double.infinity, height: 420, fit: BoxFit.cover, memCacheHeight: 600, errorWidget: (_, __, ___) => Container(height: 420, color: Colors.grey[900])),
                      const Positioned(bottom: 10, right: 10, child: Icon(Icons.play_circle_fill, color: Colors.white70, size: 30)),
                      if (_isInitializing) const CircularProgressIndicator(color: Colors.white),
                    ]),
        ),
      ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_video_player/cached_video_player.dart';

class SmartVideoPlayer extends StatefulWidget {
  final String url;
  final String cacheKey;
  final String thumbnail;
  final bool isActive;   // ye reel screen pe hai ya nahi
  final bool muted;      // gaana laga ho to true
  const SmartVideoPlayer({
    super.key,
    required this.url,
    required this.cacheKey,
    this.thumbnail = '',
    this.isActive = true,
    this.muted = false,
  });

  @override
  State<SmartVideoPlayer> createState() => _SmartVideoPlayerState();
}

class _SmartVideoPlayerState extends State<SmartVideoPlayer> {
  CachedVideoPlayerController? _controller;
  bool _ready = false;
  bool _error = false;
  bool _userPaused = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ✅ Link badle to naya video load ho, purana band ho
  @override
  void didUpdateWidget(SmartVideoPlayer old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _controller?.dispose();
      _ready = false; _error = false; _userPaused = false;
      _load();
    } else if (old.isActive != widget.isActive) {
      _applyPlayState();
    }
    if (old.muted != widget.muted && _ready) {
      _controller?.setVolume(widget.muted ? 0 : 1);
    }
  }

  Future<void> _load() async {
    if (widget.url.isEmpty) { setState(() => _error = true); return; }
    var c = CachedVideoPlayerController.network(widget.url, cacheKey: widget.cacheKey);
    _controller = c;
    try {
      await c.initialize();
      if (!mounted || _controller != c) return;
      await c.setLooping(true);
      await c.setVolume(widget.muted ? 0 : 1);
      setState(() => _ready = true);
      _applyPlayState();
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  // ✅ Sirf screen wali reel chale, baki ruke
  void _applyPlayState() {
    if (!_ready || _controller == null) return;
    if (widget.isActive && !_userPaused) {
      _controller!.play();
    } else {
      _controller!.pause();
    }
  }

  @override
  void dispose() {
    _controller?.pause();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        if (!_ready) return;
        setState(() => _userPaused = _controller!.value.isPlaying);
        _applyPlayState();
      },
      child: Stack(fit: StackFit.expand, children: [
        // ✅ Video aane tak reel ki photo dikhe, kaala nahi
        if (widget.thumbnail.isNotEmpty)
          CachedNetworkImage(imageUrl: widget.thumbnail, fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(color: Colors.black))
        else
          Container(color: Colors.black),

        // ✅ Video pura dabba bhare, patli patti nahi
        if (_ready && _controller != null)
          ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: _controller!.value.size.width,
                height: _controller!.value.size.height,
                child: CachedVideoPlayer(_controller!),
              ),
            ),
          ),

        if (_error)
          const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.error_outline, color: Colors.white54, size: 40),
            SizedBox(height: 8),
            Text('Video load nahi hua', style: TextStyle(color: Colors.white54)),
          ]))
        else if (!_ready)
          const Center(child: CircularProgressIndicator(color: Colors.white54)),

        if (_ready && _userPaused)
          const Center(child: Icon(Icons.play_arrow, color: Colors.white70, size: 70)),
      ]),
    );
  }
}
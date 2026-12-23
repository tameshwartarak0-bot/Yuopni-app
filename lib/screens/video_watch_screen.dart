import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import '../global.dart'; // ✅ DATA SAVER - smartOptUrl sab yahi se

class VideoWatchScreen extends StatefulWidget {
  final String videoUrl, title, description;
  const VideoWatchScreen({required this.videoUrl, required this.title, required this.description, super.key});
  @override
  State<VideoWatchScreen> createState() => _VideoWatchScreenState();
}

class _VideoWatchScreenState extends State<VideoWatchScreen> {
  VideoPlayerController? _vpc;
  ChewieController? _chewie;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    try {
      // ✅ YAHI MAIN CHANGE - Video ab Data Saver Quality me chalega
      String finalUrl = await smartOptUrl(widget.videoUrl);
      if (finalUrl.isEmpty) {
        if (mounted) setState(() => _hasError = true);
        return;
      }
      _vpc = VideoPlayerController.networkUrl(Uri.parse(finalUrl));
      await _vpc!.initialize();
      if (!mounted) return;
      _chewie = ChewieController(
        videoPlayerController: _vpc!,
        autoPlay: true,
        looping: false,
        allowFullScreen: true,
        allowMuting: false,
        allowPlaybackSpeedChanging: true,
        materialProgressColors: ChewieProgressColors(playedColor: Colors.red, handleColor: Colors.red, backgroundColor: Colors.white24, bufferedColor: Colors.white38),
      );
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  // ✅ Back aate hi Video band - Background me nahi chalega
  @override
  void dispose() {
    _vpc?.pause();
    _chewie?.pause();
    _chewie?.dispose();
    _vpc?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text("Yuopni Player")),
      body: Column(children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: _hasError
              ? const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.broken_image, color: Colors.white54, size: 40), SizedBox(height: 8), Text("Video nahi chal raha", style: TextStyle(color: Colors.white54))]))
              : _chewie == null
                  ? const Center(child: CircularProgressIndicator(color: Colors.red))
                  : Chewie(controller: _chewie!),
        ),
        Expanded(child: ListView(padding: const EdgeInsets.all(12), children: [
          Text(widget.title, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(widget.description, style: const TextStyle(color: Colors.white70)),
        ])),
      ]),
    );
  }
}
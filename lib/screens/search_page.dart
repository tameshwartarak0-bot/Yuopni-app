import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';
import 'user_profile_view_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _searchCtrl = TextEditingController();
  String query = "";

  Widget _buildThumb(Map<String, dynamic> data) {
    String thumb = (data['thumbnail'] ?? '').toString();
    String media = (data['mediaUrl'] ?? data['videoUrl'] ?? '').toString();
    bool isVideo = data['isVideo'] == true || media.contains('.mp4') || media.contains('video');
    String display = thumb.isNotEmpty ? thumb : media;
    if (display.isEmpty) display = media;
    if (thumb.isEmpty && isVideo && media.contains('cloudinary')) {
      display = media.replaceAll('.mp4', '.jpg').replaceFirst('/video/upload/', '/video/upload/so_0,w_400,h_700,c_fill/');
    }
    String songName = (data['songName'] ?? '').toString();
    String songUrl = (data['songUrl'] ?? '').toString();
    bool hasSong = songName.isNotEmpty && songName != "No Song" && songUrl.isNotEmpty;
    return Stack(fit: StackFit.expand, children: [
      display.isNotEmpty ? CachedNetworkImage(imageUrl: display, fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(color: Colors.black)) : Container(color: Colors.black),
      if (isVideo) const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 36)),
      if (isVideo) Positioned(bottom: 4, left: 4, child: Row(children: [const Icon(Icons.visibility, color: Colors.white, size: 12), const SizedBox(width: 2), Text("${data['views'] ?? 0}", style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))])),
      // Gaana hai to upar music icon - Instagram jaisa
      if (hasSong) Positioned(top: 4, right: 4, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.music_note, color: Colors.white, size: 14))),
    ]);
  }

  void _openVideo(Map<String, dynamic> data) {
    String videoUrl = (data['mediaUrl'] ?? data['videoUrl'] ?? "").toString();
    if (videoUrl.isEmpty) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => VideoPlayPage(
      videoUrl: videoUrl,
      songUrl: (data['songUrl'] ?? '').toString(),
      songName: (data['songName'] ?? '').toString(),
      caption: (data['title'] ?? data['caption'] ?? data['description'] ?? '').toString(),
      username: (data['username'] ?? 'User').toString(),
    )));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
        title: TextField(
          controller: _searchCtrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(hintText: "Search You", hintStyle: TextStyle(color: Colors.white54), border: InputBorder.none),
          onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
        ),
      ),
      body: query.isEmpty
          ? const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.search, size: 70, color: Colors.white24), SizedBox(height: 10), Text("Search You", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20)), Text("Search ID, Post, Reel", style: TextStyle(color: Colors.white54))]))
          : StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('posts').snapshots(),
              builder: (c, postSnap) {
                return StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance.collection('users').snapshots(),
                  builder: (c2, userSnap) {
                    if (!postSnap.hasData || !userSnap.hasData) return const Center(child: CircularProgressIndicator());
                    var users = userSnap.data!.docs.where((d) {
                      var data = d.data() as Map<String, dynamic>;
                      String name = (data['username'] ?? data['name'] ?? "").toString().toLowerCase();
                      if (d.id == FirebaseAuth.instance.currentUser?.uid) return false;
                      return name.contains(query);
                    }).toList();
                    var posts = postSnap.data!.docs.where((d) {
                      var data = d.data() as Map<String, dynamic>;
                      String title = (data['title'] ?? data['title_lower'] ?? data['description'] ?? "").toString().toLowerCase();
                      String uname = (data['username'] ?? "").toString().toLowerCase();
                      String song = (data['songName'] ?? "").toString().toLowerCase();
                      // Gaane ke naam se bhi search hoga
                      return title.contains(query) || uname.contains(query) || song.contains(query);
                    }).toList();
                    if (users.isEmpty && posts.isEmpty) return Center(child: Text("No result for '$query'", style: const TextStyle(color: Colors.white54)));
                    return ListView(children: [
                      if (users.isNotEmpty) ...[
                        const Padding(padding: EdgeInsets.all(10), child: Text("Users", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                        ...users.map((u) {
                          var data = u.data() as Map<String, dynamic>;
                          String name = data['username'] ?? data['name'] ?? "User";
                          String photo = data['photoUrl'] ?? data['photo'] ?? "";
                          return ListTile(leading: CircleAvatar(backgroundImage: photo.isNotEmpty ? NetworkImage(photo) : null, backgroundColor: Colors.grey[800]), title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => UserProfileViewPage(userId: u.id))));
                        }),
                        const Divider(color: Colors.white12),
                      ],
                      if (posts.isNotEmpty) ...[
                        const Padding(padding: EdgeInsets.all(10), child: Text("Posts & Reels", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                        GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 2, mainAxisSpacing: 2), itemCount: posts.length, itemBuilder: (_, i) {
                          var d = posts[i].data() as Map<String, dynamic>;
                          String videoUrl = (d['mediaUrl'] ?? d['videoUrl'] ?? "").toString();
                          bool isVideo = d['isVideo'] == true || videoUrl.contains('.mp4');
                          return GestureDetector(onTap: () { if (isVideo && videoUrl.isNotEmpty) _openVideo(d); }, child: _buildThumb(d));
                        }),
                      ],
                    ]);
                  },
                );
              },
            ),
    );
  }
}

// Search se khula Video + Gaana - Instagram jaisa
class VideoPlayPage extends StatefulWidget {
  final String videoUrl;
  final String songUrl;
  final String songName;
  final String caption;
  final String username;
  const VideoPlayPage({super.key, required this.videoUrl, this.songUrl = "", this.songName = "", this.caption = "", this.username = ""});
  @override State<VideoPlayPage> createState() => _VideoPlayPageState();
}

class _VideoPlayPageState extends State<VideoPlayPage> {
  late VideoPlayerController _ctrl;
  final AudioPlayer _songPlayer = AudioPlayer();
  bool _init = false;

  @override void initState() {
    super.initState();
    _ctrl = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => _init = true);
        _ctrl.setLooping(true);
        _playWithSong();
      });
  }

  Future<void> _playWithSong() async {
    try {
      if (widget.songUrl.isNotEmpty) {
        await _ctrl.setVolume(0);
        await _songPlayer.setUrl(widget.songUrl);
        await _songPlayer.setLoopMode(LoopMode.one);
        await _ctrl.play();
        await _songPlayer.play();
      } else {
        await _ctrl.setVolume(1);
        await _ctrl.play();
      }
    } catch (_) {
      await _ctrl.play();
    }
  }

  Future<void> _togglePlay() async {
    if (_ctrl.value.isPlaying) {
      await _ctrl.pause();
      await _songPlayer.pause();
    } else {
      await _ctrl.play();
      if (widget.songUrl.isNotEmpty) await _songPlayer.play();
    }
    if (mounted) setState(() {});
  }

  @override void dispose() { _ctrl.dispose(); _songPlayer.dispose(); super.dispose(); }

  @override Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white), title: Text(widget.username, style: const TextStyle(color: Colors.white, fontSize: 16))),
      body: Column(children: [
        Expanded(
          child: GestureDetector(
            onTap: _togglePlay,
            child: Center(child: _init ? AspectRatio(aspectRatio: _ctrl.value.aspectRatio, child: VideoPlayer(_ctrl)) : const CircularProgressIndicator(color: Colors.white)),
          ),
        ),
        if (widget.caption.isNotEmpty)
          Padding(padding: const EdgeInsets.all(12), child: Text(widget.caption, style: const TextStyle(color: Colors.white), maxLines: 2)),
        if (widget.songName.isNotEmpty && widget.songName != "No Song")
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 12, bottom: 20),
            child: Row(children: [
              const Icon(Icons.music_note, color: Colors.pink, size: 16),
              const SizedBox(width: 6),
              Expanded(child: Text(widget.songName, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold))),
            ]),
          ),
      ]),
    );
  }
}
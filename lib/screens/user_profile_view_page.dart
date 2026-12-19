import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';

class UserProfileViewPage extends StatefulWidget {
  final String userId;
  const UserProfileViewPage({super.key, required this.userId});
  @override State<UserProfileViewPage> createState() => _UserProfileViewPageState();
}

class _UserProfileViewPageState extends State<UserProfileViewPage> {
  Map<String, dynamic>? userData;
  bool isFriend = false;
  bool isLoading = true;
  int friendsCount = 0;
  int postsCount = 0;
  List<QueryDocumentSnapshot> userPostsDocs = [];
  String errorMsg = "";

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      var myUid = FirebaseAuth.instance.currentUser?.uid ?? "";

      // Sab ek saath - kisi ka wait nahi, isliye turant khulega
      var results = await Future.wait([
        FirebaseFirestore.instance.collection('users').doc(widget.userId).get(),
        FirebaseFirestore.instance.collection('follows').doc("${myUid}_${widget.userId}").get(),
        FirebaseFirestore.instance.collection('follows').where('follower_uid', isEqualTo: widget.userId).get(),
        FirebaseFirestore.instance.collection('posts').where('uid', isEqualTo: widget.userId).get(),
      ]);

      var userSnap = results[0] as DocumentSnapshot;
      var followDoc = results[1] as DocumentSnapshot;
      var friendsSnap = results[2] as QuerySnapshot;
      var postsSnap = results[3] as QuerySnapshot;

      userData = userSnap.data() as Map<String, dynamic>?;
      isFriend = followDoc.exists;
      friendsCount = friendsSnap.docs.length;
      userPostsDocs = postsSnap.docs;
      postsCount = postsSnap.docs.length;
    } catch (e) {
      errorMsg = e.toString();
      print("Profile load error: $e");
    } finally {
      if (mounted) setState(() { isLoading = false; });
    }
  }

  // Add Friend / Unfriend - Firestore se
  Future<void> _toggleFriend() async {
    try {
      var myUid = FirebaseAuth.instance.currentUser!.uid;
      var docRef = FirebaseFirestore.instance.collection('follows').doc("${myUid}_${widget.userId}");
      if (isFriend) {
        await docRef.delete();
        setState(() { isFriend = false; friendsCount--; });
      } else {
        await docRef.set({
          'follower_uid': myUid,
          'following_uid': widget.userId,
          'createdAt': FieldValue.serverTimestamp(),
        });
        setState(() { isFriend = true; friendsCount++; });
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  void _showFriendsBottom() async {
    try {
      var friendsSnap = await FirebaseFirestore.instance.collection('follows').where('follower_uid', isEqualTo: widget.userId).get();
      if (!mounted) return;
      showModalBottomSheet(context: context, backgroundColor: Colors.white, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (_) {
        if (friendsSnap.docs.isEmpty) return const SizedBox(height: 200, child: Center(child: Text("No Friends Yet")));
        return SizedBox(height: 400, child: Column(children: [
          const SizedBox(height: 10),
          Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
          const SizedBox(height: 10),
          Text("Friends ($friendsCount)", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          Expanded(child: ListView.builder(itemCount: friendsSnap.docs.length, itemBuilder: (_, i) {
            var f = friendsSnap.docs[i].data() as Map<String, dynamic>;
            String fid = (f['following_uid'] ?? "").toString();
            return FutureBuilder<DocumentSnapshot>(
              future: FirebaseFirestore.instance.collection('users').doc(fid).get(),
              builder: (_, uSnap) {
                String name = "Yuopni User";
                String photo = "";
                if (uSnap.hasData && uSnap.data!.exists) {
                  var u = uSnap.data!.data() as Map<String, dynamic>;
                  name = (u['username'] ?? u['name'] ?? "Yuopni User").toString();
                  photo = (u['photoUrl'] ?? u['photo'] ?? "").toString();
                }
                return ListTile(
                  leading: photo.isNotEmpty ? CircleAvatar(backgroundImage: NetworkImage(photo)) : const CircleAvatar(child: Icon(Icons.person)),
                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(fid.length > 6 ? fid.substring(0, 6) : fid),
                );
              },
            );
          })),
        ]));
      });
    } catch (_) {}
  }

  void _openVideo(Map<String, dynamic> data) {
    String url = (data['mediaUrl'] ?? data['videoUrl'] ?? "").toString();
    if (url.isEmpty) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => VideoPlayPage(
      videoUrl: url,
      songUrl: (data['songUrl'] ?? "").toString(),
      songName: (data['songName'] ?? "").toString(),
      caption: (data['title'] ?? data['caption'] ?? "").toString(),
    )));
  }

  Widget _buildPostItem(QueryDocumentSnapshot doc) {
    var data = doc.data() as Map<String, dynamic>;
    String thumb = (data['thumbnail'] ?? '').toString();
    String media = (data['mediaUrl'] ?? data['videoUrl'] ?? '').toString();
    String displayUrl = thumb.isNotEmpty ? thumb : media;
    if (thumb.isEmpty && media.contains('cloudinary')) {
      displayUrl = media.replaceAll(".mp4", ".jpg").replaceFirst("/video/upload/", "/video/upload/so_0,w_400,h_700,c_fill/");
    }
    bool isVideo = data['isVideo'] == true || media.contains('.mp4');
    String songName = (data['songName'] ?? "").toString();
    String songUrl = (data['songUrl'] ?? "").toString();
    bool hasSong = songName.isNotEmpty && songName != "No Song" && songUrl.isNotEmpty;
    return GestureDetector(
      onTap: () { if (isVideo) _openVideo(data); },
      child: Stack(fit: StackFit.expand, children: [
        displayUrl.isNotEmpty ? CachedNetworkImage(imageUrl: displayUrl, fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(color: Colors.black)) : Container(color: Colors.black),
        if (isVideo) const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 28)),
        if (hasSong) Positioned(top: 4, right: 4, child: Container(padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.music_note, color: Colors.white, size: 12))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const Scaffold(backgroundColor: Colors.white, body: Center(child: CircularProgressIndicator()));

    if (userData == null) {
      return Scaffold(backgroundColor: Colors.white, appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white)), body: Center(child: Text("User not found\nID: ${widget.userId}\n$errorMsg", textAlign: TextAlign.center)));
    }

    String name = userData?['username'] ?? userData?['name'] ?? "User";
    String photo = userData?['photoUrl'] ?? userData?['photo'] ?? "";

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.black, title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), iconTheme: const IconThemeData(color: Colors.white)),
      body: Column(children: [
        const SizedBox(height: 20),
        CircleAvatar(radius: 50, backgroundImage: photo.isNotEmpty ? NetworkImage(photo) : null, backgroundColor: Colors.orange),
        const SizedBox(height: 12),
        Text(name, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: Colors.black)),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Column(children: [Text("$postsCount", style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Colors.black)), const Text("Posts", style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w600))]),
          const SizedBox(width: 30),
          GestureDetector(onTap: _showFriendsBottom, child: Column(children: [Text("$friendsCount", style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Colors.black)), const Text("Friends", style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w600))])),
        ]),
        const SizedBox(height: 18),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          ElevatedButton.icon(onPressed: _toggleFriend, icon: Icon(isFriend ? Icons.check : Icons.person_add, size: 18), label: Text(isFriend ? "Friends" : "Add Friend"), style: ElevatedButton.styleFrom(backgroundColor: isFriend ? Colors.grey[300] : Colors.black, foregroundColor: isFriend ? Colors.black : Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)))),
        ]),
        const SizedBox(height: 15),
        const Divider(height: 1),
        Expanded(child: userPostsDocs.isEmpty ? const Center(child: Text("No Posts Yet", style: TextStyle(color: Colors.grey))) : GridView.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 1, mainAxisSpacing: 1), itemCount: userPostsDocs.length, itemBuilder: (_, i) => _buildPostItem(userPostsDocs[i]))),
      ]),
    );
  }
}

// Video + Gaana - Instagram jaisa
class VideoPlayPage extends StatefulWidget {
  final String videoUrl;
  final String songUrl;
  final String songName;
  final String caption;
  const VideoPlayPage({super.key, required this.videoUrl, this.songUrl = "", this.songName = "", this.caption = ""});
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
      appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white)),
      body: Column(children: [
        Expanded(child: GestureDetector(onTap: _togglePlay, child: Center(child: _init ? AspectRatio(aspectRatio: _ctrl.value.aspectRatio, child: VideoPlayer(_ctrl)) : const CircularProgressIndicator(color: Colors.white)))),
        if (widget.caption.isNotEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(widget.caption, style: const TextStyle(color: Colors.white), maxLines: 2)),
        if (widget.songName.isNotEmpty && widget.songName != "No Song")
          Padding(padding: const EdgeInsets.only(left: 12, right: 12, bottom: 20), child: Row(children: [const Icon(Icons.music_note, color: Colors.pink, size: 16), const SizedBox(width: 6), Expanded(child: Text(widget.songName, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)))])),
      ]),
    );
  }
}
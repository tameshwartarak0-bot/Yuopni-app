import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';
import '../global.dart';
import 'reel_page.dart';
import 'login_page.dart';

String optUrl(String u, {bool isVideo = false}) {
  if (!u.contains('res.cloudinary.com') || u.contains('q_auto')) return u;
  if (isVideo) return u.replaceFirst('/upload/', '/upload/q_auto,f_auto,w_720,c_limit/');
  return u.replaceFirst('/upload/', '/upload/q_auto,f_auto,w_800,c_limit/');
}

// ✅ NOTIFICATION FUNCTION - Yahi sab jagah se chalega
Future<void> sendNotification({required String toUserId, required String type, required String postId, String text = ""}) async {
  var me = FirebaseAuth.instance.currentUser;
  if (me == null) return;
  if (me.uid == toUserId) return; // Khud ko Notification nahi
  if (toUserId.isEmpty) return;
  try {
    var myDoc = await FirebaseFirestore.instance.collection('users').doc(me.uid).get();
    String myName = myDoc.data()?['username'] ?? 'User';
    String myPhoto = myDoc.data()?['photoUrl'] ?? '';
    String msg = "";
    if (type == 'like') msg = "$myName ne teri Post ko Like kiya ❤️";
    if (type == 'comment') msg = "$myName ne Comment kiya: $text";
    if (type == 'share') msg = "$myName ne teri Post Share ki 🔥";
    if (type == 'follow') msg = "$myName ne tujhe Follow kiya";
    await FirebaseFirestore.instance.collection('notifications').add({
      'toUserId': toUserId,
      'fromUserId': me.uid,
      'fromName': myName,
      'fromPhoto': myPhoto,
      'type': type,
      'postId': postId,
      'message': msg,
      'text': text,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  } catch (_) {}
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F0F),
      body: Column(children: [
        ValueListenableBuilder<bool>(
          valueListenable: isUploadingGlobal,
          builder: (_, up, __) {
            if (!up) return const SizedBox.shrink();
            return ValueListenableBuilder<double>(
              valueListenable: globalUploadProgress,
              builder: (_, p, __) => Container(
                color: Colors.green.withOpacity(0.15),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(children: [
                  const Icon(Icons.cloud_upload, color: Colors.green, size: 16),
                  const SizedBox(width: 8),
                  Expanded(child: Text("${p.toStringAsFixed(0)}% Upload ho raha hai...", style: const TextStyle(color: Colors.green, fontSize: 12, fontWeight: FontWeight.bold))),
                  Text("${p.toStringAsFixed(0)}%", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ]),
              ),
            );
          },
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('posts').orderBy('createdAt', descending: true).limit(20).snapshots(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.white));
              if (!snap.hasData || snap.data!.docs.isEmpty) return const Center(child: Text("Abhi koi Post nahi", style: TextStyle(color: Colors.white)));
              var docs = snap.data!.docs;
              return ListView.builder(
                padding: const EdgeInsets.only(top: 8, bottom: 20),
                itemCount: docs.length,
                itemBuilder: (_, i) {
                  var data = docs[i].data() as Map<String, dynamic>;
                  return FacebookPostCard(docId: docs[i].id, data: data, docs: docs, index: i);
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

class FacebookPostCard extends StatefulWidget {
  final String docId; final Map<String, dynamic> data; final List<QueryDocumentSnapshot> docs; final int index;
  const FacebookPostCard({super.key, required this.docId, required this.data, required this.docs, required this.index});
  @override State<FacebookPostCard> createState() => _FacebookPostCardState();
}

class _FacebookPostCardState extends State<FacebookPostCard> {
  VideoPlayerController? _vc; final AudioPlayer _song = AudioPlayer();
  bool _isPlaying = false, _init = false, _loading = false, _liked = false;
  int _likes = 0; String _curSong = "";
  bool _showComments = false;

  String get _vUrl => optUrl((widget.data['videoUrl'] ?? widget.data['mediaUrl'] ?? '').toString().trim(), isVideo: true);
  String get _mUrl => optUrl((widget.data['mediaUrl'] ?? widget.data['videoUrl'] ?? '').toString().trim(), isVideo: false);
  String get _thumb => optUrl((widget.data['thumbnail'] ?? widget.data['imageUrl'] ?? widget.data['mediaUrl'] ?? '').toString().trim(), isVideo: false);
  String get _sUrl => (widget.data['songUrl'] ?? '').toString().trim();
  String get _ownerId => (widget.data['userId'] ?? widget.data['uid'] ?? '').toString();
  bool get _isVideo {
    bool v = widget.data['isVideo'] == true;
    if (!v && _vUrl.toLowerCase().contains('.mp4')) v = true;
    return v;
  }

  @override void initState() {
    super.initState();
    _likes = (widget.data['likes'] as List?)?.length ?? 0;
    var uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) _liked = (widget.data['likes'] as List?)?.contains(uid) ?? false;
    _song.setLoopMode(LoopMode.one);
  }

  @override void dispose() { _vc?.dispose(); _song.dispose(); super.dispose(); }

  bool _login() {
    if (FirebaseAuth.instance.currentUser == null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginPage()));
      return false;
    }
    return true;
  }

  Future<void> _toggleVideo() async {
    if (!_isVideo) return;
    if (_vc == null) {
      if (_loading) return;
      setState(() => _loading = true);
      try {
        _vc = VideoPlayerController.networkUrl(Uri.parse(_vUrl));
        await _vc!.initialize(); await _vc!.setLooping(true);
        setState(() { _init = true; _loading = false; });
      } catch (_) { setState(() => _loading = false); return; }
    }
    if (_vc!.value.isPlaying) {
      await _vc!.pause(); await _song.pause();
      setState(() => _isPlaying = false);
    } else {
      if (_sUrl.isNotEmpty) {
        await _vc!.setVolume(0);
        if (_curSong != _sUrl) { _curSong = _sUrl; await _song.stop(); await _song.setUrl(_sUrl); }
        await _vc!.play(); await _song.play();
      } else {
        await _vc!.setVolume(1.0); await _vc!.play();
      }
      setState(() => _isPlaying = true);
    }
  }

  // ✅ LIKE + NOTIFICATION - Like karte hi Owner ko jayega
  void _like() {
    if (!_login()) return;
    var uid = FirebaseAuth.instance.currentUser!.uid;
    setState(() { _liked = !_liked; _likes += _liked ? 1 : -1; });
    var ref = FirebaseFirestore.instance.collection('posts').doc(widget.docId);
    _liked ? ref.update({'likes': FieldValue.arrayUnion([uid])}) : ref.update({'likes': FieldValue.arrayRemove([uid])});
    if (_liked) sendNotification(toUserId: _ownerId, type: 'like', postId: widget.docId);
  }

  // ✅ SHARE + NOTIFICATION - Share karte hi Owner ko jayega
  void _openReel() {
    _vc?.pause(); _song.pause();
    sendNotification(toUserId: _ownerId, type: 'share', postId: widget.docId);
    pauseHomeNotifier.value = true; pauseReelsNotifier.value = false;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ReelPage(myReels: widget.docs, initialIndex: widget.index))).then((_) {
      pauseReelsNotifier.value = true; pauseHomeNotifier.value = false;
    });
  }

  @override Widget build(BuildContext context) {
    String title = (widget.data['title'] ?? widget.data['caption'] ?? '').toString();
    String name = (widget.data['username'] ?? 'User').toString();
    if (name.contains('@')) name = 'User';
    String photo = (widget.data['userPhoto'] ?? '').toString();
    String songName = (widget.data['songName'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      color: const Color(0xFF1A1A1A),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ListTile(
          leading: CircleAvatar(backgroundColor: Colors.grey[800], backgroundImage: photo.startsWith('http') ? NetworkImage(photo) : null, child: photo.isEmpty ? const Icon(Icons.person, color: Colors.white) : null),
          title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
          subtitle: Text(songName.isNotEmpty && songName != "No Song" ? "🎵 $songName" : "Yuopni • Public", style: const TextStyle(color: Colors.white54, fontSize: 12)),
          trailing: const Icon(Icons.more_horiz, color: Colors.white54),
        ),
        if (title.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 14))),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: _isVideo ? _toggleVideo : null,
          onDoubleTap: _like,
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 420),
            color: Colors.black,
            child: _isVideo
              ? Stack(alignment: Alignment.center, children: [
                  if (_init && _vc != null)
                    AspectRatio(aspectRatio: _vc!.value.aspectRatio, child: VideoPlayer(_vc!))
                  else if (_thumb.isNotEmpty && !_thumb.toLowerCase().contains('.mp4'))
                    CachedNetworkImage(imageUrl: _thumb, width: double.infinity, height: 380, fit: BoxFit.cover, memCacheHeight: 600, memCacheWidth: 800)
                  else
                    Container(height: 380, color: Colors.grey[900], child: const Icon(Icons.play_circle_fill, color: Colors.white54, size: 60)),
                  if (_loading) const CircularProgressIndicator(color: Colors.white),
                  if (!_isPlaying && !_loading)
                    Container(decoration: const BoxDecoration(color: Colors.black38, shape: BoxShape.circle), padding: const EdgeInsets.all(10), child: const Icon(Icons.play_arrow, color: Colors.white, size: 40)),
                  if (_isPlaying) const Positioned(top: 10, right: 10, child: Icon(Icons.volume_up, color: Colors.white, size: 20)),
                ])
              : CachedNetworkImage(imageUrl: _mUrl, width: double.infinity, fit: BoxFit.cover, memCacheHeight: 800, memCacheWidth: 800),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(children: [
            const CircleAvatar(radius: 10, backgroundColor: Colors.blue, child: Icon(Icons.thumb_up, color: Colors.white, size: 12)),
            const SizedBox(width: 6),
            Text("$_likes likes", style: const TextStyle(color: Colors.white70, fontSize: 13)),
            const Spacer(),
            GestureDetector(onTap: () => setState(() => _showComments = !_showComments), child: const Text("Comments", style: TextStyle(color: Colors.white70, fontSize: 13))),
          ]),
        ),
        const Divider(height: 1, color: Colors.white12),
        Row(children: [
          Expanded(child: TextButton.icon(onPressed: _like, icon: Icon(_liked ? Icons.thumb_up : Icons.thumb_up_outlined, color: _liked ? Colors.blue : Colors.white70, size: 20), label: Text("Like", style: TextStyle(color: _liked ? Colors.blue : Colors.white70, fontWeight: FontWeight.bold)))),
          Expanded(child: TextButton.icon(onPressed: () => setState(() => _showComments = !_showComments), icon: const Icon(Icons.comment_outlined, color: Colors.white70, size: 20), label: const Text("Comment", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)))),
          Expanded(child: TextButton.icon(onPressed: _openReel, icon: const Icon(Icons.share_outlined, color: Colors.white70, size: 20), label: const Text("Share", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)))),
        ]),
        if (_showComments) _CommentBox(postId: widget.docId, ownerId: _ownerId),
      ]),
    );
  }
}

class _CommentBox extends StatelessWidget {
  final String postId; final String ownerId;
  const _CommentBox({required this.postId, required this.ownerId});
  @override Widget build(BuildContext context) {
    TextEditingController c = TextEditingController();
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Colors.white12))),
      child: Column(children: [
        SizedBox(
          height: 150,
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('posts').doc(postId).collection('comments').orderBy('createdAt', descending: true).snapshots(),
            builder: (_, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Colors.white));
              if (snap.data!.docs.isEmpty) return const Center(child: Text("Abhi koi comment nahi", style: TextStyle(color: Colors.white54, fontSize: 12)));
              return ListView(children: snap.data!.docs.map((d) {
                var m = d.data() as Map<String, dynamic>;
                return ListTile(dense: true, leading: const CircleAvatar(radius: 14, child: Icon(Icons.person, size: 14)), title: Text(m['username'] ?? 'User', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)), subtitle: Text(m['text'] ?? '', style: const TextStyle(color: Colors.white70, fontSize: 13)));
              }).toList());
            },
          ),
        ),
        Row(children: [
          Expanded(child: TextField(controller: c, style: const TextStyle(color: Colors.white), decoration: InputDecoration(hintText: "Comment likho...", hintStyle: const TextStyle(color: Colors.white54), filled: true, fillColor: Colors.white10, border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8)))),
          IconButton(icon: const Icon(Icons.send, color: Colors.blue), onPressed: () async {
            if (c.text.trim().isEmpty) return;
            var u = FirebaseAuth.instance.currentUser;
            if (u == null) { Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginPage())); return; }
            var doc = await FirebaseFirestore.instance.collection('users').doc(u.uid).get();
            String name = doc.data()?['username'] ?? 'User';
            String txt = c.text.trim();
            await FirebaseFirestore.instance.collection('posts').doc(postId).collection('comments').add({'text': txt, 'username': name, 'createdAt': FieldValue.serverTimestamp()});
            // ✅ COMMENT + NOTIFICATION - Comment karte hi Owner ko jayega
            sendNotification(toUserId: ownerId, type: 'comment', postId: postId, text: txt);
            c.clear();
          }),
        ]),
      ]),
    );
  }
}
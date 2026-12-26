import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../global.dart';
import 'login_page.dart';

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is double) return v.toInt();
  return int.tryParse(v.toString()) ?? 0;
}

String fmtCount(int n) {
  if (n >= 1000000) return "${(n / 1000000).toStringAsFixed(1)}M";
  if (n >= 1000) return "${(n / 1000).toStringAsFixed(1)}K";
  return "$n";
}

class ReelPage extends StatefulWidget {
  final int initialIndex; final List<DocumentSnapshot>? myReels;
  const ReelPage({super.key, this.initialIndex = 0, this.myReels});
  @override State<ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends State<ReelPage> {
  late PageController _pc; int _cur = 0;
  @override void initState() { super.initState(); _cur = widget.initialIndex; _pc = PageController(initialPage: widget.initialIndex); }
  @override void dispose() { _pc.dispose(); super.dispose(); }

  List<DocumentSnapshot> _onlyVideos(List<DocumentSnapshot> docs) {
    Map<String, DocumentSnapshot> m = {};
    for (var doc in docs) {
      var d = doc.data() as Map<String, dynamic>?; if (d == null) continue;
      bool isV = d['isVideo'] == true; String t = (d['type'] ?? "").toString();
      if (!isV && t == 'post') continue;
      if (!isV && t.isNotEmpty && t != 'reel' && t != 'video') continue;
      String url = (d['videoUrl'] ?? d['mediaUrl'] ?? '').toString().trim();
      if (url.isEmpty || !url.startsWith('http')) continue;
      String low = url.toLowerCase();
      if (low.contains('/image/upload/')) continue;
      m.putIfAbsent(url, () => doc);
    }
    return m.values.toList();
  }

  @override Widget build(BuildContext context) {
    if (widget.myReels != null && widget.myReels!.isNotEmpty) {
      var f = _onlyVideos(widget.myReels!);
      return Scaffold(backgroundColor: Colors.black, body: PageView.builder(scrollDirection: Axis.vertical, controller: _pc, onPageChanged: (i) => setState(() => _cur = i), itemCount: f.length, itemBuilder: (_, i) => ReelItem(key: ValueKey(f[i].id), docId: f[i].id, data: f[i].data() as Map<String, dynamic>, showBack: true, isActive: i == _cur)));
    }
    return Scaffold(backgroundColor: Colors.black, body: StreamBuilder<QuerySnapshot>(stream: FirebaseFirestore.instance.collection('posts').orderBy('createdAt', descending: true).limit(20).snapshots(), builder: (_, snap) {
      if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Colors.white));
      var f = _onlyVideos(snap.data!.docs);
      if (f.isEmpty) return const Center(child: Text("No reels", style: TextStyle(color: Colors.white)));
      return PageView.builder(scrollDirection: Axis.vertical, controller: _pc, onPageChanged: (i) => setState(() => _cur = i), itemCount: f.length, itemBuilder: (_, i) => ReelItem(key: ValueKey(f[i].id), docId: f[i].id, data: f[i].data() as Map<String, dynamic>, showBack: false, isActive: i == _cur));
    }));
  }
}

class ReelItem extends StatefulWidget {
  final String docId; final Map<String, dynamic> data; final bool showBack; final bool isActive;
  const ReelItem({super.key, required this.docId, required this.data, this.showBack = false, this.isActive = true});
  @override State<ReelItem> createState() => _ReelItemState();
}

class _ReelItemState extends State<ReelItem> with AutomaticKeepAliveClientMixin {
  // Purani reel peeche zinda mat rakho, net aur memory khaati hai
  @override bool get wantKeepAlive => false;
  VideoPlayerController? _vc; final AudioPlayer _song = AudioPlayer();
  bool _init = false, _err = false, _liked = false, _popup = false;
  bool _starting = false, _wantPlay = false;
  bool _pausedForSong = false; // song atka hai isliye video roka hai
  int _likes = 0; String _curSong = "";
  bool _viewCounted = false;
  Timer? _syncTimer;
  StreamSubscription<PlayerState>? _songSub;
  Duration _lastPos = Duration.zero;

  String get _sUrl => (widget.data['songUrl'] ?? '').toString().trim();
  bool get _hasSong => _sUrl.isNotEmpty;
  String get _rawUrl => (widget.data['videoUrl'] ?? widget.data['mediaUrl'] ?? '').toString().trim();
  String get _ownerId => (widget.data['userId'] ?? widget.data['uid'] ?? '').toString();
  int get _views => _toInt(widget.data['views']);

  @override void initState() {
    super.initState();
    _likes = (widget.data['likes'] as List?)?.length ?? 0;
    var uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) _liked = (widget.data['likes'] as List?)?.contains(uid) ?? false;
    _song.setLoopMode(LoopMode.one);
    _songSub = _song.playerStateStream.listen(_onSong);
    if (widget.isActive) _initVideo();
    pauseReelsNotifier.addListener(_onGlobal);
  }

  Future<void> _initVideo() async {
    if (_rawUrl.isEmpty || _init || _err || _vc != null) return;
    try {
      String finalUrl = await smartOptUrl(_rawUrl, hasSong: _hasSong);
      _vc = VideoPlayerController.networkUrl(Uri.parse(finalUrl));
      _vc!.addListener(_onVideo);
      await _vc!.initialize(); await _vc!.setLooping(true);
      await _vc!.setVolume(_hasSong ? 0 : 1.0);
      if (_hasSong && _curSong != _sUrl) {
        _curSong = _sUrl;
        try { await _song.setUrl(_sUrl); } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _init = true);
      if (widget.isActive) _play();
    } catch (_) { if (mounted) setState(() => _err = true); }
  }

  // Video atke to gaana roko, video chale to gaana mila ke chalao
  void _onVideo() {
    if (_vc == null || !mounted || !_hasSong || !_wantPlay) return;
    if (!widget.isActive || _popup || pauseReelsNotifier.value) return;
    if (_pausedForSong) return; // video humne khud roka hai song ke liye
    var v = _vc!.value;
    // Video loop hua, dobara shuru se: song ko bhi wahi le jao
    if (_lastPos.inMilliseconds > 1000 && v.position.inMilliseconds < _lastPos.inMilliseconds - 1000) {
      _lastPos = v.position;
      if (v.isPlaying) _syncSong();
      return;
    }
    _lastPos = v.position;
    if (v.isBuffering || !v.isPlaying) {
      if (_song.playing) _song.pause();
    } else if (v.isPlaying && !_song.playing && !_starting) {
      _syncSong();
    }
  }

  // ✅ Naya: Song atke to video roko, song taiyaar ho to dono saath chalao
  void _onSong(PlayerState st) async {
    if (!mounted || !_hasSong || !_wantPlay || _vc == null) return;
    if (!widget.isActive || _popup || pauseReelsNotifier.value) return;
    if (st.processingState == ProcessingState.buffering || st.processingState == ProcessingState.loading) {
      if (_vc!.value.isPlaying) {
        _pausedForSong = true;
        await _vc!.pause();
      }
    } else if (st.processingState == ProcessingState.ready && _pausedForSong) {
      _pausedForSong = false;
      await _vc!.play();
      await _syncSong();
    }
  }

  Future<void> _syncSong() async {
    if (_starting || _vc == null) return;
    _starting = true;
    try {
      if (_curSong != _sUrl) { _curSong = _sUrl; await _song.setUrl(_sUrl); }
      var pos = _vc!.value.position;
      var dur = _song.duration;
      if (dur != null && dur.inMilliseconds > 0) {
        pos = Duration(milliseconds: pos.inMilliseconds % dur.inMilliseconds);
      }
      await _song.seek(pos);
      if (_wantPlay && widget.isActive && _vc!.value.isPlaying && !_pausedForSong) {
        await _song.play();
      }
    } catch (_) {} finally { _starting = false; }
  }

  // ✅ Naya: Thodi-thodi der me taal mila ke dekho, bigdi ho to sudharo
  void _startSyncTimer() {
    _syncTimer?.cancel();
    if (!_hasSong) return;
    _syncTimer = Timer.periodic(const Duration(milliseconds: 800), (_) async {
      if (!mounted || !_wantPlay || _vc == null || _starting || _pausedForSong) return;
      if (!widget.isActive || _popup) return;
      var v = _vc!.value;
      if (!v.isPlaying || v.isBuffering) return;
      if (!_song.playing) { _syncSong(); return; }
      var dur = _song.duration;
      if (dur == null || dur.inMilliseconds == 0) return;
      int expected = v.position.inMilliseconds % dur.inMilliseconds;
      int diff = (_song.position.inMilliseconds - expected).abs();
      // Loop ke kinare par ulta hisaab mat lagao
      if (diff > dur.inMilliseconds - 1500) return;
      if (diff > 900) {
        _starting = true;
        try { await _song.seek(Duration(milliseconds: expected)); } catch (_) {}
        _starting = false;
      }
    });
  }

  void _addView() {
    if (_viewCounted) return;
    _viewCounted = true;
    FirebaseFirestore.instance.collection('posts').doc(widget.docId).update({'views': FieldValue.increment(1)}).catchError((_) {});
  }

  Future<void> _play() async {
    if (_vc == null || !mounted || pauseReelsNotifier.value || !widget.isActive || _popup) return;
    _wantPlay = true;
    _pausedForSong = false;
    _addView();
    try {
      await _vc!.setVolume(_hasSong ? 0 : 1.0);
      if (!_hasSong) { await _song.pause(); }
      if (!_vc!.value.isPlaying) await _vc!.play();
      if (_hasSong && _vc!.value.isPlaying && !_vc!.value.isBuffering) {
        await _syncSong();
      }
      _startSyncTimer();
    } catch (_) {}
  }

  Future<void> _pause() async {
    _wantPlay = false;
    _pausedForSong = false;
    _syncTimer?.cancel();
    try { await _song.pause(); } catch (_) {}
    try { await _vc?.pause(); } catch (_) {}
  }

  void _onGlobal() {
    if (!mounted || _vc == null || !_init) return;
    if (pauseReelsNotifier.value || !widget.isActive) _pause(); else if (!_popup) _play();
  }

  @override void didUpdateWidget(covariant ReelItem old) {
    super.didUpdateWidget(old);
    if (old.isActive != widget.isActive) {
      if (widget.isActive) { if (_vc == null) _initVideo(); else _play(); } else _pause();
    }
  }

  @override void dispose() {
    pauseReelsNotifier.removeListener(_onGlobal);
    _wantPlay = false;
    _syncTimer?.cancel();
    _songSub?.cancel();
    _vc?.removeListener(_onVideo);
    _vc?.pause(); _vc?.dispose(); _song.stop(); _song.dispose();
    super.dispose();
  }

  bool _login() {
    if (FirebaseAuth.instance.currentUser == null) { Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginPage())); return false; }
    return true;
  }

  void _like() async {
    if (!_login()) return; var uid = FirebaseAuth.instance.currentUser!.uid;
    setState(() { _liked = !_liked; _likes += _liked ? 1 : -1; });
    var ref = FirebaseFirestore.instance.collection('posts').doc(widget.docId);
    _liked ? ref.update({'likes': FieldValue.arrayUnion([uid])}) : ref.update({'likes': FieldValue.arrayRemove([uid])});
    if (_liked) sendNotification(toUserId: _ownerId, type: 'like', postId: widget.docId);
  }

  void _pausePopup() { _popup = true; _pause(); }
  void _resumePopup() { _popup = false; if (widget.isActive) _play(); }

  Future<void> _sendToChat(String chatId, String name) async {
    String? uid = FirebaseAuth.instance.currentUser?.uid;
    await FirebaseFirestore.instance.collection('chats').doc(chatId).collection('messages').add({'sender': uid, 'type': 'reel', 'videoUrl': _rawUrl, 'postId': widget.docId, 'caption': widget.data['caption'] ?? widget.data['title'] ?? '', 'thumbnail': widget.data['thumbnail'] ?? '', 'songName': widget.data['songName'] ?? 'No Song', 'songUrl': widget.data['songUrl'] ?? '', 'time': FieldValue.serverTimestamp()});
    await FirebaseFirestore.instance.collection('chats').doc(chatId).set({'lastMsg': "🎬 Reel bheji", 'lastTime': FieldValue.serverTimestamp()}, SetOptions(merge: true));
    sendNotification(toUserId: _ownerId, type: 'share', postId: widget.docId);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("$name ko reel bhej di ✅"), backgroundColor: Colors.green));
  }

  Future<void> _shareSheet() async {
    if (!_login()) return; _pausePopup();
    String? uid = FirebaseAuth.instance.currentUser?.uid;
    await showModalBottomSheet(context: context, backgroundColor: const Color(0xFF1E1E1E), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (_) => Container(height: 450, padding: const EdgeInsets.all(12), child: Column(children: [
      Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10))),
      const SizedBox(height: 12), const Text("Yuopni pe Share karo", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)), const SizedBox(height: 12),
      Expanded(child: StreamBuilder<QuerySnapshot>(stream: FirebaseFirestore.instance.collection('chats').where('participants', arrayContains: uid).snapshots(), builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.pink));
        if (!snap.hasData || snap.data!.docs.isEmpty) return const Center(child: Text("Koi chat nahi hai", style: TextStyle(color: Colors.white54)));
        return ListView.builder(itemCount: snap.data!.docs.length, itemBuilder: (_, i) {
          var d = snap.data!.docs[i].data() as Map<String, dynamic>; List parts = d['participants'] ?? [];
          if (parts.length < 2) return const SizedBox();
          String oUid = parts[0] == uid ? parts[1] : parts[0];
          String oName = (d['userNames']?[oUid] ?? "User").toString(); String oPhoto = (d['userPhotos']?[oUid] ?? "").toString();
          return ListTile(leading: CircleAvatar(radius: 22, backgroundImage: oPhoto.isNotEmpty ? CachedNetworkImageProvider(optImage(oPhoto)) : null), title: Text(oName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), trailing: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.pink, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))), onPressed: () async { Navigator.pop(context); await _sendToChat(snap.data!.docs[i].id, oName); }, child: const Text("Send")));
        });
      })),
    ])));
    _resumePopup();
  }

  Future<void> _onShare() async {
    if (!_login()) return; _pausePopup();
    final link = "https://yuopni-1c5e9.web.app/video?id=${widget.docId}";
    await showModalBottomSheet(context: context, backgroundColor: const Color(0xFF1A1A1A), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (_) => Padding(padding: const EdgeInsets.all(16), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10))), const SizedBox(height: 15),
      ListTile(leading: const CircleAvatar(backgroundColor: Colors.orange, child: Icon(Icons.message, color: Colors.white)), title: const Text("Yuopni Message me bhejo", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), onTap: () { Navigator.pop(context); _shareSheet(); }),
      ListTile(leading: const CircleAvatar(backgroundColor: Colors.green, child: Icon(Icons.share, color: Colors.white)), title: const Text("WhatsApp pe bhejo", style: TextStyle(color: Colors.white)), subtitle: Text(link, style: const TextStyle(color: Colors.white54, fontSize: 12)), onTap: () { Navigator.pop(context); Share.share("Yuopni pe ye Reel dekho 🔥 $link"); sendNotification(toUserId: _ownerId, type: 'share', postId: widget.docId); }),
      const SizedBox(height: 10),
    ])));
    _resumePopup();
  }

  Future<void> _comment() async {
    if (!_login()) return; _pausePopup();
    await showModalBottomSheet(context: context, backgroundColor: Colors.grey[900], builder: (_) => CommentSheet(reelId: widget.docId, ownerId: _ownerId));
    _resumePopup();
  }

  @override Widget build(BuildContext context) {
    super.build(context);
    String uid2 = (widget.data['userId'] ?? widget.data['uid'] ?? '').toString();
    String cap = (widget.data['caption'] ?? widget.data['title'] ?? '').toString();
    String songName = (widget.data['songName'] ?? '').toString();
    String uPhoto = (widget.data['userPhoto'] ?? '').toString();

    return Container(color: Colors.black, child: Stack(fit: StackFit.expand, children: [
      _err ? const Center(child: Icon(Icons.broken_image, color: Colors.white24, size: 40))
      : _init && _vc != null
        ? GestureDetector(
            onTap: () async { if (_vc!.value.isPlaying) { await _pause(); } else { await _play(); } },
            child: SizedBox.expand(child: FittedBox(fit: BoxFit.cover, child: SizedBox(width: _vc!.value.size.width, height: _vc!.value.size.height, child: VideoPlayer(_vc!)))),
          )
        : const Center(child: CircularProgressIndicator(color: Colors.white)),
      Positioned(top: 40, left: 15, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: Row(children: [const Icon(Icons.visibility, color: Colors.white, size: 14), const SizedBox(width: 5), Text("${fmtCount(_views)} views", style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))]))),
      Positioned(bottom: 35, left: 15, right: 80, child: StreamBuilder<DocumentSnapshot>(stream: uid2.isNotEmpty ? FirebaseFirestore.instance.collection('users').doc(uid2).snapshots() : null, builder: (_, s) {
        String name = (widget.data['username'] ?? 'Yuopni User').toString(); String photo = uPhoto;
        if (s.hasData && s.data!.exists) { var u = s.data!.data() as Map<String, dynamic>?; name = (u?['username'] ?? name).toString(); photo = (u?['photoUrl'] ?? photo).toString(); }
        if (name.contains('@')) name = 'demo_me';
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [CircleAvatar(radius: 16, backgroundImage: photo.isNotEmpty && photo.startsWith('http') ? CachedNetworkImageProvider(optImage(photo)) : null), const SizedBox(width: 8), Text("@$name", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))]),
          const SizedBox(height: 8),
          if (cap.isNotEmpty) Text(cap, maxLines: 2, style: const TextStyle(color: Colors.white)),
          Row(children: [const Icon(Icons.music_note, color: Colors.white, size: 14), const SizedBox(width: 5), Expanded(child: Text(songName.isNotEmpty && songName != "No Song" ? songName : 'Original audio - $name', maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 12)))]),
        ]);
      })),
      Positioned(right: 5, bottom: 90, child: Column(children: [
        IconButton(icon: Icon(_liked ? Icons.favorite : Icons.favorite_border, color: _liked ? Colors.red : Colors.white, size: 32), onPressed: _like),
        Text(fmtCount(_likes), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
        const SizedBox(height: 15),
        IconButton(icon: const Icon(Icons.comment_outlined, color: Colors.white, size: 28), onPressed: _comment),
        StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance.collection('posts').doc(widget.docId).collection('comments').snapshots(),
          builder: (_, snap) => Text(fmtCount(snap.hasData ? snap.data!.docs.length : 0), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(height: 15),
        const Icon(Icons.visibility, color: Colors.white, size: 26),
        Text(fmtCount(_views), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
        const SizedBox(height: 15),
        IconButton(icon: const Icon(Icons.share, color: Colors.white, size: 28), onPressed: _onShare),
        const Text("Share", style: TextStyle(color: Colors.white, fontSize: 10)),
      ])),
      if (widget.showBack) Positioned(top: 40, right: 10, child: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context))),
    ]));
  }
}

class CommentSheet extends StatelessWidget {
  final String reelId; final String ownerId;
  CommentSheet({super.key, required this.reelId, this.ownerId = ""});
  @override Widget build(BuildContext context) {
    TextEditingController c = TextEditingController();
    return Container(height: 350, padding: const EdgeInsets.all(10), child: Column(children: [const Text("Comments", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), Expanded(child: StreamBuilder<QuerySnapshot>(stream: FirebaseFirestore.instance.collection('posts').doc(reelId).collection('comments').orderBy('createdAt', descending: true).snapshots(), builder: (_, snap) { if (!snap.hasData) return const Center(child: CircularProgressIndicator()); return ListView(children: snap.data!.docs.map((d) { var m = d.data() as Map<String, dynamic>; return ListTile(title: Text(m['text'] ?? '', style: const TextStyle(color: Colors.white)), subtitle: Text(m['username'] ?? '', style: const TextStyle(color: Colors.grey))); }).toList()); })), Row(children: [Expanded(child: TextField(controller: c, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(hintText: "Comment...", hintStyle: TextStyle(color: Colors.grey)))), IconButton(icon: const Icon(Icons.send, color: Colors.white), onPressed: () async { if (c.text.trim().isEmpty) return; var u = FirebaseAuth.instance.currentUser; String uid = u?.uid ?? ''; var userDoc = await FirebaseFirestore.instance.collection('users').doc(uid).get(); String name = userDoc.data()?['username'] ?? 'User'; String txt = c.text.trim(); await FirebaseFirestore.instance.collection('posts').doc(reelId).collection('comments').add({'text': txt, 'username': name, 'createdAt': FieldValue.serverTimestamp()}); sendNotification(toUserId: ownerId, type: 'comment', postId: reelId, text: txt); c.clear(); })])]));
  }
}
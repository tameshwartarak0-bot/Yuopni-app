import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';
import 'package:dio/dio.dart' as dio;
import 'package:http/http.dart' as http;
import 'user_profile_view_page.dart';
import '../global.dart'; //

class ChatPage extends StatefulWidget {
  final String otherUid;
  final String otherUsername;
  final String otherPhoto;
  const ChatPage({required this.otherUid, required this.otherUsername, required this.otherPhoto, super.key});
  @override _ChatPageState createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  late String myUid;
  String myName = "User";
  String myPhoto = "";
  late String chatId;
  bool _sending = false;
  bool _ready = false;
  bool _showEmoji = false;
  int _retry = 0;

  static const String cloudName = "b7qkm3lk";
  static const String uploadPreset = "yuopni_upload";
  static const String _giphyKey = "dc6zaTOxFJmzC";

  final List<String> _emojis = ["😂", "❤️", "😍", "🔥", "👍", "🙏", "😊", "😢", "😡", "🥰", "😎", "🤣", "😘", "👋", "🎉", "💔", "😴", "🤔", "👏", "🙌", "💯", "✨", "🌹", "🎂", "🙈", "😜", "🤗", "😇", "😱", "🤩"];

  @override
  void initState() {
    super.initState();
    myUid = FirebaseAuth.instance.currentUser?.uid ?? "";
    List<String> ids = [myUid, widget.otherUid];
    ids.sort();
    chatId = ids.join("_");
    // _ready yaha true nahi karna, pehle chat bane, phir message padho
    _ensureChatExists();
  }

  String _pickName(Map<String, dynamic>? d) {
    if (d == null) return "";
    return ((d['username'] ?? d['name'] ?? "").toString());
  }

  String _pickPhoto(Map<String, dynamic>? d) {
    if (d == null) return "";
    return ((d['photoUrl'] ?? d['photo'] ?? d['userPhoto'] ?? "").toString());
  }

  Future<void> _ensureChatExists() async {
    try {
      var me = await FirebaseFirestore.instance.collection('users').doc(myUid).get();
      if (me.exists) {
        var d = me.data();
        String n = _pickName(d);
        String p = _pickPhoto(d);
        if (n.isNotEmpty) myName = n;
        if (p.isNotEmpty) myPhoto = p;
      } else {
        myName = FirebaseAuth.instance.currentUser?.displayName ?? FirebaseAuth.instance.currentUser?.email?.split('@')[0] ?? "User";
        myPhoto = FirebaseAuth.instance.currentUser?.photoURL ?? "";
        await FirebaseFirestore.instance.collection('users').doc(myUid).set({
          'uid': myUid, 'name': myName, 'username': myName.toLowerCase().replaceAll(" ", "_"),
          'username_search': myName.toLowerCase().replaceAll(" ", "_"),
          'email': FirebaseAuth.instance.currentUser?.email ?? "",
          'photo': myPhoto, 'photoUrl': myPhoto,
          'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      var chatRef = FirebaseFirestore.instance.collection('chats').doc(chatId);
      var snap = await chatRef.get();
      if (!snap.exists) {
        await chatRef.set({
          'chatId': chatId, 'participants': [myUid, widget.otherUid],
          'userNames': {myUid: myName, widget.otherUid: widget.otherUsername},
          'userPhotos': {myUid: myPhoto, widget.otherUid: widget.otherPhoto},
          'lastMsg': "", 'lastMessage': "", 'lastTime': FieldValue.serverTimestamp(),
        });
      } else {
        // participants har baar sahi karke likho, purani chat bhi sudhar jayegi
        await chatRef.set({
          'participants': [myUid, widget.otherUid],
          'userNames': {myUid: myName, widget.otherUid: widget.otherUsername},
          'userPhotos': {myUid: myPhoto, widget.otherUid: widget.otherPhoto},
        }, SetOptions(merge: true));
      }
      if (mounted) setState(() => _ready = true);
    } catch (e) {
      print("chat init error $e");
      if (mounted) setState(() => _ready = true);
    }
  }

  Future<void> _sendText() async {
    if (_msgCtrl.text.trim().isEmpty || _sending) return;
    String text = _msgCtrl.text.trim();
    _msgCtrl.clear();
    String curUid = FirebaseAuth.instance.currentUser!.uid;
    try {
      // Pehle chat pakka banao, phir message bhejo
      await _ensureChatExists();
      await FirebaseFirestore.instance.collection('chats').doc(chatId).collection('messages').add({
        'sender': curUid, 'type': 'text', 'text': text, 'time': FieldValue.serverTimestamp(),
      });
      await FirebaseFirestore.instance.collection('chats').doc(chatId).set({
        'lastMsg': text, 'lastMessage': text, 'lastTime': FieldValue.serverTimestamp(), 'participants': [curUid, widget.otherUid],
      }, SetOptions(merge: true));
      _scrollToBottom();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red));
    }
  }

  Future<void> _sendGif(String url, bool isSticker) async {
    String curUid = FirebaseAuth.instance.currentUser!.uid;
    try {
      await _ensureChatExists();
      await FirebaseFirestore.instance.collection('chats').doc(chatId).collection('messages').add({
        'sender': curUid, 'type': isSticker ? 'sticker' : 'gif', 'mediaUrl': url, 'time': FieldValue.serverTimestamp(),
      });
      await FirebaseFirestore.instance.collection('chats').doc(chatId).set({
        'lastMsg': isSticker ? "✨ Sticker" : "🎬 GIF", 'lastMessage': isSticker ? "✨ Sticker" : "🎬 GIF", 'lastTime': FieldValue.serverTimestamp(), 'participants': [curUid, widget.otherUid],
      }, SetOptions(merge: true));
      _scrollToBottom();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red));
    }
  }

  void _showGifSheet(bool isSticker) {
    List<String> urls = [];
    bool loading = false;
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.black, builder: (_) {
      return StatefulBuilder(builder: (c, setM) {
        Future<void> load(String q) async {
          setM(() => loading = true);
          try {
            String query = q.isEmpty ? (isSticker ? "funny" : "hello") : q;
            String endpoint = isSticker ? "stickers" : "gifs";
            final res = await http.get(Uri.parse("https://api.giphy.com/v1/$endpoint/search?api_key=$_giphyKey&q=${Uri.encodeComponent(query)}&limit=50&rating=g"));
            if (res.statusCode == 200) {
              List data = jsonDecode(res.body)['data'] ?? [];
              List<String> list = [];
              for (var e in data) {
                String? u = e['images']?['fixed_width']?['url'] ?? e['images']?['original']?['url'];
                if (u != null && u.isNotEmpty) list.add(u.toString());
              }
              setM(() => urls = list);
            }
          } catch (_) {}
          setM(() => loading = false);
        }
        if (urls.isEmpty && !loading) load(isSticker ? "funny" : "hello");
        return Container(
          height: MediaQuery.of(context).size.height * 0.75,
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[700], borderRadius: BorderRadius.circular(10))),
            const SizedBox(height: 12),
            Text(isSticker ? "Sticker Search karo ✨" : "GIF Search karo 🎬", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            TextField(style: const TextStyle(color: Colors.white), decoration: InputDecoration(prefixIcon: const Icon(Icons.search, color: Colors.white54), hintText: isSticker ? "Funny, Love, Birthday..." : "Hello, Good Morning, Funny...", hintStyle: const TextStyle(color: Colors.white54), filled: true, fillColor: Colors.white10, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))), onSubmitted: (v) => load(v)),
            const SizedBox(height: 8),
            SizedBox(height: 36, child: ListView(scrollDirection: Axis.horizontal, children: [
              for (var t in ["Funny", "Love", "Hello", "Good Morning", "Birthday", "Congrats", "Sad", "Dance"])
                Padding(padding: const EdgeInsets.only(right: 8), child: ActionChip(label: Text(t, style: const TextStyle(color: Colors.white, fontSize: 12)), backgroundColor: Colors.white10, onPressed: () => load(t))),
            ])),
            const SizedBox(height: 10),
            Expanded(child: loading ? const Center(child: CircularProgressIndicator(color: Colors.pink)) : urls.isEmpty ? const Center(child: Text("Kuch nahi mila", style: TextStyle(color: Colors.white54))) : GridView.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 8, mainAxisSpacing: 8), itemCount: urls.length, itemBuilder: (_, i) => GestureDetector(onTap: () { Navigator.pop(context); _sendGif(urls[i], isSticker); }, child: Container(decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(10)), child: Image.network(urls[i], fit: BoxFit.cover))))),
          ]),
        );
      });
    });
  }

  Future<String> _uploadToCloudinary(File file, bool isVideo) async {
    dio.Dio dioClient = dio.Dio();
    dioClient.options.connectTimeout = const Duration(minutes: 5);
    dioClient.options.receiveTimeout = const Duration(minutes: 5);
    dio.FormData formData = dio.FormData.fromMap({'upload_preset': uploadPreset, 'file': await dio.MultipartFile.fromFile(file.path)});
    var res = await dioClient.post("https://api.cloudinary.com/v1_1/$cloudName/${isVideo ? "video" : "image"}/upload", data: formData);
    String url = (res.data?['secure_url'] ?? "").toString();
    if (url.isEmpty) throw "Cloudinary se URL nahi mila";
    return url;
  }

  Future<void> _sendMedia(ImageSource source, bool isVideo) async {
    final picker = ImagePicker();
    final XFile? file = isVideo ? await picker.pickVideo(source: source) : await picker.pickImage(source: source, imageQuality: 70);
    if (file == null) return;
    setState(() => _sending = true);
    try {
      String curUid = FirebaseAuth.instance.currentUser!.uid;
      String url = await _uploadToCloudinary(File(file.path), isVideo);
      String thumb = url;
      if (isVideo && url.contains('cloudinary')) thumb = url.replaceAll(".mp4", ".jpg").replaceFirst("/video/upload/", "/video/upload/so_0,w_400,h_700,c_fill/");
      await _ensureChatExists();
      await FirebaseFirestore.instance.collection('chats').doc(chatId).collection('messages').add({
        'sender': curUid, 'type': isVideo ? 'video' : 'image', 'mediaUrl': url, 'videoUrl': url, 'thumbnail': thumb, 'time': FieldValue.serverTimestamp(),
      });
      await FirebaseFirestore.instance.collection('chats').doc(chatId).set({
        'lastMsg': isVideo ? "📹 Video" : "📷 Photo", 'lastMessage': isVideo ? "📹 Video" : "📷 Photo", 'lastTime': FieldValue.serverTimestamp(), 'participants': [curUid, widget.otherUid],
      }, SetOptions(merge: true));
      _scrollToBottom();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Upload fail: $e"), backgroundColor: Colors.red));
    }
    if (mounted) setState(() => _sending = false);
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 300), () {
      if (_scrollCtrl.hasClients) _scrollCtrl.animateTo(_scrollCtrl.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    });
  }

  String _fmtTime(dynamic t) {
    if (t == null) return "";
    if (t is Timestamp) {
      DateTime d = t.toDate();
      int h = d.hour;
      String ap = h >= 12 ? "PM" : "AM";
      int hh = h % 12; if (hh == 0) hh = 12;
      return "$hh:${d.minute.toString().padLeft(2, '0')} $ap";
    }
    return "";
  }

  void _showAttachSheet() {
    showModalBottomSheet(context: context, backgroundColor: const Color(0xFF1E1E1E), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(15))), builder: (_) => Container(
      padding: const EdgeInsets.all(15),
      child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        _attachBtn(Icons.photo, "Photo", () { Navigator.pop(context); _sendMedia(ImageSource.gallery, false); }),
        const SizedBox(width: 12),
        _attachBtn(Icons.camera_alt, "Camera", () { Navigator.pop(context); _sendMedia(ImageSource.camera, false); }),
        const SizedBox(width: 12),
        _attachBtn(Icons.videocam, "Video", () { Navigator.pop(context); _sendMedia(ImageSource.gallery, true); }),
        const SizedBox(width: 12),
        _attachBtn(Icons.gif, "GIF", () { Navigator.pop(context); _showGifSheet(false); }),
        const SizedBox(width: 12),
        _attachBtn(Icons.emoji_emotions, "Sticker", () { Navigator.pop(context); _showGifSheet(true); }),
      ])),
    ));
  }

  Widget _attachBtn(IconData ic, String label, VoidCallback tap) {
    return GestureDetector(onTap: tap, child: Column(children: [CircleAvatar(radius: 28, backgroundColor: Colors.pink, child: Icon(ic, color: Colors.white)), const SizedBox(height: 6), Text(label, style: const TextStyle(color: Colors.white, fontSize: 12))]));
  }

  void _openMediaViewer(String url, bool isVideo) {
    if (url.isEmpty) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => MediaViewerPage(url: url, isVideo: isVideo)));
  }

  void _showFullDP() {
    if (widget.otherPhoto.isEmpty) return;
    showDialog(context: context, barrierColor: Colors.black87, builder: (_) => Dialog(backgroundColor: Colors.transparent, child: Column(mainAxisSize: MainAxisSize.min, children: [ClipRRect(borderRadius: BorderRadius.circular(12), child: CachedNetworkImage(imageUrl: optImage(widget.otherPhoto))), const SizedBox(height: 10), Text(widget.otherUsername, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))])));
  }

  Widget _buildMessage(Map<String, dynamic> d) {
    String type = (d['type'] ?? 'text').toString();
    String timeStr = _fmtTime(d['time']);
    Widget content;
    if (type == 'text') {
      content = Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Text(d['text'] ?? "", style: const TextStyle(color: Colors.white, fontSize: 15)));
    } else if (type == 'gif' || type == 'sticker') {
      content = GestureDetector(onTap: () => _openMediaViewer((d['mediaUrl'] ?? "").toString(), false), child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network((d['mediaUrl'] ?? "").toString(), width: type == 'sticker' ? 140 : 200, height: type == 'sticker' ? 140 : 150, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 140, height: 140, color: Colors.black, child: const Icon(Icons.broken_image, color: Colors.white54)))));
    } else if (type == 'image') {
      content = GestureDetector(onTap: () => _openMediaViewer((d['mediaUrl'] ?? "").toString(), false), child: ClipRRect(borderRadius: BorderRadius.circular(10), child: CachedNetworkImage(imageUrl: optImage((d['mediaUrl'] ?? "").toString()), width: 200, fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(width: 200, height: 150, color: Colors.black, child: const Icon(Icons.broken_image, color: Colors.white54)))));
    } else if (type == 'reel') {
      content = ChatReelCard(videoUrl: (d['videoUrl'] ?? d['mediaUrl'] ?? '').toString(), songUrl: (d['songUrl'] ?? '').toString(), songName: (d['songName'] ?? 'No Song').toString(), caption: (d['caption'] ?? '').toString(), thumbnail: (d['thumbnail'] ?? '').toString());
    } else {
      String thumb = (d['thumbnail'] ?? d['mediaUrl'] ?? "").toString();
      String url = (d['mediaUrl'] ?? d['videoUrl'] ?? "").toString();
      content = GestureDetector(onTap: () => _openMediaViewer(url, true), child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Stack(alignment: Alignment.center, children: [thumb.isNotEmpty ? CachedNetworkImage(imageUrl: optImage(thumb), width: 200, height: 280, fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(width: 200, height: 280, color: Colors.black, child: const Icon(Icons.videocam, color: Colors.white24, size: 40))) : Container(width: 200, height: 280, color: Colors.black, child: const Icon(Icons.videocam, color: Colors.white24, size: 40)), const Icon(Icons.play_circle_fill, color: Colors.white, size: 55)])));
    }
    bool noBg = type == 'gif' || type == 'sticker';
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [content, if (timeStr.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 8, bottom: 4, top: 2), child: Text(timeStr, style: const TextStyle(color: Colors.white38, fontSize: 10)))]);
  }

  @override Widget build(BuildContext context) {
    if (!_ready) return const Scaffold(backgroundColor: Colors.black, body: Center(child: CircularProgressIndicator(color: Colors.pink)));
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: GestureDetector(onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => UserProfileViewPage(userId: widget.otherUid))), child: Row(children: [GestureDetector(onTap: _showFullDP, child: CircleAvatar(backgroundImage: widget.otherPhoto.isNotEmpty && widget.otherPhoto.startsWith('http') ? CachedNetworkImageProvider(optImage(widget.otherPhoto)) : null, radius: 18, backgroundColor: Colors.grey[800], child: widget.otherPhoto.isEmpty ? Text(widget.otherUsername.isNotEmpty ? widget.otherUsername[0].toUpperCase() : "U") : null)), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(widget.otherUsername, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold), maxLines: 1), const Text("Profile dekhne ke liye touch karo", style: TextStyle(color: Colors.white38, fontSize: 11))]))])), iconTheme: const IconThemeData(color: Colors.white)),
      body: Column(children: [
        Expanded(child: StreamBuilder<QuerySnapshot>(key: ValueKey(_retry), stream: FirebaseFirestore.instance.collection('chats').doc(chatId).collection('messages').orderBy('time', descending: false).snapshots(), builder: (c, snap) {
          if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.pink));
          if (snap.hasError) return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Text("Chat load nahi hua", style: TextStyle(color: Colors.white54)), const SizedBox(height: 12), ElevatedButton(onPressed: () async { await _ensureChatExists(); if (mounted) setState(() => _retry++); }, child: const Text("Dobara try karo"))]));
          var docs = snap.data!.docs;
          if (docs.isEmpty) return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [CircleAvatar(radius: 40, backgroundImage: widget.otherPhoto.isNotEmpty ? CachedNetworkImageProvider(optImage(widget.otherPhoto)) : null, backgroundColor: Colors.grey[800]), const SizedBox(height: 12), Text(widget.otherUsername, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)), const SizedBox(height: 4), const Text("Abhi koi Message nahi - Hi bhejo 👋", style: TextStyle(color: Colors.white54))]));
          if (docs.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
          return ListView.builder(controller: _scrollCtrl, padding: const EdgeInsets.all(12), itemCount: docs.length, itemBuilder: (_, i) {
            var d = docs[i].data() as Map<String, dynamic>;
            bool isMe = d['sender'] == FirebaseAuth.instance.currentUser!.uid;
            String type = (d['type'] ?? 'text').toString();
            bool noBg = type == 'gif' || type == 'sticker';
            return Align(alignment: isMe ? Alignment.centerRight : Alignment.centerLeft, child: Container(margin: const EdgeInsets.symmetric(vertical: 4), constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72), decoration: noBg ? null : BoxDecoration(color: isMe ? Colors.pink : const Color(0xFF222222), borderRadius: BorderRadius.circular(14)), child: _buildMessage(d)));
          });
        })),
        if (_sending) const Padding(padding: EdgeInsets.all(8), child: Row(children: [SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.pink, strokeWidth: 2)), SizedBox(width: 10), Text("Uploading...", style: TextStyle(color: Colors.white54))])),
        if (_showEmoji)
          Container(height: 200, color: const Color(0xFF1E1E1E), padding: const EdgeInsets.all(12), child: GridView.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 8), itemCount: _emojis.length, itemBuilder: (_, i) => GestureDetector(onTap: () { _msgCtrl.text = _msgCtrl.text + _emojis[i]; }, child: Center(child: Text(_emojis[i], style: const TextStyle(fontSize: 26)))))),
        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), color: const Color(0xFF121212), child: Row(children: [IconButton(icon: const Icon(Icons.add_a_photo, color: Colors.pink), onPressed: _sending ? null : _showAttachSheet), IconButton(icon: Icon(_showEmoji ? Icons.keyboard : Icons.emoji_emotions, color: Colors.yellow), onPressed: () => setState(() => _showEmoji = !_showEmoji)), Expanded(child: Container(padding: const EdgeInsets.symmetric(horizontal: 14), decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(25)), child: TextField(controller: _msgCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(hintText: "Message...", hintStyle: TextStyle(color: Colors.white38), border: InputBorder.none), onSubmitted: (_) => _sendText()))), const SizedBox(width: 6), CircleAvatar(backgroundColor: Colors.pink, child: IconButton(icon: const Icon(Icons.send, color: Colors.white, size: 18), onPressed: _sendText))]))
      ]),
    );
  }
}

// ✅ CHAT ME REEL - Sirf Thumbnail, Tap karte hi Full Screen khulega
class ChatReelCard extends StatelessWidget {
  final String videoUrl, songUrl, songName, caption, thumbnail;
  const ChatReelCard({super.key, required this.videoUrl, required this.songUrl, required this.songName, required this.caption, required this.thumbnail});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => FullChatReelPage(videoUrl: videoUrl, songUrl: songUrl, songName: songName, caption: caption)));
      },
      child: Container(
        width: 200,
        decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          SizedBox(
            width: 200, height: 280,
            child: Stack(alignment: Alignment.center, children: [
              if (thumbnail.isNotEmpty && thumbnail.startsWith('http'))
                ClipRRect(borderRadius: BorderRadius.circular(12), child: CachedNetworkImage(imageUrl: optImage(thumbnail), width: 200, height: 280, fit: BoxFit.cover))
              else
                Container(width: 200, height: 280, color: Colors.black, child: const Icon(Icons.videocam, color: Colors.white24, size: 40)),
              const Icon(Icons.play_circle_fill, color: Colors.white, size: 55),
              Positioned(bottom: 8, left: 8, right: 8, child: Row(children: [const Icon(Icons.music_note, color: Colors.white, size: 14), const SizedBox(width: 4), Expanded(child: Text(songName.isNotEmpty ? songName : "Original audio", maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 12)))])),
            ]),
          ),
          if (caption.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(caption, maxLines: 2, style: const TextStyle(color: Colors.white, fontSize: 12))),
        ]),
      ),
    );
  }
}

// ✅ FULL SCREEN REEL - Bilkul Reel Page jaisa, Back aate hi band
class FullChatReelPage extends StatefulWidget {
  final String videoUrl, songUrl, songName, caption;
  const FullChatReelPage({super.key, required this.videoUrl, required this.songUrl, required this.songName, required this.caption});
  @override State<FullChatReelPage> createState() => _FullChatReelPageState();
}

class _FullChatReelPageState extends State<FullChatReelPage> {
  VideoPlayerController? _vc;
  final AudioPlayer _songPlayer = AudioPlayer();
  bool _init = false;
  bool _playing = true;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    try {
      String finalUrl = await smartOptUrl(widget.videoUrl, hasSong: widget.songUrl.isNotEmpty);
      _vc = VideoPlayerController.networkUrl(Uri.parse(finalUrl));
      await _vc!.initialize();
      await _vc!.setLooping(true);
      if (widget.songUrl.isNotEmpty) {
        await _vc!.setVolume(0);
        await _songPlayer.setUrl(widget.songUrl);
        await _songPlayer.setLoopMode(LoopMode.one);
        await _songPlayer.play();
      } else {
        await _vc!.setVolume(1);
      }
      await _vc!.play();
      if (mounted) setState(() => _init = true);
    } catch (_) {}
  }

  Future<void> _toggle() async {
    if (_vc == null) return;
    if (_vc!.value.isPlaying) {
      await _vc!.pause();
      await _songPlayer.pause();
      if (mounted) setState(() => _playing = false);
    } else {
      await _vc!.play();
      if (widget.songUrl.isNotEmpty) await _songPlayer.play();
      if (mounted) setState(() => _playing = true);
    }
  }

  // ✅ Back aate hi sab band - Background me kuch nahi chalega
  @override
  void dispose() {
    _vc?.pause();
    _vc?.dispose();
    _songPlayer.stop();
    _songPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: _toggle,
        child: Stack(children: [
          Center(
            child: _init && _vc != null
              ? AspectRatio(aspectRatio: _vc!.value.aspectRatio, child: VideoPlayer(_vc!))
              : const CircularProgressIndicator(color: Colors.pink),
          ),
          Positioned(top: 40, left: 10, child: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28), onPressed: () => Navigator.pop(context))),
          Positioned(
            bottom: 30, left: 12, right: 12,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (widget.caption.isNotEmpty) Text(widget.caption, maxLines: 2, style: const TextStyle(color: Colors.white, fontSize: 14)),
              const SizedBox(height: 8),
              Row(children: [const Icon(Icons.music_note, color: Colors.white, size: 16), const SizedBox(width: 6), Expanded(child: Text(widget.songName.isNotEmpty ? widget.songName : "Original audio", maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 13)))]),
            ]),
          ),
          if (!_playing) const Center(child: Icon(Icons.play_arrow, color: Colors.white70, size: 80)),
        ]),
      ),
    );
  }
}

class MediaViewerPage extends StatefulWidget {
  final String url; final bool isVideo;
  const MediaViewerPage({required this.url, required this.isVideo, super.key});
  @override State<MediaViewerPage> createState() => _MediaViewerPageState();
}
class _MediaViewerPageState extends State<MediaViewerPage> {
  VideoPlayerController? _ctrl; bool _init = false;
  @override void initState() { super.initState(); if (widget.isVideo) { _initVideo(); } }
  Future<void> _initVideo() async {
    String finalUrl = await smartOptUrl(widget.url);
    _ctrl = VideoPlayerController.networkUrl(Uri.parse(finalUrl))..initialize().then((_) { if (mounted) { setState(() => _init = true); _ctrl!.setLooping(true); _ctrl!.play(); } });
  }
  @override void dispose() { _ctrl?.pause(); _ctrl?.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    return Scaffold(backgroundColor: Colors.black, appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white)), body: Center(child: widget.isVideo ? _init && _ctrl != null ? AspectRatio(aspectRatio: _ctrl!.value.aspectRatio, child: VideoPlayer(_ctrl!)) : const CircularProgressIndicator(color: Colors.pink) : InteractiveViewer(child: CachedNetworkImage(imageUrl: optImage(widget.url), fit: BoxFit.contain))));
  }
}
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';
import 'package:dio/dio.dart' as dio;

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

  // Cloudinary - Wahi jo Upload Page me hai
  static const String cloudName = "b7qkm3lk";
  static const String uploadPreset = "yuopni_upload";

  @override
  void initState() {
    super.initState();
    myUid = FirebaseAuth.instance.currentUser!.uid;
    List<String> ids = [myUid, widget.otherUid];
    ids.sort();
    chatId = ids.join("_");
    _ready = true;
    _ensureChatExists();
  }

  Future<void> _ensureChatExists() async {
    try {
      try {
        var me = await FirebaseFirestore.instance.collection('users').doc(myUid).get();
        if (me.exists) {
          myName = (me.data()?['name'] ?? FirebaseAuth.instance.currentUser?.displayName) ?? "User";
          myPhoto = (me.data()?['photo'] ?? FirebaseAuth.instance.currentUser?.photoURL) ?? "";
        } else {
          myName = FirebaseAuth.instance.currentUser?.displayName ?? FirebaseAuth.instance.currentUser?.email?.split('@')[0] ?? "User";
          myPhoto = FirebaseAuth.instance.currentUser?.photoURL ?? "";
          await FirebaseFirestore.instance.collection('users').doc(myUid).set({
            'uid': myUid,
            'name': myName,
            'username': myName.toLowerCase().replaceAll(" ", "_"),
            'username_search': myName.toLowerCase().replaceAll(" ", "_"),
            'email': FirebaseAuth.instance.currentUser?.email ?? "",
            'photo': myPhoto,
            'createdAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      } catch (_) {
        myName = FirebaseAuth.instance.currentUser?.email?.split('@')[0] ?? "User";
      }

      var chatRef = FirebaseFirestore.instance.collection('chats').doc(chatId);
      var snap = await chatRef.get();
      if (!snap.exists) {
        await chatRef.set({
          'chatId': chatId,
          'participants': [myUid, widget.otherUid],
          'userNames': {myUid: myName, widget.otherUid: widget.otherUsername},
          'userPhotos': {myUid: myPhoto, widget.otherUid: widget.otherPhoto},
          'lastMsg': "",
          'lastMessage': "",
          'lastTime': FieldValue.serverTimestamp(),
        });
      }
      if (mounted) setState(() {});
    } catch (e) {
      print("chat init error $e");
      if (mounted) setState(() {});
    }
  }

  Future<void> _sendText() async {
    if (_msgCtrl.text.trim().isEmpty) return;
    String text = _msgCtrl.text.trim();
    _msgCtrl.clear();
    String curUid = FirebaseAuth.instance.currentUser!.uid;
    await FirebaseFirestore.instance.collection('chats').doc(chatId).collection('messages').add({
      'sender': curUid,
      'type': 'text',
      'text': text,
      'time': FieldValue.serverTimestamp(),
    });
    await FirebaseFirestore.instance.collection('chats').doc(chatId).set({
      'lastMsg': text,
      'lastMessage': text,
      'lastTime': FieldValue.serverTimestamp(),
      'participants': [curUid, widget.otherUid],
    }, SetOptions(merge: true));
    _scrollToBottom();
  }

  // Cloudinary se Upload - Supabase hata diya
  Future<String> _uploadToCloudinary(File file, bool isVideo) async {
    dio.Dio dioClient = dio.Dio();
    dio.FormData formData = dio.FormData.fromMap({
      'upload_preset': uploadPreset,
      'file': await dio.MultipartFile.fromFile(file.path),
    });
    var res = await dioClient.post(
      "https://api.cloudinary.com/v1_1/$cloudName/${isVideo ? "video" : "image"}/upload",
      data: formData,
    );
    return res.data['secure_url'];
  }

  Future<void> _sendMedia(ImageSource source, bool isVideo) async {
    final picker = ImagePicker();
    final XFile? file = isVideo ? await picker.pickVideo(source: source) : await picker.pickImage(source: source, imageQuality: 70);
    if (file == null) return;
    setState(() => _sending = true);
    try {
      String curUid = FirebaseAuth.instance.currentUser!.uid;
      String url = await _uploadToCloudinary(File(file.path), isVideo);
      await FirebaseFirestore.instance.collection('chats').doc(chatId).collection('messages').add({
        'sender': curUid,
        'type': isVideo ? 'video' : 'image',
        'mediaUrl': url,
        'time': FieldValue.serverTimestamp(),
      });
      await FirebaseFirestore.instance.collection('chats').doc(chatId).set({
        'lastMsg': isVideo ? "📹 Video" : "📷 Photo",
        'lastMessage': isVideo ? "📹 Video" : "📷 Photo",
        'lastTime': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      _scrollToBottom();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Upload fail: $e"), backgroundColor: Colors.red));
    }
    setState(() => _sending = false);
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 300), () {
      if (_scrollCtrl.hasClients) _scrollCtrl.animateTo(_scrollCtrl.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    });
  }

  void _showAttachSheet() {
    showModalBottomSheet(context: context, backgroundColor: const Color(0xFF1E1E1E), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(15))), builder: (_) => Container(padding: const EdgeInsets.all(15), child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [_attachBtn(Icons.photo, "Photo", () => _sendMedia(ImageSource.gallery, false)), _attachBtn(Icons.camera_alt, "Camera", () => _sendMedia(ImageSource.camera, false)), _attachBtn(Icons.videocam, "Video", () => _sendMedia(ImageSource.gallery, true))])));
  }

  Widget _attachBtn(IconData ic, String label, VoidCallback tap) {
    return GestureDetector(onTap: () { Navigator.pop(context); tap(); }, child: Column(children: [CircleAvatar(radius: 28, backgroundColor: Colors.pink, child: Icon(ic, color: Colors.white)), const SizedBox(height: 6), Text(label, style: const TextStyle(color: Colors.white))]));
  }

  void _openMediaViewer(String url, bool isVideo) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => MediaViewerPage(url: url, isVideo: isVideo)));
  }

  Widget _buildMessage(Map<String, dynamic> d) {
    String type = d['type'] ?? 'text';
    if (type == 'text') {
      return Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Text(d['text'] ?? "", style: const TextStyle(color: Colors.white, fontSize: 15)));
    }
    if (type == 'image') {
      return GestureDetector(onTap: () => _openMediaViewer(d['mediaUrl'], false), child: ClipRRect(borderRadius: BorderRadius.circular(10), child: CachedNetworkImage(imageUrl: d['mediaUrl'], width: 200, fit: BoxFit.cover)));
    }
    if (type == 'reel') {
      return ChatReelCard(
        videoUrl: (d['videoUrl'] ?? d['mediaUrl'] ?? '').toString(),
        songUrl: (d['songUrl'] ?? '').toString(),
        songName: (d['songName'] ?? 'No Song').toString(),
        caption: (d['caption'] ?? '').toString(),
        thumbnail: (d['thumbnail'] ?? '').toString(),
      );
    }
    return GestureDetector(onTap: () => _openMediaViewer(d['mediaUrl'], true), child: Stack(alignment: Alignment.center, children: [Container(width: 200, height: 280, color: Colors.black, child: const Icon(Icons.videocam, color: Colors.white24, size: 40)), const Icon(Icons.play_circle_fill, color: Colors.white, size: 55)]));
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Scaffold(backgroundColor: Colors.black, body: Center(child: CircularProgressIndicator(color: Colors.pink)));
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: Row(children: [CircleAvatar(backgroundImage: widget.otherPhoto.isNotEmpty ? NetworkImage(widget.otherPhoto) : null, radius: 18, child: widget.otherPhoto.isEmpty ? Text(widget.otherUsername[0].toUpperCase()) : null), const SizedBox(width: 10), Text(widget.otherUsername, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold))]), iconTheme: const IconThemeData(color: Colors.white)),
      body: Column(children: [
        Expanded(child: StreamBuilder<QuerySnapshot>(stream: FirebaseFirestore.instance.collection('chats').doc(chatId).collection('messages').orderBy('time', descending: false).snapshots(), builder: (c, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Colors.pink));
          var docs = snap.data!.docs;
          if (docs.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
          return ListView.builder(controller: _scrollCtrl, padding: const EdgeInsets.all(12), itemCount: docs.length, itemBuilder: (_, i) {
            var d = docs[i].data() as Map<String, dynamic>;
            bool isMe = d['sender'] == FirebaseAuth.instance.currentUser!.uid;
            return Align(alignment: isMe ? Alignment.centerRight : Alignment.centerLeft, child: Container(margin: const EdgeInsets.symmetric(vertical: 4), constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72), decoration: BoxDecoration(color: isMe ? Colors.pink : const Color(0xFF222222), borderRadius: BorderRadius.circular(14)), child: _buildMessage(d)));
          });
        })),
        if (_sending) const Padding(padding: EdgeInsets.all(8), child: Row(children: [SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.pink, strokeWidth: 2)), SizedBox(width: 10), Text("Uploading...", style: TextStyle(color: Colors.white54))])),
        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), color: const Color(0xFF121212), child: Row(children: [IconButton(icon: const Icon(Icons.add_a_photo, color: Colors.pink), onPressed: _showAttachSheet), Expanded(child: Container(padding: const EdgeInsets.symmetric(horizontal: 14), decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(25)), child: TextField(controller: _msgCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(hintText: "Message...", hintStyle: TextStyle(color: Colors.white38), border: InputBorder.none)))), const SizedBox(width: 6), CircleAvatar(backgroundColor: Colors.pink, child: IconButton(icon: const Icon(Icons.send, color: Colors.white, size: 18), onPressed: _sendText))]))
      ]),
    );
  }
}

class ChatReelCard extends StatefulWidget {
  final String videoUrl, songUrl, songName, caption, thumbnail;
  const ChatReelCard({super.key, required this.videoUrl, required this.songUrl, required this.songName, required this.caption, required this.thumbnail});
  @override State<ChatReelCard> createState() => _ChatReelCardState();
}

class _ChatReelCardState extends State<ChatReelCard> {
  VideoPlayerController? _vc;
  final AudioPlayer _songPlayer = AudioPlayer();
  bool _init = false;
  bool _playing = false;
  String _currentSongUrl = "";

  Future<void> _togglePlay() async {
    try {
      if (!_init) {
        if (widget.videoUrl.isEmpty) return;
        _vc = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl));
        await _vc!.initialize();
        await _vc!.setLooping(true);
        if (mounted) setState(() => _init = true);
      }
      if (_vc!.value.isPlaying) {
        await _vc!.pause();
        await _songPlayer.pause();
        if (mounted) setState(() => _playing = false);
      } else {
        await _vc!.play();
        if (widget.songUrl.isNotEmpty) {
          await _vc!.setVolume(0);
          if (_currentSongUrl != widget.songUrl) {
            _currentSongUrl = widget.songUrl;
            await _songPlayer.stop();
            await _songPlayer.setUrl(widget.songUrl);
            await _songPlayer.setLoopMode(LoopMode.one);
          }
          await _songPlayer.play();
        } else {
          await _vc!.setVolume(1);
        }
        if (mounted) setState(() => _playing = true);
      }
    } catch (_) {}
  }

  @override void dispose() { _vc?.dispose(); _songPlayer.dispose(); super.dispose(); }

  @override Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _togglePlay,
      child: Container(
        width: 200,
        decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Container(
            width: 200, height: 280,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12)),
            child: Stack(alignment: Alignment.center, children: [
              if (_init && _vc != null)
                ClipRRect(borderRadius: BorderRadius.circular(12), child: AspectRatio(aspectRatio: _vc!.value.aspectRatio, child: VideoPlayer(_vc!)))
              else if (widget.thumbnail.isNotEmpty && widget.thumbnail.startsWith('http'))
                ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(widget.thumbnail, width: 200, height: 280, fit: BoxFit.cover))
              else
                Container(width: 200, height: 280, color: Colors.black, child: const Icon(Icons.videocam, color: Colors.white24, size: 40)),
              if (!_playing) const Icon(Icons.play_circle_fill, color: Colors.white, size: 55),
              Positioned(bottom: 8, left: 8, right: 8, child: Row(children: [
                const Icon(Icons.music_note, color: Colors.white, size: 14),
                const SizedBox(width: 4),
                Expanded(child: Text(widget.songName.isNotEmpty ? widget.songName : "Original audio", maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 12))),
              ])),
            ]),
          ),
          if (widget.caption.isNotEmpty)
            Padding(padding: const EdgeInsets.all(8), child: Text(widget.caption, maxLines: 2, style: const TextStyle(color: Colors.white, fontSize: 12))),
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
  @override void initState() { super.initState(); if (widget.isVideo) { _ctrl = VideoPlayerController.networkUrl(Uri.parse(widget.url))..initialize().then((_) { if (mounted) { setState(() => _init = true); _ctrl!.setLooping(true); _ctrl!.play(); } }); } }
  @override void dispose() { _ctrl?.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    return Scaffold(backgroundColor: Colors.black, appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white)), body: Center(child: widget.isVideo ? _init && _ctrl != null ? AspectRatio(aspectRatio: _ctrl!.value.aspectRatio, child: VideoPlayer(_ctrl!)) : const CircularProgressIndicator(color: Colors.pink) : InteractiveViewer(child: CachedNetworkImage(imageUrl: widget.url, fit: BoxFit.contain))));
  }
}
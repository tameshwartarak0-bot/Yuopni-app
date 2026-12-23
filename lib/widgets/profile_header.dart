import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../global.dart';

String fmtCount(int n) {
  if (n >= 1000000) return "${(n / 1000000).toStringAsFixed(1)}M";
  if (n >= 1000) return "${(n / 1000).toStringAsFixed(1)}K";
  return "$n";
}
int toInt(dynamic v) => int.tryParse(v.toString()) ?? 0;

bool isVideoDoc(Map<String, dynamic> d) {
  if (d['isVideo'] == true) return true;
  String videoUrl = (d['videoUrl'] ?? '').toString().trim();
  if (videoUrl.isNotEmpty && videoUrl.toLowerCase().contains('.mp4')) return true;
  String type = (d['type'] ?? '').toString();
  if (type == 'reel' || type == 'video') return true;
  return false;
}

class ProfileGrid extends StatelessWidget {
  final List<QueryDocumentSnapshot> docs;
  final bool onlyVideos;
  final void Function(Map<String, dynamic> data, String docId) onPhoto;
  final void Function(List<QueryDocumentSnapshot> list, int index) onReel;
  const ProfileGrid({super.key, required this.docs, required this.onlyVideos, required this.onPhoto, required this.onReel});

  @override
  Widget build(BuildContext context) {
    var list = onlyVideos ? docs.where((doc) => isVideoDoc(doc.data() as Map<String, dynamic>)).toList() : docs;
    if (list.isEmpty) return Center(child: Text(onlyVideos ? "Abhi koi Reel nahi" : "Abhi koi Post nahi", style: const TextStyle(color: Colors.black)));
    return GridView.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 2, mainAxisSpacing: 2), itemCount: list.length, itemBuilder: (_, i) {
      var d = list[i].data() as Map<String, dynamic>;
      return GestureDetector(onTap: () {
        if (!isVideoDoc(d)) { onPhoto(d, list[i].id); return; }
        onReel(list, i);
      }, child: _Item(data: d, docId: list[i].id));
    });
  }
}

class _Item extends StatelessWidget {
  final Map<String, dynamic> data; final String docId;
  const _Item({required this.data, required this.docId});
  @override
  Widget build(BuildContext context) {
    bool isVideo = isVideoDoc(data);
    String thumb = (data['thumbnail'] ?? data['imageUrl'] ?? '').toString().trim();
    String mediaUrl = (data['mediaUrl'] ?? data['videoUrl'] ?? '').toString().trim();
    String songName = (data['songName'] ?? '').toString();
    String songUrl = (data['songUrl'] ?? '').toString().trim();
    bool hasSong = isVideo && songName.isNotEmpty && songName != "No Song" && songUrl.isNotEmpty;
    int views = toInt(data['views']);
    int likes = (data['likes'] as List?)?.length ?? 0;
    String displayUrl = thumb;
    if (displayUrl.toLowerCase().contains('.mp4')) displayUrl = "";
    if (displayUrl.isEmpty) displayUrl = mediaUrl;
    if (displayUrl.toLowerCase().contains('.mp4')) displayUrl = "";
    if (!isVideo) displayUrl = (data['imageUrl'] ?? data['mediaUrl'] ?? '').toString();
    if (displayUrl.toLowerCase().contains('.mp4')) displayUrl = "";

    return Stack(fit: StackFit.expand, children: [
      displayUrl.isNotEmpty ? CachedNetworkImage(imageUrl: optImage(displayUrl), fit: BoxFit.cover, memCacheHeight: 400, memCacheWidth: 400, placeholder: (_, __) => Container(color: Colors.grey[200], child: const Center(child: CircularProgressIndicator(strokeWidth: 2))), errorWidget: (_, __, ___) => Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.grey[900]!, Colors.black])), child: Center(child: Icon(isVideo ? Icons.play_circle_fill : Icons.photo, color: Colors.white70, size: 36)))) : Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.grey[900]!, Colors.black])), child: Center(child: Icon(isVideo ? Icons.videocam : Icons.photo, color: Colors.white54, size: 30))),
      Positioned(bottom: 0, left: 0, right: 0, child: Container(height: 50, decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.black.withOpacity(0.7), Colors.transparent])))),
      if (isVideo) const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 32)),
      if (hasSong) Positioned(top: 5, right: 5, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.music_note, color: Colors.white, size: 14))),
      // ✅ Grid me Like + View + Comment
      Positioned(bottom: 5, left: 5, right: 5, child: Row(children: [
        const Icon(Icons.favorite, color: Colors.white, size: 13), const SizedBox(width: 2), Text(fmtCount(likes), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
        const SizedBox(width: 8), const Icon(Icons.visibility, color: Colors.white, size: 13), const SizedBox(width: 2), Text(fmtCount(views), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
        const Spacer(),
        StreamBuilder<QuerySnapshot>(stream: FirebaseFirestore.instance.collection('posts').doc(docId).collection('comments').snapshots(), builder: (_, s) => Row(children: [const Icon(Icons.comment, color: Colors.white, size: 13), const SizedBox(width: 2), Text(fmtCount(s.hasData ? s.data!.docs.length : 0), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))])),
      ])),
    ]);
  }
}
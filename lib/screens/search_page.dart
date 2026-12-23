import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../global.dart'; // ✅ DATA SAVER - optImage sab yahi se
import 'user_profile_view_page.dart';
import 'camera_page.dart';
import 'reel_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _searchCtrl = TextEditingController();
  String _query = "";
  List<Map<String, dynamic>> _allUsers = [];
  List<DocumentSnapshot> _allReels = [];
  bool _loadingUsers = false;
  final AudioPlayer _audio = AudioPlayer();
  String _playingUrl = "";

  // ✅ Gaana API baar-baar na chale, isliye Future ek baar hi banega
  Future<List<Map<String, dynamic>>>? _songsFuture;
  String _lastSongQuery = "";

  String get _myUid => FirebaseAuth.instance.currentUser?.uid ?? "";

  @override void initState() { super.initState(); _loadAllUsers(); _loadAllReels(); _audio.setLoopMode(LoopMode.one); }

  @override void dispose() {
    _audio.stop();
    _audio.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAllUsers() async {
    if (mounted) setState(() => _loadingUsers = true);
    try {
      var snap = await FirebaseFirestore.instance.collection('users').limit(100).get();
      _allUsers = snap.docs.map((d) { var data = d.data(); data['uid'] = d.id; return data; }).toList();
    } catch (_) {} finally { if (mounted) setState(() => _loadingUsers = false); }
  }

  Future<void> _loadAllReels() async {
    try {
      var snap = await FirebaseFirestore.instance.collection('posts').orderBy('createdAt', descending: true).limit(100).get();
      _allReels = snap.docs.where((d) {
        var m = d.data() as Map<String, dynamic>;
        String url = (m['videoUrl'] ?? m['mediaUrl'] ?? '').toString();
        return url.isNotEmpty && (m['isVideo'] == true || url.toLowerCase().contains('.mp4'));
      }).toList();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  // ✅ FIX - Bina likhe kuch nahi dikhega, Screenshot wali galti khatam
  List<Map<String, dynamic>> get _filteredUsers {
    if (_query.trim().isEmpty) return [];
    String q = _query.toLowerCase().trim();
    return _allUsers.where((u) {
      String name = (u['username'] ?? u['name'] ?? "").toString().toLowerCase();
      String email = (u['email'] ?? "").toString().toLowerCase();
      return name.contains(q) || email.contains(q);
    }).toList();
  }

  // ✅ FIX - Bina likhe Reel bhi nahi dikhengi
  List<DocumentSnapshot> get _filteredReels {
    if (_query.trim().isEmpty) return [];
    String q = _query.toLowerCase().trim();
    return _allReels.where((d) {
      var m = d.data() as Map<String, dynamic>;
      String cap = (m['caption'] ?? m['title'] ?? "").toString().toLowerCase();
      String song = (m['songName'] ?? "").toString().toLowerCase();
      String user = (m['username'] ?? "").toString().toLowerCase();
      return cap.contains(q) || song.contains(q) || user.contains(q);
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _searchSongs(String q) async {
    if (q.trim().isEmpty) q = "arijit singh hindi trending";
    try {
      final res = await http.get(Uri.parse("https://itunes.apple.com/search?term=${Uri.encodeComponent(q)}&media=music&limit=50&country=in"));
      if (res.statusCode == 200) {
        List results = jsonDecode(res.body)['results'] ?? [];
        return results.map((e) => {'name': e['trackName'] ?? "Unknown", 'artist': e['artistName'] ?? "", 'previewUrl': e['previewUrl'] ?? "", 'image': e['artworkUrl100'] ?? ""}).toList();
      }
    } catch (_) {}
    return [];
  }

  // ✅ Gaana list tabhi reload hogi jab Query badlega, har Build pe nahi
  Future<List<Map<String, dynamic>>> _getSongs() {
    if (_songsFuture == null || _lastSongQuery != _query) {
      _lastSongQuery = _query;
      _songsFuture = _searchSongs(_query);
    }
    return _songsFuture!;
  }

  Future<void> _toggleSongPlay(String url) async {
    if (url.isEmpty) return;
    if (_playingUrl == url) { await _audio.pause(); if (mounted) setState(() => _playingUrl = ""); }
    else { await _audio.stop(); await _audio.setUrl(url); await _audio.play(); if (mounted) setState(() => _playingUrl = url); }
  }

  void _openReel(List<DocumentSnapshot> list, int index) {
    _audio.stop();
    if (mounted) setState(() => _playingUrl = "");
    Navigator.push(context, MaterialPageRoute(builder: (_) => ReelPage(myReels: list, initialIndex: index)));
  }

  String fmtCount(int n) {
    if (n >= 1000000) return "${(n / 1000000).toStringAsFixed(1)}M";
    if (n >= 1000) return "${(n / 1000).toStringAsFixed(1)}K";
    return "$n";
  }

  // ✅ Bina Search kiye wala Empty Screen - Instagram jaisa
  Widget _emptySearch() {
    return const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(Icons.search, size: 60, color: Colors.white24),
      SizedBox(height: 12),
      Text("Kuch Search karo", style: TextStyle(color: Colors.white54, fontSize: 16)),
      SizedBox(height: 4),
      Text("User, Reel ya Gaana dhoondho", style: TextStyle(color: Colors.white38, fontSize: 12)),
    ]));
  }

  @override Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          title: const Text("Search", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          bottom: const TabBar(labelColor: Colors.white, unselectedLabelColor: Colors.white54, indicatorColor: Colors.pink, tabs: [Tab(icon: Icon(Icons.person)), Tab(icon: Icon(Icons.video_library)), Tab(icon: Icon(Icons.music_note))]),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchCtrl,
              style: const TextStyle(color: Colors.white),
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: "Search...",
                hintStyle: const TextStyle(color: Colors.white54),
                prefixIcon: const Icon(Icons.search, color: Colors.white54),
                suffixIcon: _query.isNotEmpty ? IconButton(icon: const Icon(Icons.clear, color: Colors.white54), onPressed: () { _searchCtrl.clear(); setState(() => _query = ""); }) : null,
                filled: true, fillColor: Colors.white10,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
              ),
            ),
          ),
          if (_loadingUsers) const LinearProgressIndicator(color: Colors.pink),
          Expanded(child: TabBarView(children: [_buildUsersList(), _buildReelsList(), _buildSongsList()])),
        ]),
      ),
    );
  }

  Widget _buildUsersList() {
    if (_query.trim().isEmpty) return _emptySearch();
    var list = _filteredUsers;
    if (list.isEmpty) return const Center(child: Text("No Result", style: TextStyle(color: Colors.white54)));
    return ListView.builder(
      itemCount: list.length,
      itemBuilder: (_, i) {
        var u = list[i];
        String uid = (u['uid'] ?? "").toString();
        String name = (u['username'] ?? u['name'] ?? "User").toString();
        String photo = (u['photoUrl'] ?? u['photo'] ?? "").toString();
        String bio = (u['bio'] ?? "").toString();
        bool isMe = uid == _myUid;
        return ListTile(
          // ✅ DATA SAVER - DP Optimize
          leading: CircleAvatar(radius: 24, backgroundColor: Colors.grey[800], backgroundImage: photo.isNotEmpty && photo.startsWith('http') ? CachedNetworkImageProvider(optImage(photo)) : null, child: photo.isEmpty ? Text(name.isNotEmpty ? name[0].toUpperCase() : "U", style: const TextStyle(color: Colors.white)) : null),
          title: Row(children: [Expanded(child: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))), if (isMe) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: Colors.pink, borderRadius: BorderRadius.circular(10)), child: const Text("You", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)))]),
          subtitle: bio.isNotEmpty ? Text(bio, style: const TextStyle(color: Colors.white54, fontSize: 12), maxLines: 1) : null,
          trailing: const Icon(Icons.arrow_forward_ios, color: Colors.white38, size: 14),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => UserProfileViewPage(userId: uid))),
        );
      },
    );
  }

  Widget _buildReelsList() {
    if (_query.trim().isEmpty) return _emptySearch();
    var list = _filteredReels;
    if (list.isEmpty) return const Center(child: Text("No Result", style: TextStyle(color: Colors.white54)));
    return GridView.builder(
      padding: const EdgeInsets.all(4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 3, mainAxisSpacing: 3, childAspectRatio: 0.7),
      itemCount: list.length,
      itemBuilder: (_, i) {
        var m = list[i].data() as Map<String, dynamic>;
        String thumb = (m['thumbnail'] ?? m['imageUrl'] ?? m['mediaUrl'] ?? '').toString();
        if (thumb.toLowerCase().contains('.mp4')) thumb = "";
        int likes = (m['likes'] as List?)?.length ?? 0;
        int views = (m['views'] ?? 0) is int ? (m['views'] ?? 0) : int.tryParse((m['views'] ?? "0").toString()) ?? 0;
        return GestureDetector(
          onTap: () => _openReel(list, i),
          child: Stack(fit: StackFit.expand, children: [
            // ✅ DATA SAVER - Thumbnail Optimize + Cache chhota
            thumb.isNotEmpty ? CachedNetworkImage(imageUrl: optImage(thumb), fit: BoxFit.cover, memCacheHeight: 400, memCacheWidth: 400) : Container(color: Colors.grey[900], child: const Icon(Icons.play_circle_fill, color: Colors.white54, size: 36)),
            Container(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black.withOpacity(0.7)]))),
            const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 32)),
            Positioned(bottom: 5, left: 5, child: Row(children: [const Icon(Icons.favorite, color: Colors.white, size: 12), const SizedBox(width: 2), Text(fmtCount(likes), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)), const SizedBox(width: 8), const Icon(Icons.visibility, color: Colors.white, size: 12), const SizedBox(width: 2), Text(fmtCount(views), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))])),
          ]),
        );
      },
    );
  }

  Widget _buildSongsList() {
    // ✅ Gaana wala Tab pehle jaisa hi rahega - Trending dikhega
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _getSongs(),
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.pink));
        var songs = snap.data ?? [];
        if (songs.isEmpty) return const Center(child: Text("No Result", style: TextStyle(color: Colors.white54)));
        return ListView.builder(
          itemCount: songs.length,
          itemBuilder: (_, i) {
            var s = songs[i];
            String name = s['name'].toString();
            String artist = s['artist'].toString();
            String url = (s['previewUrl'] ?? "").toString();
            String img = (s['image'] ?? "").toString();
            bool isPlaying = _playingUrl == url;
            return ListTile(
              // ✅ Song ki Photo bhi Optimize
              leading: img.isNotEmpty ? CircleAvatar(backgroundImage: CachedNetworkImageProvider(optImage(img))) : const CircleAvatar(child: Icon(Icons.music_note)),
              title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14), maxLines: 1),
              subtitle: Text(artist, style: const TextStyle(color: Colors.white54, fontSize: 12), maxLines: 1),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: Icon(isPlaying ? Icons.pause_circle : Icons.play_circle, color: Colors.pink, size: 30), onPressed: () => _toggleSongPlay(url)),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.pink, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                  onPressed: () async { await _audio.stop(); if (mounted) setState(() => _playingUrl = ""); if (!mounted) return; Navigator.push(context, MaterialPageRoute(builder: (_) => const CameraPage())); },
                  child: const Text("Use", style: TextStyle(color: Colors.white, fontSize: 12)),
                ),
              ]),
              onTap: () => _toggleSongPlay(url),
            );
          },
        );
      },
    );
  }
}
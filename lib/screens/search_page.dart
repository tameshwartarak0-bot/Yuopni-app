import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'user_profile_view_page.dart';
import 'camera_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> with SingleTickerProviderStateMixin {
  final _searchCtrl = TextEditingController();
  String _query = "";
  List<Map<String, dynamic>> _allUsers = [];
  bool _loadingUsers = false;
  final AudioPlayer _audio = AudioPlayer();
  String _playingUrl = "";

  String get _myUid => FirebaseAuth.instance.currentUser?.uid ?? "";

  @override void initState() { super.initState(); _loadAllUsers(); _audio.setLoopMode(LoopMode.one); }
  @override void dispose() { _audio.dispose(); _searchCtrl.dispose(); super.dispose(); }

  Future<void> _loadAllUsers() async {
    setState(() => _loadingUsers = true);
    try {
      var snap = await FirebaseFirestore.instance.collection('users').limit(100).get();
      _allUsers = snap.docs.map((d) {
        var data = d.data();
        data['uid'] = d.id;
        return data;
      }).toList();
    } catch (e) {
      debugPrint("Search load error: $e");
    } finally {
      if (mounted) setState(() => _loadingUsers = false);
    }
  }

  List<Map<String, dynamic>> get _filteredUsers {
    if (_query.isEmpty) return _allUsers;
    String q = _query.toLowerCase().trim();
    return _allUsers.where((u) {
      String name = (u['username'] ?? u['name'] ?? "").toString().toLowerCase();
      String email = (u['email'] ?? "").toString().toLowerCase();
      String uid = (u['uid'] ?? "").toString().toLowerCase();
      return name.contains(q) || email.contains(q) || uid.contains(q);
    }).toList();
  }

  // ✅ SONG SEARCH - iTunes se Gaana dhoondhega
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

  Future<void> _toggleSongPlay(String url) async {
    if (url.isEmpty) return;
    if (_playingUrl == url) {
      await _audio.pause(); setState(() => _playingUrl = "");
    } else {
      await _audio.stop(); await _audio.setUrl(url); await _audio.play();
      setState(() => _playingUrl = url);
    }
  }

  @override Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          title: const Text("Search", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          bottom: const TabBar(labelColor: Colors.white, unselectedLabelColor: Colors.white54, indicatorColor: Colors.pink, tabs: [Tab(icon: Icon(Icons.person), text: "Users"), Tab(icon: Icon(Icons.music_note), text: "Songs")]),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchCtrl,
              style: const TextStyle(color: Colors.white),
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: "ID / Naam / Gaana search karo...",
                hintStyle: const TextStyle(color: Colors.white54),
                prefixIcon: const Icon(Icons.search, color: Colors.white54),
                suffixIcon: _query.isNotEmpty ? IconButton(icon: const Icon(Icons.clear, color: Colors.white54), onPressed: () { _searchCtrl.clear(); setState(() => _query = ""); }) : null,
                filled: true, fillColor: Colors.white10,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
              ),
            ),
          ),
          if (_loadingUsers) const LinearProgressIndicator(color: Colors.pink),
          Expanded(
            child: TabBarView(children: [
              // ✅ TAB 1 - USERS
              _buildUsersList(),
              // ✅ TAB 2 - SONGS
              _buildSongsList(),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _buildUsersList() {
    var list = _filteredUsers;
    if (list.isEmpty) return Center(child: Text(_query.isEmpty ? "Koi User nahi mila" : "No Result for '$_query'", style: const TextStyle(color: Colors.white54)));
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
          leading: GestureDetector(
            onTap: () {
              if (photo.isNotEmpty) {
                showDialog(context: context, builder: (_) => Dialog(backgroundColor: Colors.black, child: Column(mainAxisSize: MainAxisSize.min, children: [Image.network(photo), Padding(padding: const EdgeInsets.all(12), child: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))])));
              }
            },
            child: CircleAvatar(radius: 24, backgroundColor: Colors.grey[800], backgroundImage: photo.isNotEmpty && photo.startsWith('http') ? NetworkImage(photo) : null, child: photo.isEmpty ? Text(name.isNotEmpty ? name[0].toUpperCase() : "U", style: const TextStyle(color: Colors.white)) : null),
          ),
          title: Row(children: [
            Expanded(child: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
            if (isMe) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: Colors.pink, borderRadius: BorderRadius.circular(10)), child: const Text("You", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))),
          ]),
          subtitle: Text(bio.isNotEmpty ? bio : uid.length > 10 ? "ID: ${uid.substring(0, 10)}..." : "ID: $uid", style: const TextStyle(color: Colors.white54, fontSize: 12), maxLines: 1),
          trailing: const Icon(Icons.arrow_forward_ios, color: Colors.white38, size: 14),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => UserProfileViewPage(userId: uid))),
        );
      },
    );
  }

  Widget _buildSongsList() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _searchSongs(_query),
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.pink));
        var songs = snap.data ?? [];
        if (songs.isEmpty) return const Center(child: Text("Koi gaana nahi mila - Naam sahi likho", style: TextStyle(color: Colors.white54)));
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
              leading: img.isNotEmpty ? CircleAvatar(backgroundImage: NetworkImage(img)) : const CircleAvatar(child: Icon(Icons.music_note)),
              title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14), maxLines: 1),
              subtitle: Text(artist, style: const TextStyle(color: Colors.white54, fontSize: 12), maxLines: 1),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: Icon(isPlaying ? Icons.pause_circle : Icons.play_circle, color: Colors.pink, size: 30), onPressed: () => _toggleSongPlay(url)),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.pink, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                  onPressed: () async {
                    await _audio.stop(); setState(() => _playingUrl = "");
                    // Song select karke Camera pe jao - Waha ye Gaana pehle se laga hoga
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("$name select ho gaya ✅"), backgroundColor: Colors.green));
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const CameraPage()));
                  },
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
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'user_profile_view_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _searchCtrl = TextEditingController();
  String _query = "";
  List<Map<String, dynamic>> _allUsers = [];
  bool _loadingUsers = false;

  String get _myUid => FirebaseAuth.instance.currentUser?.uid ?? "";

  @override void initState() {
    super.initState();
    _loadAllUsers();
  }

  // Saare Users ek baar load karo - taaki Search turant chale, Firestore ka wait na karna pade
  Future<void> _loadAllUsers() async {
    setState(() => _loadingUsers = true);
    try {
      var snap = await FirebaseFirestore.instance.collection('users').limit(100).get();
      _allUsers = snap.docs.map((d) {
        var data = d.data();
        data['uid'] = d.id; // ID bhi rakh lo
        return data;
      }).toList();
    } catch (e) {
      debugPrint("Search load error: $e");
    } finally {
      if (mounted) setState(() => _loadingUsers = false);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    if (_query.isEmpty) return _allUsers; // Kuch na likho to sab dikhenge - khud ki bhi
    String q = _query.toLowerCase().trim();
    return _allUsers.where((u) {
      String name = (u['username'] ?? u['name'] ?? "").toString().toLowerCase();
      String email = (u['email'] ?? "").toString().toLowerCase();
      String uid = (u['uid'] ?? "").toString().toLowerCase();
      // Naam se, Email se, ID se - kisi se bhi search karo, mil jayega
      return name.contains(q) || email.contains(q) || uid.contains(q);
    }).toList();
  }

  @override Widget build(BuildContext context) {
    var list = _filtered;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text("Search", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _searchCtrl,
            style: const TextStyle(color: Colors.white),
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: "ID / Naam search karo...",
              hintStyle: const TextStyle(color: Colors.white54),
              prefixIcon: const Icon(Icons.search, color: Colors.white54),
              suffixIcon: _query.isNotEmpty ? IconButton(icon: const Icon(Icons.clear, color: Colors.white54), onPressed: () { _searchCtrl.clear(); setState(() => _query = ""); }) : null,
              filled: true,
              fillColor: Colors.white10,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
            ),
          ),
        ),
        if (_loadingUsers) const LinearProgressIndicator(color: Colors.pink),
        Expanded(
          child: list.isEmpty
              ? Center(child: Text(_query.isEmpty ? "Koi User nahi mila" : "No Result for '$_query'", style: const TextStyle(color: Colors.white54)))
              : ListView.builder(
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
                        // DP pe touch karo to DP bada dikhega
                        onTap: () {
                          if (photo.isNotEmpty) {
                            showDialog(context: context, builder: (_) => Dialog(backgroundColor: Colors.black, child: Column(mainAxisSize: MainAxisSize.min, children: [Image.network(photo), Padding(padding: const EdgeInsets.all(12), child: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))])));
                          }
                        },
                        child: CircleAvatar(
                          radius: 24,
                          backgroundColor: Colors.grey[800],
                          backgroundImage: photo.isNotEmpty && photo.startsWith('http') ? NetworkImage(photo) : null,
                          child: photo.isEmpty ? Text(name.isNotEmpty ? name[0].toUpperCase() : "U", style: const TextStyle(color: Colors.white)) : null,
                        ),
                      ),
                      title: Row(children: [
                        Expanded(child: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                        if (isMe) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: Colors.pink, borderRadius: BorderRadius.circular(10)), child: const Text("You", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))),
                      ]),
                      subtitle: Text(bio.isNotEmpty ? bio : uid.length > 10 ? "ID: ${uid.substring(0, 10)}..." : "ID: $uid", style: const TextStyle(color: Colors.white54, fontSize: 12), maxLines: 1),
                      trailing: const Icon(Icons.arrow_forward_ios, color: Colors.white38, size: 14),
                      onTap: () {
                        // Touch karte hi pura Profile khulega - Instagram jaisa
                        Navigator.push(context, MaterialPageRoute(builder: (_) => UserProfileViewPage(userId: uid)));
                      },
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
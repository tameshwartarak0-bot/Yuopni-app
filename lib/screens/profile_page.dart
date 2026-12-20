import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart' as dio;
import 'reel_page.dart';
import 'login_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  List<Map<String, dynamic>> savedAccounts = [];
  String myDisplayName = "";
  String myPhotoUrl = "";
  bool _loading = true;
  bool _uploading = false;
  final ImagePicker _picker = ImagePicker();

  static const String cloudName = "b7qkm3lk";
  static const String uploadPreset = "yuopni_upload";

  final List<String> avatarUrls = [
    "https://api.dicebear.com/7.x/avataaars/png?seed=1",
    "https://api.dicebear.com/7.x/avataaars/png?seed=2",
    "https://api.dicebear.com/7.x/avataaars/png?seed=3",
    "https://api.dicebear.com/7.x/avataaars/png?seed=4",
    "https://api.dicebear.com/7.x/avataaars/png?seed=5",
    "https://api.dicebear.com/7.x/avataaars/png?seed=6",
    "https://api.dicebear.com/7.x/avataaars/png?seed=7",
    "https://api.dicebear.com/7.x/avataaars/png?seed=8",
  ];

  @override void initState() { super.initState(); _loadProfile(); }

  Future<void> _loadProfile() async {
    var uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    var snap = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    if (snap.exists) {
      var d = snap.data() as Map<String, dynamic>;
      setState(() {
        myDisplayName = (d['username'] ?? d['name'] ?? "demo_me").toString();
        myPhotoUrl = (d['photoUrl'] ?? d['photo'] ?? "").toString();
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
    }
    await _saveCurrentAccount();
    await _loadSavedAccounts();
  }

  Future<void> _showFriendsList() async {
    String? myUid = FirebaseAuth.instance.currentUser?.uid;
    if (myUid == null) return;
    showModalBottomSheet(context: context, backgroundColor: Colors.white, isScrollControlled: true, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (ctx) {
      return DraggableScrollableSheet(initialChildSize: 0.6, maxChildSize: 0.9, minChildSize: 0.4, expand: false, builder: (_, scrollCtrl) {
        return FutureBuilder<QuerySnapshot>(
          future: FirebaseFirestore.instance.collection('follows').where('follower_uid', isEqualTo: myUid).get(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.black));
            var friends = snapshot.data?.docs ?? [];
            if (friends.isEmpty) {
              return Column(children: [const SizedBox(height: 15), Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))), const SizedBox(height: 20), const Text("Friends", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black)), const SizedBox(height: 40), const Icon(Icons.people_outline, size: 60, color: Colors.grey), const SizedBox(height: 10), const Text("Abhi koi friend nahi", style: TextStyle(color: Colors.grey))]);
            }
            return Column(children: [
              const SizedBox(height: 10),
              Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
              const SizedBox(height: 15),
              Text("Friends (${friends.length})", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black)),
              const SizedBox(height: 10),
              Expanded(child: ListView.builder(controller: scrollCtrl, itemCount: friends.length, itemBuilder: (_, i) {
                var f = friends[i].data() as Map<String, dynamic>;
                String fid = (f['following_uid'] ?? "").toString();
                return FutureBuilder<DocumentSnapshot>(
                  future: FirebaseFirestore.instance.collection('users').doc(fid).get(),
                  builder: (_, uSnap) {
                    String name = fid;
                    String photo = "";
                    if (uSnap.hasData && uSnap.data!.exists) {
                      var u = uSnap.data!.data() as Map<String, dynamic>;
                      name = (u['username'] ?? u['name'] ?? fid).toString();
                      photo = (u['photoUrl'] ?? u['photo'] ?? "").toString();
                    }
                    return ListTile(
                      leading: photo.isNotEmpty ? CircleAvatar(backgroundImage: NetworkImage(photo)) : CircleAvatar(backgroundColor: Colors.black, child: Text(name.isNotEmpty ? name[0].toUpperCase() : "U", style: const TextStyle(color: Colors.white))),
                      title: Text(name, style: const TextStyle(color: Colors.black, fontSize: 14)),
                      trailing: ElevatedButton(onPressed: () {}, style: ElevatedButton.styleFrom(backgroundColor: Colors.black, minimumSize: const Size(80, 32)), child: const Text("Message", style: TextStyle(color: Colors.white, fontSize: 12))),
                    );
                  },
                );
              })),
            ]);
          },
        );
      });
    });
  }

  void _showDPOptions() {
    showModalBottomSheet(context: context, backgroundColor: Colors.white, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (ctx) => Container(padding: const EdgeInsets.all(15), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
      const SizedBox(height: 15),
      const Text("Profile Photo", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black)),
      const SizedBox(height: 15),
      ListTile(leading: const Icon(Icons.camera_alt, color: Colors.black), title: const Text("Camera se lo", style: TextStyle(color: Colors.black)), onTap: () { Navigator.pop(ctx); _pickAndUpload(ImageSource.camera); }),
      ListTile(leading: const Icon(Icons.photo_library, color: Colors.black), title: const Text("Gallery se chuno", style: TextStyle(color: Colors.black)), onTap: () { Navigator.pop(ctx); _pickAndUpload(ImageSource.gallery); }),
      ListTile(leading: const Icon(Icons.face, color: Colors.black), title: const Text("Avatar chuno", style: TextStyle(color: Colors.black)), onTap: () { Navigator.pop(ctx); _showAvatarPicker(); }),
      if (myPhotoUrl.isNotEmpty) ListTile(leading: const Icon(Icons.delete, color: Colors.red), title: const Text("Photo hatao", style: TextStyle(color: Colors.red)), onTap: () { Navigator.pop(ctx); _removePhoto(); }),
    ])));
  }

  void _showAvatarPicker() {
    showModalBottomSheet(context: context, backgroundColor: Colors.white, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (ctx) => Container(padding: const EdgeInsets.all(15), height: 300, child: Column(children: [const Text("Avatar Chuno", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black)), const SizedBox(height: 15), Expanded(child: GridView.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 10, mainAxisSpacing: 10), itemCount: avatarUrls.length, itemBuilder: (_, i) => GestureDetector(onTap: () { Navigator.pop(ctx); _updatePhotoUrl(avatarUrls[i]); }, child: CircleAvatar(backgroundImage: NetworkImage(avatarUrls[i])))))])));
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    try {
      setState(() => _uploading = true);
      var xfile = await _picker.pickImage(source: source, imageQuality: 70);
      if (xfile == null) { setState(() => _uploading = false); return; }
      dio.Dio dioClient = dio.Dio();
      dio.FormData formData = dio.FormData.fromMap({'upload_preset': uploadPreset, 'file': await dio.MultipartFile.fromFile(xfile.path)});
      var res = await dioClient.post("https://api.cloudinary.com/v1_1/$cloudName/image/upload", data: formData);
      await _updatePhotoUrl(res.data['secure_url']);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally { if (mounted) setState(() => _uploading = false); }
  }

  Future<void> _updatePhotoUrl(String url) async {
    setState(() => myPhotoUrl = url);
    String uid = FirebaseAuth.instance.currentUser!.uid;
    await FirebaseFirestore.instance.collection('users').doc(uid).set({'photo': url, 'photoUrl': url}, SetOptions(merge: true));
    try { await FirebaseAuth.instance.currentUser!.updatePhotoURL(url); } catch (_) {}
    await _saveCurrentAccount();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("DP update ho gayi ✅"), backgroundColor: Colors.green));
  }

  Future<void> _removePhoto() async {
    setState(() => myPhotoUrl = "");
    String uid = FirebaseAuth.instance.currentUser!.uid;
    await FirebaseFirestore.instance.collection('users').doc(uid).set({'photo': "", 'photoUrl': ""}, SetOptions(merge: true));
    await _saveCurrentAccount();
  }

  Future<void> _editName() async {
    TextEditingController ctrl = TextEditingController(text: myDisplayName);
    showDialog(context: context, builder: (ctx) => AlertDialog(backgroundColor: Colors.white, title: const Text("Name Edit Karo", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)), content: TextField(controller: ctrl, style: const TextStyle(color: Colors.black), decoration: InputDecoration(hintText: "Naya naam", filled: true, fillColor: Colors.grey[100], border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none))), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.black), onPressed: () async { String newName = ctrl.text.trim(); if (newName.length < 2) return; await FirebaseFirestore.instance.collection('users').doc(FirebaseAuth.instance.currentUser!.uid).set({'name': newName, 'username': newName.toLowerCase().replaceAll(" ", "_")}, SetOptions(merge: true)); setState(() => myDisplayName = newName); await _saveCurrentAccount(); if (mounted) Navigator.pop(ctx); }, child: const Text("Save", style: TextStyle(color: Colors.white)))]));
  }

  Future<void> _loadSavedAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    final String? data = prefs.getString('yuopni_saved_accounts');
    if (data != null) setState(() { savedAccounts = List<Map<String, dynamic>>.from(jsonDecode(data)); });
  }

  Future<void> _saveCurrentAccount() async {
    final user = FirebaseAuth.instance.currentUser; if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    String name = myDisplayName.isNotEmpty ? myDisplayName : "User";
    Map<String, dynamic> acc = {'uid': user.uid, 'name': name, 'email': user.email ?? "", 'photo': myPhotoUrl};
    List<Map<String, dynamic>> current = []; String? old = prefs.getString('yuopni_saved_accounts');
    if (old != null) current = List<Map<String, dynamic>>.from(jsonDecode(old));
    current.removeWhere((a) => a['uid'] == user.uid); current.add(acc); savedAccounts = current;
    await prefs.setString('yuopni_saved_accounts', jsonEncode(savedAccounts)); if (mounted) setState(() {});
  }

  Future<void> _removeAccount(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    savedAccounts.removeWhere((a) => a['uid'] == uid);
    await prefs.setString('yuopni_saved_accounts', jsonEncode(savedAccounts)); if (mounted) setState(() {});
  }

  Future<void> _goToLogin({bool isAddAccount = false}) async {
    try { await GoogleSignIn().signOut(); } catch (_) {}
    try { await FirebaseAuth.instance.signOut(); } catch (_) {}
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => LoginPage(isAddAccount: isAddAccount)), (r) => false);
  }

  Future<void> _switchAccountDialog() async {
    await _loadSavedAccounts(); await _saveCurrentAccount();
    if (!mounted) return;
    showModalBottomSheet(context: context, backgroundColor: Colors.white, isScrollControlled: true, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (ctx) => Container(padding: const EdgeInsets.all(15), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
      const SizedBox(height: 15),
      const Text("Switch Account", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black)),
      const SizedBox(height: 10),
      ListTile(leading: myPhotoUrl.isNotEmpty ? CircleAvatar(radius: 22, backgroundImage: NetworkImage(myPhotoUrl)) : CircleAvatar(radius: 22, child: Text(myDisplayName.isNotEmpty ? myDisplayName[0].toUpperCase() : "U")), title: Text(myDisplayName.isNotEmpty ? myDisplayName : "demo_me", style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold)), subtitle: Text(FirebaseAuth.instance.currentUser?.email ?? "", style: const TextStyle(color: Colors.grey, fontSize: 12)), trailing: const Icon(Icons.check_circle, color: Colors.green)),
      const Divider(),
      ...savedAccounts.where((a) => a['uid'] != FirebaseAuth.instance.currentUser?.uid).map((acc) => ListTile(
        leading: acc['photo'] != "" ? CircleAvatar(radius: 22, backgroundImage: NetworkImage(acc['photo'])) : CircleAvatar(radius: 22, child: Text((acc['name'] ?? "U")[0].toUpperCase())),
        title: Text(acc['name'] ?? "", style: const TextStyle(color: Colors.black)),
        subtitle: Text(acc['email'] ?? "", style: const TextStyle(color: Colors.grey, fontSize: 12)),
        trailing: IconButton(icon: const Icon(Icons.delete, size: 20), onPressed: () async { await _removeAccount(acc['uid']); Navigator.pop(ctx); _switchAccountDialog(); }),
        onTap: () async { Navigator.pop(ctx); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("${acc['email']} se login karo"))); _goToLogin(isAddAccount: true); },
      )),
      const SizedBox(height: 6),
      ListTile(leading: const CircleAvatar(backgroundColor: Colors.black12, child: Icon(Icons.add, color: Colors.black)), title: const Text("Add Account / Sign In", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)), subtitle: const Text("Dusre Gmail / Mobile se login karo", style: TextStyle(color: Colors.grey, fontSize: 12)), onTap: () { Navigator.pop(ctx); _goToLogin(isAddAccount: true); }),
      ListTile(leading: const CircleAvatar(backgroundColor: Colors.black12, child: Icon(Icons.person_add, color: Colors.black)), title: const Text("Create New Account / Sign Up", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)), subtitle: const Text("Naye Gmail se naya ID banao", style: TextStyle(color: Colors.grey, fontSize: 12)), onTap: () { Navigator.pop(ctx); _goToLogin(isAddAccount: true); }),
      const SizedBox(height: 10),
      SizedBox(width: double.infinity, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))), child: const Text("Logout", style: TextStyle(color: Colors.white)), onPressed: () async { Navigator.pop(ctx); _goToLogin(isAddAccount: false); })),
      SizedBox(height: MediaQuery.of(ctx).viewInsets.bottom + 10)
    ])));
  }

  List<QueryDocumentSnapshot> _sortDocs(List<QueryDocumentSnapshot> docs) {
    docs.sort((a, b) {
      var da = a.data() as Map<String, dynamic>; var db = b.data() as Map<String, dynamic>;
      Timestamp? ta = da['createdAt'] is Timestamp ? da['createdAt'] : da['timestamp'] is Timestamp ? da['timestamp'] : null;
      Timestamp? tb = db['createdAt'] is Timestamp ? db['createdAt'] : db['timestamp'] is Timestamp ? db['timestamp'] : null;
      if (ta == null && tb == null) return 0; if (ta == null) return 1; if (tb == null) return -1; return tb.compareTo(ta);
    });
    return docs;
  }

  // ✅ FIX 1 - Video ki pehchan ab videoUrl + isVideo se hogi, mediaUrl se nahi
  bool _isVideoDoc(Map<String, dynamic> d) {
    if (d['isVideo'] == true) return true;
    String videoUrl = (d['videoUrl'] ?? '').toString().trim();
    if (videoUrl.isNotEmpty && videoUrl.toLowerCase().contains('.mp4')) return true;
    String type = (d['type'] ?? '').toString();
    if (type == 'reel' || type == 'video') return true;
    // Photo hai to false - chahe mediaUrl me kuch bhi ho
    if (d['isVideo'] == false && type == 'post') return false;
    return false;
  }

  void _openReel(List<QueryDocumentSnapshot> allDocs, int tappedIndex) {
    var videos = allDocs.where((doc) => _isVideoDoc(doc.data() as Map<String, dynamic>)).toList();
    String tappedId = allDocs[tappedIndex].id;
    int correctIndex = videos.indexWhere((doc) => doc.id == tappedId);
    if (correctIndex < 0) correctIndex = 0;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ReelPage(initialIndex: correctIndex, myReels: videos)));
  }

  // ✅ FIX 2 - Photo pe tap karoge to Photo khulegi, Video pe tap karoge to Reel khulega
  void _openPhoto(Map<String, dynamic> data) {
    String img = (data['imageUrl'] ?? data['thumbnail'] ?? data['mediaUrl'] ?? '').toString();
    if (img.toLowerCase().contains('.mp4')) img = (data['mediaUrl'] ?? '').toString();
    String title = (data['title'] ?? '').toString();
    showDialog(context: context, builder: (_) => Dialog(backgroundColor: Colors.black, insetPadding: const EdgeInsets.all(10), child: Column(mainAxisSize: MainAxisSize.min, children: [
      if (img.isNotEmpty && img.startsWith('http')) CachedNetworkImage(imageUrl: img, fit: BoxFit.contain),
      if (title.isNotEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(title, style: const TextStyle(color: Colors.white))),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text("Band karo", style: TextStyle(color: Colors.white))),
    ])));
  }

  Widget _buildReelItem(Map<String, dynamic> data) {
    bool isVideo = _isVideoDoc(data);
    String thumb = (data['thumbnail'] ?? data['imageUrl'] ?? '').toString().trim();
    String mediaUrl = (data['mediaUrl'] ?? data['videoUrl'] ?? '').toString().trim();
    String songName = (data['songName'] ?? '').toString();
    String songUrl = (data['songUrl'] ?? '').toString().trim();
    bool hasSong = isVideo && songName.isNotEmpty && songName != "No Song" && songUrl.isNotEmpty;
    int views = (data['views'] ?? data['views_count'] ?? data['viewsCount'] ?? 0) is int ? (data['views'] ?? data['views_count'] ?? data['viewsCount'] ?? 0) as int : int.tryParse((data['views'] ?? "").toString()) ?? 0;
    // ✅ FIX 3 - Thumbnail me Video ka URL hai to usko Photo mat samjho, khali dikhao
    String displayUrl = thumb;
    if (displayUrl.toLowerCase().contains('.mp4')) displayUrl = "";
    if (displayUrl.isEmpty) displayUrl = mediaUrl;
    if (displayUrl.toLowerCase().contains('.mp4')) displayUrl = "";
    // Photo hai to uska asli URL dikhao
    if (!isVideo) displayUrl = (data['imageUrl'] ?? data['mediaUrl'] ?? '').toString();
    if (displayUrl.toLowerCase().contains('.mp4')) displayUrl = "";

    return Stack(fit: StackFit.expand, children: [
      displayUrl.isNotEmpty ? CachedNetworkImage(imageUrl: displayUrl, fit: BoxFit.cover, placeholder: (_, __) => Container(color: Colors.grey[200], child: const Center(child: CircularProgressIndicator(strokeWidth: 2))), errorWidget: (_, __, ___) => Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.grey[900]!, Colors.black])), child: Center(child: Icon(isVideo ? Icons.play_circle_fill : Icons.photo, color: Colors.white70, size: 36)))) : Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.grey[900]!, Colors.black])), child: Center(child: Icon(isVideo ? Icons.videocam : Icons.photo, color: Colors.white54, size: 30))),
      Positioned(bottom: 0, left: 0, right: 0, child: Container(height: 50, decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.black.withOpacity(0.7), Colors.transparent])))),
      if (isVideo) const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 32)),
      if (hasSong) Positioned(top: 5, right: 5, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.music_note, color: Colors.white, size: 14))),
      Positioned(bottom: 5, left: 5, child: Row(children: [const Icon(Icons.visibility, color: Colors.white, size: 14), const SizedBox(width: 3), Text(_formatViews(views), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))])),
    ]);
  }

  String _formatViews(int views) {
    if (views >= 1000000) return "${(views / 1000000).toStringAsFixed(1)}M";
    if (views >= 1000) return "${(views / 1000).toStringAsFixed(1)}K";
    return views.toString();
  }

  Widget _buildGrid(List<QueryDocumentSnapshot> docs, bool onlyVideos) {
    var list = onlyVideos ? docs.where((doc) => _isVideoDoc(doc.data() as Map<String, dynamic>)).toList() : docs;
    if (list.isEmpty) return Center(child: Text(onlyVideos ? "Abhi koi Reel nahi" : "Abhi koi Post nahi", style: const TextStyle(color: Colors.black)));
    return GridView.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 2, mainAxisSpacing: 2), itemCount: list.length, itemBuilder: (_, i) {
      var d = list[i].data() as Map<String, dynamic>;
      return GestureDetector(onTap: () {
        if (!_isVideoDoc(d)) { _openPhoto(d); return; }
        _openReel(list, i);
      }, child: _buildReelItem(d));
    });
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children: [
            const SizedBox(height: 50),
            Stack(children: [
              GestureDetector(onTap: _showDPOptions, child: Stack(alignment: Alignment.center, children: [CircleAvatar(radius: 50, backgroundColor: Colors.deepOrange, backgroundImage: myPhotoUrl.isNotEmpty && myPhotoUrl.startsWith('http') ? NetworkImage(myPhotoUrl) : null, child: myPhotoUrl.isEmpty ? Text((myDisplayName.isNotEmpty ? myDisplayName[0] : "T").toUpperCase(), style: const TextStyle(fontSize: 35, color: Colors.white)) : null), if (_uploading) const CircleAvatar(radius: 50, backgroundColor: Colors.black54, child: CircularProgressIndicator(color: Colors.white))])),
              Positioned(bottom: 0, right: 0, child: GestureDetector(onTap: _showDPOptions, child: Container(padding: const EdgeInsets.all(6), decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle), child: const Icon(Icons.camera_alt, size: 16, color: Colors.white)))),
              Positioned(bottom: 30, left: 75, child: GestureDetector(onTap: _switchAccountDialog, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.black12)), child: const Icon(Icons.switch_account, size: 16, color: Colors.black)))),
            ]),
            const SizedBox(height: 12),
            _loading ? const CircularProgressIndicator(strokeWidth: 2) : Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text(myDisplayName.isNotEmpty ? myDisplayName : "demo_me", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)), const SizedBox(width: 8), GestureDetector(onTap: _editName, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(20)), child: const Row(children: [Icon(Icons.edit, size: 12, color: Colors.white), SizedBox(width: 4), Text("Edit", style: TextStyle(color: Colors.white, fontSize: 12))])))]),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              ElevatedButton.icon(onPressed: _showFriendsList, icon: const Icon(Icons.people, size: 16), label: const Text("Friends"), style: ElevatedButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)))),
              const SizedBox(width: 12),
              OutlinedButton.icon(onPressed: _editName, icon: const Icon(Icons.edit, size: 16, color: Colors.black), label: const Text("Edit Profile", style: TextStyle(color: Colors.black)), style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.black12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)))),
            ]),
            const SizedBox(height: 15),
            const TabBar(labelColor: Colors.black, unselectedLabelColor: Colors.grey, indicatorColor: Colors.black, tabs: [Tab(icon: Icon(Icons.grid_on), text: "Posts"), Tab(icon: Icon(Icons.video_library), text: "Reels")]),
            const Divider(height: 1),
            Expanded(
              child: TabBarView(children: [
                StreamBuilder<QuerySnapshot>(stream: FirebaseFirestore.instance.collection('posts').where('uid', isEqualTo: FirebaseAuth.instance.currentUser?.uid).snapshots(), builder: (c, snap) {
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Colors.black));
                  return _buildGrid(_sortDocs(snap.data!.docs), false);
                }),
                StreamBuilder<QuerySnapshot>(stream: FirebaseFirestore.instance.collection('posts').where('uid', isEqualTo: FirebaseAuth.instance.currentUser?.uid).snapshots(), builder: (c, snap) {
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Colors.black));
                  return _buildGrid(_sortDocs(snap.data!.docs), true);
                }),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
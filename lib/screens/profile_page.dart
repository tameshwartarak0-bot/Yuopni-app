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
import '../global.dart'; // ✅ DATA SAVER - optImage sab yahi se
import 'reel_page.dart';
import 'login_page.dart';

String fmtCount(int n) {
  if (n >= 1000000) return "${(n / 1000000).toStringAsFixed(1)}M";
  if (n >= 1000) return "${(n / 1000).toStringAsFixed(1)}K";
  return "$n";
}

int _toInt(dynamic v) => int.tryParse(v.toString()) ?? 0;

class ProfilePage extends StatefulWidget {
  final String? userId;
  const ProfilePage({super.key, this.userId});
  @override State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  List<Map<String, dynamic>> savedAccounts = [];
  String myDisplayName = "";
  String myPhotoUrl = "";
  bool _loading = true;
  bool _uploading = false;
  bool _isFollowing = false;
  int _followers = 0, _following = 0;
  int _totalLikes = 0, _totalViews = 0;
  final ImagePicker _picker = ImagePicker();

  static const String cloudName = "b7qkm3lk";
  static const String uploadPreset = "yuopni_upload";

  String get _profileUid => widget.userId ?? FirebaseAuth.instance.currentUser?.uid ?? "";
  bool get _isMyProfile => widget.userId == null || widget.userId == FirebaseAuth.instance.currentUser?.uid;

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

  @override void initState() { super.initState(); _loadProfile(); _loadFollowCounts(); _loadTotalCounts(); }

  Future<void> _loadProfile() async {
    if (_profileUid.isEmpty) return;
    var snap = await FirebaseFirestore.instance.collection('users').doc(_profileUid).get();
    if (snap.exists) {
      var d = snap.data() as Map<String, dynamic>;
      if (mounted) setState(() {
        myDisplayName = (d['username'] ?? d['name'] ?? "demo_me").toString();
        myPhotoUrl = (d['photoUrl'] ?? d['photo'] ?? "").toString();
        _loading = false;
      });
    } else {
      if (mounted) setState(() => _loading = false);
    }
    if (_isMyProfile) { await _saveCurrentAccount(); await _loadSavedAccounts(); }
    var me = FirebaseAuth.instance.currentUser?.uid;
    if (me != null && !_isMyProfile) {
      var f = await FirebaseFirestore.instance.collection('follows').where('follower_uid', isEqualTo: me).where('following_uid', isEqualTo: _profileUid).get();
      if (mounted) setState(() => _isFollowing = f.docs.isNotEmpty);
    }
  }

  Future<void> _loadFollowCounts() async {
    if (_profileUid.isEmpty) return;
    var a = await FirebaseFirestore.instance.collection('follows').where('following_uid', isEqualTo: _profileUid).get();
    var b = await FirebaseFirestore.instance.collection('follows').where('follower_uid', isEqualTo: _profileUid).get();
    if (mounted) setState(() { _followers = a.docs.length; _following = b.docs.length; });
  }

  Future<void> _loadTotalCounts() async {
    if (_profileUid.isEmpty) return;
    var snap = await FirebaseFirestore.instance.collection('posts').where('userId', isEqualTo: _profileUid).get();
    int l = 0, v = 0;
    for (var d in snap.docs) {
      var m = d.data() as Map<String, dynamic>;
      l += (m['likes'] as List?)?.length ?? 0;
      v += _toInt(m['views']);
    }
    if (mounted) setState(() { _totalLikes = l; _totalViews = v; });
  }

  Future<void> _toggleFollow() async {
    var me = FirebaseAuth.instance.currentUser;
    if (me == null) { Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginPage())); return; }
    var q = await FirebaseFirestore.instance.collection('follows').where('follower_uid', isEqualTo: me.uid).where('following_uid', isEqualTo: _profileUid).get();
    if (q.docs.isNotEmpty) {
      for (var d in q.docs) await d.reference.delete();
      if (mounted) setState(() { _isFollowing = false; _followers--; });
    } else {
      await FirebaseFirestore.instance.collection('follows').add({'follower_uid': me.uid, 'following_uid': _profileUid, 'createdAt': FieldValue.serverTimestamp()});
      if (mounted) setState(() { _isFollowing = true; _followers++; });
      sendNotification(toUserId: _profileUid, type: 'follow', postId: '');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Follow kar diya ✅"), backgroundColor: Colors.green));
    }
  }

  Future<void> _showFriendsList() async {
    String? myUid = _profileUid;
    if (myUid.isEmpty) return;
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
                    String name = fid; String photo = "";
                    if (uSnap.hasData && uSnap.data!.exists) {
                      var u = uSnap.data!.data() as Map<String, dynamic>;
                      name = (u['username'] ?? u['name'] ?? fid).toString();
                      photo = (u['photoUrl'] ?? u['photo'] ?? "").toString();
                    }
                    return ListTile(
                      // ✅ DATA SAVER - Friends ki DP bhi Optimize
                      leading: photo.isNotEmpty ? CircleAvatar(backgroundImage: CachedNetworkImageProvider(optImage(photo))) : CircleAvatar(backgroundColor: Colors.black, child: Text(name.isNotEmpty ? name[0].toUpperCase() : "U", style: const TextStyle(color: Colors.white))),
                      title: Text(name, style: const TextStyle(color: Colors.black, fontSize: 14)),
                      onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => ProfilePage(userId: fid))); },
                      trailing: ElevatedButton(onPressed: () { Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("$name ko Message karo - Chat Page se"))); }, style: ElevatedButton.styleFrom(backgroundColor: Colors.black, minimumSize: const Size(80, 32)), child: const Text("Message", style: TextStyle(color: Colors.white, fontSize: 12))),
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
    if (!_isMyProfile) return;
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
    showModalBottomSheet(context: context, backgroundColor: Colors.white, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (ctx) => Container(padding: const EdgeInsets.all(15), height: 300, child: Column(children: [const Text("Avatar Chuno", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black)), const SizedBox(height: 15), Expanded(child: GridView.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 10, mainAxisSpacing: 10), itemCount: avatarUrls.length, itemBuilder: (_, i) => GestureDetector(onTap: () { Navigator.pop(ctx); _updatePhotoUrl(avatarUrls[i]); }, child: CircleAvatar(backgroundImage: CachedNetworkImageProvider(avatarUrls[i])))))])));
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    try {
      setState(() => _uploading = true);
      var xfile = await _picker.pickImage(source: source, imageQuality: 70);
      if (xfile == null) { if (mounted) setState(() => _uploading = false); return; }
      dio.Dio dioClient = dio.Dio();
      dio.FormData formData = dio.FormData.fromMap({'upload_preset': uploadPreset, 'file': await dio.MultipartFile.fromFile(xfile.path)});
      var res = await dioClient.post("https://api.cloudinary.com/v1_1/$cloudName/image/upload", data: formData);
      await _updatePhotoUrl(res.data['secure_url']);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally { if (mounted) setState(() => _uploading = false); }
  }

  Future<void> _updatePhotoUrl(String url) async {
    if (mounted) setState(() => myPhotoUrl = url);
    String uid = FirebaseAuth.instance.currentUser!.uid;
    await FirebaseFirestore.instance.collection('users').doc(uid).set({'photo': url, 'photoUrl': url}, SetOptions(merge: true));
    try { await FirebaseAuth.instance.currentUser!.updatePhotoURL(url); } catch (_) {}
    await _saveCurrentAccount();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("DP update ho gayi ✅"), backgroundColor: Colors.green));
  }

  Future<void> _removePhoto() async {
    if (mounted) setState(() => myPhotoUrl = "");
    String uid = FirebaseAuth.instance.currentUser!.uid;
    await FirebaseFirestore.instance.collection('users').doc(uid).set({'photo': "", 'photoUrl': ""}, SetOptions(merge: true));
    await _saveCurrentAccount();
  }

  Future<void> _editName() async {
    if (!_isMyProfile) return;
    TextEditingController ctrl = TextEditingController(text: myDisplayName);
    showDialog(context: context, builder: (ctx) => AlertDialog(backgroundColor: Colors.white, title: const Text("Name Edit Karo", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)), content: TextField(controller: ctrl, style: const TextStyle(color: Colors.black), decoration: InputDecoration(hintText: "Naya naam", filled: true, fillColor: Colors.grey[100], border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none))), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.black), onPressed: () async { String newName = ctrl.text.trim(); if (newName.length < 2) return; await FirebaseFirestore.instance.collection('users').doc(FirebaseAuth.instance.currentUser!.uid).set({'name': newName, 'username': newName.toLowerCase().replaceAll(" ", "_")}, SetOptions(merge: true)); if (mounted) setState(() => myDisplayName = newName); await _saveCurrentAccount(); if (mounted) Navigator.pop(ctx); }, child: const Text("Save", style: TextStyle(color: Colors.white)))]));
  }

  Future<void> _loadSavedAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    final String? data = prefs.getString('yuopni_saved_accounts');
    if (data != null && mounted) setState(() { savedAccounts = List<Map<String, dynamic>>.from(jsonDecode(data)); });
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
      // ✅ DATA SAVER
      ListTile(leading: myPhotoUrl.isNotEmpty ? CircleAvatar(radius: 22, backgroundImage: CachedNetworkImageProvider(optImage(myPhotoUrl))) : CircleAvatar(radius: 22, child: Text(myDisplayName.isNotEmpty ? myDisplayName[0].toUpperCase() : "U")), title: Text(myDisplayName.isNotEmpty ? myDisplayName : "demo_me", style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold)), subtitle: Text(FirebaseAuth.instance.currentUser?.email ?? "", style: const TextStyle(color: Colors.grey, fontSize: 12)), trailing: const Icon(Icons.check_circle, color: Colors.green)),
      const Divider(),
      ...savedAccounts.where((a) => a['uid'] != FirebaseAuth.instance.currentUser?.uid).map((acc) => ListTile(
        leading: acc['photo'] != "" ? CircleAvatar(radius: 22, backgroundImage: CachedNetworkImageProvider(optImage(acc['photo']))) : CircleAvatar(radius: 22, child: Text((acc['name'] ?? "U")[0].toUpperCase())),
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

  bool _isVideoDoc(Map<String, dynamic> d) {
    if (d['isVideo'] == true) return true;
    String videoUrl = (d['videoUrl'] ?? '').toString().trim();
    if (videoUrl.isNotEmpty && videoUrl.toLowerCase().contains('.mp4')) return true;
    String type = (d['type'] ?? '').toString();
    if (type == 'reel' || type == 'video') return true;
    if (d['isVideo'] == false && type == 'post') return false;
    return false;
  }

  void _openReel(List<QueryDocumentSnapshot> visibleDocs, int tappedVisibleIndex) {
    // ✅ FIX - visibleDocs me jo dikh raha hai, usi me se sahi Reel nikalo
    // Pehle allDocs + filter karke index gadbad ho raha tha
    var videos = visibleDocs.where((doc) => _isVideoDoc(doc.data() as Map<String, dynamic>)).toList();
    // Agar visible list pehle se sirf Video ki hai, to tapped index hi sahi hai
    // Agar visible list me Photo + Video dono hain, to tapped doc ki ID se dhoondho
    String tappedId = visibleDocs[tappedVisibleIndex].id;
    int correctIndex = videos.indexWhere((doc) => doc.id == tappedId);
    if (correctIndex < 0) correctIndex = 0;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ReelPage(initialIndex: correctIndex, myReels: videos)));
  }

  void _openPhoto(Map<String, dynamic> data, String docId) {
    String img = (data['imageUrl'] ?? data['thumbnail'] ?? data['mediaUrl'] ?? '').toString();
    if (img.toLowerCase().contains('.mp4')) img = (data['mediaUrl'] ?? '').toString();
    String title = (data['title'] ?? '').toString();
    int likes = (data['likes'] as List?)?.length ?? 0;
    int views = _toInt(data['views']);
    showDialog(context: context, builder: (_) => Dialog(backgroundColor: Colors.black, insetPadding: const EdgeInsets.all(10), child: Column(mainAxisSize: MainAxisSize.min, children: [
      // ✅ DATA SAVER - Photo Dialog me bhi Optimize
      if (img.isNotEmpty && img.startsWith('http')) CachedNetworkImage(imageUrl: optImage(img), fit: BoxFit.contain),
      if (title.isNotEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(title, style: const TextStyle(color: Colors.white))),
      Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.favorite, color: Colors.red, size: 16), const SizedBox(width: 4), Text(fmtCount(likes), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        const SizedBox(width: 16), const Icon(Icons.visibility, color: Colors.white, size: 16), const SizedBox(width: 4), Text(fmtCount(views), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        const SizedBox(width: 16), const Icon(Icons.comment, color: Colors.white, size: 16), const SizedBox(width: 4),
        StreamBuilder<QuerySnapshot>(stream: FirebaseFirestore.instance.collection('posts').doc(docId).collection('comments').snapshots(), builder: (_, s) => Text(fmtCount(s.hasData ? s.data!.docs.length : 0), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
      ])),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text("Band karo", style: TextStyle(color: Colors.white))),
    ])));
  }

  Widget _buildReelItem(Map<String, dynamic> data, String docId) {
    bool isVideo = _isVideoDoc(data);
    String thumb = (data['thumbnail'] ?? data['imageUrl'] ?? '').toString().trim();
    String mediaUrl = (data['mediaUrl'] ?? data['videoUrl'] ?? '').toString().trim();
    String songName = (data['songName'] ?? '').toString();
    String songUrl = (data['songUrl'] ?? '').toString().trim();
    bool hasSong = isVideo && songName.isNotEmpty && songName != "No Song" && songUrl.isNotEmpty;
    int views = _toInt(data['views']);
    int likes = (data['likes'] as List?)?.length ?? 0;
    String displayUrl = thumb;
    if (displayUrl.toLowerCase().contains('.mp4')) displayUrl = "";
    if (displayUrl.isEmpty) displayUrl = mediaUrl;
    if (displayUrl.toLowerCase().contains('.mp4')) displayUrl = "";
    if (!isVideo) displayUrl = (data['imageUrl'] ?? data['mediaUrl'] ?? '').toString();
    if (displayUrl.toLowerCase().contains('.mp4')) displayUrl = "";

    return Stack(fit: StackFit.expand, children: [
      // ✅ DATA SAVER - Grid Thumbnail bhi Optimize + Cache chhota rakha
      displayUrl.isNotEmpty ? CachedNetworkImage(imageUrl: optImage(displayUrl), fit: BoxFit.cover, memCacheHeight: 400, memCacheWidth: 400, placeholder: (_, __) => Container(color: Colors.grey[200], child: const Center(child: CircularProgressIndicator(strokeWidth: 2))), errorWidget: (_, __, ___) => Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.grey[900]!, Colors.black])), child: Center(child: Icon(isVideo ? Icons.play_circle_fill : Icons.photo, color: Colors.white70, size: 36)))) : Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.grey[900]!, Colors.black])), child: Center(child: Icon(isVideo ? Icons.videocam : Icons.photo, color: Colors.white54, size: 30))),
      Positioned(bottom: 0, left: 0, right: 0, child: Container(height: 50, decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.black.withOpacity(0.7), Colors.transparent])))),
      if (isVideo) const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 32)),
      if (hasSong) Positioned(top: 5, right: 5, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.music_note, color: Colors.white, size: 14))),
      Positioned(bottom: 5, left: 5, right: 5, child: Row(children: [
        const Icon(Icons.favorite, color: Colors.white, size: 13), const SizedBox(width: 2), Text(fmtCount(likes), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
        const SizedBox(width: 8), const Icon(Icons.visibility, color: Colors.white, size: 13), const SizedBox(width: 2), Text(fmtCount(views), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
        const Spacer(),
        StreamBuilder<QuerySnapshot>(stream: FirebaseFirestore.instance.collection('posts').doc(docId).collection('comments').snapshots(), builder: (_, s) => Row(children: [const Icon(Icons.comment, color: Colors.white, size: 13), const SizedBox(width: 2), Text(fmtCount(s.hasData ? s.data!.docs.length : 0), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))])),
      ])),
    ]);
  }

  Widget _buildGrid(List<QueryDocumentSnapshot> docs, bool onlyVideos) {
    var list = onlyVideos ? docs.where((doc) => _isVideoDoc(doc.data() as Map<String, dynamic>)).toList() : docs;
    if (list.isEmpty) return Center(child: Text(onlyVideos ? "Abhi koi Reel nahi" : "Abhi koi Post nahi", style: const TextStyle(color: Colors.black)));
    return GridView.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 2, mainAxisSpacing: 2), itemCount: list.length, itemBuilder: (_, i) {
      var d = list[i].data() as Map<String, dynamic>;
      return GestureDetector(onTap: () {
        if (!_isVideoDoc(d)) { _openPhoto(d, list[i].id); return; }
        _openReel(list, i);
      }, child: _buildReelItem(d, list[i].id));
    });
  }

  Stream<QuerySnapshot> _myPostsStream() {
    return FirebaseFirestore.instance.collection('posts').where('userId', isEqualTo: _profileUid).snapshots();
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
              GestureDetector(onTap: _showDPOptions, child: Stack(alignment: Alignment.center, children: [CircleAvatar(radius: 50, backgroundColor: Colors.deepOrange, backgroundImage: myPhotoUrl.isNotEmpty && myPhotoUrl.startsWith('http') ? CachedNetworkImageProvider(optImage(myPhotoUrl)) : null, child: myPhotoUrl.isEmpty ? Text((myDisplayName.isNotEmpty ? myDisplayName[0] : "T").toUpperCase(), style: const TextStyle(fontSize: 35, color: Colors.white)) : null), if (_uploading) const CircleAvatar(radius: 50, backgroundColor: Colors.black54, child: CircularProgressIndicator(color: Colors.white))])),
              Positioned(bottom: 0, right: 0, child: GestureDetector(onTap: _showDPOptions, child: Container(padding: const EdgeInsets.all(6), decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle), child: const Icon(Icons.camera_alt, size: 16, color: Colors.white)))),
              if (_isMyProfile) Positioned(bottom: 30, left: 75, child: GestureDetector(onTap: _switchAccountDialog, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.black12)), child: const Icon(Icons.switch_account, size: 16, color: Colors.black)))),
            ]),
            const SizedBox(height: 12),
            _loading ? const CircularProgressIndicator(strokeWidth: 2) : Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text(myDisplayName.isNotEmpty ? myDisplayName : "demo_me", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)), const SizedBox(width: 8), if (_isMyProfile) GestureDetector(onTap: _editName, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(20)), child: const Row(children: [Icon(Icons.edit, size: 12, color: Colors.white), SizedBox(width: 4), Text("Edit", style: TextStyle(color: Colors.white, fontSize: 12))])))]),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              GestureDetector(onTap: _showFriendsList, child: Text("$_followers Followers", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black))),
              const Text("  •  ", style: TextStyle(color: Colors.grey)),
              Text("$_following Following", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
            ]),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.favorite, color: Colors.red, size: 16), const SizedBox(width: 4), Text("${fmtCount(_totalLikes)} Likes", style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(width: 16), const Icon(Icons.visibility, color: Colors.black, size: 16), const SizedBox(width: 4), Text("${fmtCount(_totalViews)} Views", style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13)),
            ]),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (_isMyProfile) ...[
                ElevatedButton.icon(onPressed: _showFriendsList, icon: const Icon(Icons.people, size: 16), label: const Text("Friends"), style: ElevatedButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)))),
                const SizedBox(width: 12),
                OutlinedButton.icon(onPressed: _editName, icon: const Icon(Icons.edit, size: 16, color: Colors.black), label: const Text("Edit Profile", style: TextStyle(color: Colors.black)), style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.black12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)))),
              ] else ...[
                ElevatedButton(onPressed: _toggleFollow, style: ElevatedButton.styleFrom(backgroundColor: _isFollowing ? Colors.grey[300] : Colors.black, foregroundColor: _isFollowing ? Colors.black : Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))), child: Text(_isFollowing ? "Following ✅" : "Follow")),
                const SizedBox(width: 12),
                OutlinedButton(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Message Page se Chat karo"))), child: const Text("Message", style: TextStyle(color: Colors.black))),
              ],
            ]),
            const SizedBox(height: 15),
            const TabBar(labelColor: Colors.black, unselectedLabelColor: Colors.grey, indicatorColor: Colors.black, tabs: [Tab(icon: Icon(Icons.grid_on), text: "Posts"), Tab(icon: Icon(Icons.video_library), text: "Reels")]),
            const Divider(height: 1),
            Expanded(
              child: TabBarView(children: [
                StreamBuilder<QuerySnapshot>(stream: _myPostsStream(), builder: (c, snap) {
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Colors.black));
                  return _buildGrid(_sortDocs(snap.data!.docs), false);
                }),
                StreamBuilder<QuerySnapshot>(stream: _myPostsStream(), builder: (c, snap) {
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
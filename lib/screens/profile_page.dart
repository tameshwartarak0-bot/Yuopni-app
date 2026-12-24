import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart' as dio;
import '../global.dart';
import '../widgets/profile_header.dart';
import '../widgets/profile_grid.dart';
import '../widgets/profile_sheets.dart';
import 'reel_page.dart' hide fmtCount;
import 'login_page.dart';

class ProfilePage extends StatefulWidget {
  final String? userId;
  const ProfilePage({super.key, this.userId});
  @override State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  List<Map<String, dynamic>> savedAccounts = [];
  String myDisplayName = "", myPhotoUrl = "";
  bool _loading = true, _uploading = false, _isFollowing = false;
  int _followers = 0, _following = 0;
  final ImagePicker _picker = ImagePicker();
  static const String cloudName = "b7qkm3lk";
  static const String uploadPreset = "yuopni_upload";
  String get _profileUid => widget.userId ?? FirebaseAuth.instance.currentUser?.uid ?? "";
  bool get _isMyProfile => widget.userId == null || widget.userId == FirebaseAuth.instance.currentUser?.uid;
  final List<String> avatarUrls = List.generate(8, (i) => "https://api.dicebear.com/7.x/avataaars/png?seed=${i + 1}");

  @override void initState() { super.initState(); _loadProfile(); _loadFollowCounts(); }

  Future<void> _loadProfile() async {
    if (_profileUid.isEmpty) return;
    var snap = await FirebaseFirestore.instance.collection('users').doc(_profileUid).get();
    if (snap.exists) {
      var d = snap.data() as Map<String, dynamic>;
      if (mounted) setState(() { myDisplayName = (d['username'] ?? d['name'] ?? "demo_me").toString(); myPhotoUrl = (d['photoUrl'] ?? d['photo'] ?? "").toString(); _loading = false; });
    } else if (mounted) setState(() => _loading = false);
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

  // ✅ Posts khali fix - userId / uid / ownerId teeno se filter
  List<QueryDocumentSnapshot> _filterMine(List<QueryDocumentSnapshot> docs) => docs.where((d) {
    var m = d.data() as Map<String, dynamic>;
    return (m['userId'] ?? m['uid'] ?? m['ownerId'] ?? '').toString() == _profileUid;
  }).toList();

  List<QueryDocumentSnapshot> _sortDocs(List<QueryDocumentSnapshot> docs) {
    docs.sort((a, b) {
      var da = a.data() as Map<String, dynamic>; var db = b.data() as Map<String, dynamic>;
      Timestamp? ta = da['createdAt'] is Timestamp ? da['createdAt'] : null;
      Timestamp? tb = db['createdAt'] is Timestamp ? db['createdAt'] : null;
      if (ta == null && tb == null) return 0; if (ta == null) return 1; if (tb == null) return -1; return tb.compareTo(ta);
    });
    return docs;
  }

  void _openReel(List<QueryDocumentSnapshot> visibleDocs, int tappedVisibleIndex) {
    var videos = visibleDocs.where((doc) => isVideoDoc(doc.data() as Map<String, dynamic>)).toList();
    int correctIndex = videos.indexWhere((doc) => doc.id == visibleDocs[tappedVisibleIndex].id);
    if (correctIndex < 0) correctIndex = 0;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ReelPage(initialIndex: correctIndex, myReels: videos)));
  }

  void _openPhoto(Map<String, dynamic> data, String docId) {
    String img = (data['imageUrl'] ?? data['thumbnail'] ?? data['mediaUrl'] ?? '').toString();
    if (img.toLowerCase().contains('.mp4')) img = (data['mediaUrl'] ?? '').toString();
    String title = (data['title'] ?? '').toString();
    int likes = (data['likes'] as List?)?.length ?? 0;
    int views = toInt(data['views']);
    showDialog(context: context, builder: (_) => Dialog(backgroundColor: Colors.black, insetPadding: const EdgeInsets.all(10), child: Column(mainAxisSize: MainAxisSize.min, children: [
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

  // --- Sheets wale calls - Ab sirf 1-1 line ke ---
  void _showDPOptions() {
    if (!_isMyProfile) return;
    ProfileSheets.showDPOptions(context, hasPhoto: myPhotoUrl.isNotEmpty, onCamera: () => _pickAndUpload(ImageSource.camera), onGallery: () => _pickAndUpload(ImageSource.gallery), onAvatar: _showAvatarPicker, onRemove: _removePhoto);
  }
  void _showAvatarPicker() => ProfileSheets.showAvatarPicker(context, avatars: avatarUrls, onPick: _updatePhotoUrl);
  void _showFriendsList() => ProfileSheets.showFriendsList(context, uid: _profileUid, onTapFriend: (fid, name) => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfilePage(userId: fid))));
  void _editName() {
    if (!_isMyProfile) return;
    ProfileSheets.showEditName(context, oldName: myDisplayName, onSave: (n) async {
      await FirebaseFirestore.instance.collection('users').doc(FirebaseAuth.instance.currentUser!.uid).set({'name': n, 'username': n.toLowerCase().replaceAll(" ", "_")}, SetOptions(merge: true));
      if (mounted) setState(() => myDisplayName = n);
      await _saveCurrentAccount();
    });
  }
  Future<void> _switchAccountDialog() async {
    await _loadSavedAccounts(); await _saveCurrentAccount(); if (!mounted) return;
    ProfileSheets.showSwitchAccount(context, myPhoto: myPhotoUrl, myName: myDisplayName, myEmail: FirebaseAuth.instance.currentUser?.email ?? "", myUid: FirebaseAuth.instance.currentUser?.uid ?? "", savedAccounts: savedAccounts, onRemoveAccount: (uid) async { await _removeAccount(uid); await _switchAccountDialog(); }, onTapAccount: (acc) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("${acc['email']} se login karo"))); _goToLogin(isAddAccount: true); }, onAddAccount: () => _goToLogin(isAddAccount: true), onLogout: () => _goToLogin(isAddAccount: false));
  }

  // --- Upload / Account Logic ---
  Future<void> _pickAndUpload(ImageSource source) async {
    try {
      setState(() => _uploading = true);
      var xfile = await _picker.pickImage(source: source, imageQuality: 70);
      if (xfile == null) { if (mounted) setState(() => _uploading = false); return; }
      dio.Dio dioClient = dio.Dio();
      dio.FormData formData = dio.FormData.fromMap({'upload_preset': uploadPreset, 'file': await dio.MultipartFile.fromFile(xfile.path)});
      var res = await dioClient.post("https://api.cloudinary.com/v1_1/$cloudName/image/upload", data: formData);
      await _updatePhotoUrl(res.data['secure_url']);
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e"))); }
    finally { if (mounted) setState(() => _uploading = false); }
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
  Future<void> _loadSavedAccounts() async { final prefs = await SharedPreferences.getInstance(); final String? data = prefs.getString('yuopni_saved_accounts'); if (data != null && mounted) setState(() { savedAccounts = List<Map<String, dynamic>>.from(jsonDecode(data)); }); }
  Future<void> _saveCurrentAccount() async {
    final user = FirebaseAuth.instance.currentUser; if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic> acc = {'uid': user.uid, 'name': myDisplayName.isNotEmpty ? myDisplayName : "User", 'email': user.email ?? "", 'photo': myPhotoUrl};
    List<Map<String, dynamic>> current = []; String? old = prefs.getString('yuopni_saved_accounts');
    if (old != null) current = List<Map<String, dynamic>>.from(jsonDecode(old));
    current.removeWhere((a) => a['uid'] == user.uid); current.add(acc); savedAccounts = current;
    await prefs.setString('yuopni_saved_accounts', jsonEncode(savedAccounts)); if (mounted) setState(() {});
  }
  Future<void> _removeAccount(String uid) async { final prefs = await SharedPreferences.getInstance(); savedAccounts.removeWhere((a) => a['uid'] == uid); await prefs.setString('yuopni_saved_accounts', jsonEncode(savedAccounts)); if (mounted) setState(() {}); }
  Future<void> _goToLogin({bool isAddAccount = false}) async { try { await GoogleSignIn().signOut(); } catch (_) {} try { await FirebaseAuth.instance.signOut(); } catch (_) {} if (!mounted) return; Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => LoginPage(isAddAccount: isAddAccount)), (r) => false); }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(length: 2, child: Scaffold(backgroundColor: Colors.white, body: Column(children: [
      ProfileHeader(photoUrl: myPhotoUrl, displayName: myDisplayName, loading: _loading, uploading: _uploading, isMyProfile: _isMyProfile, isFollowing: _isFollowing, followers: _followers, following: _following, onDpTap: _showDPOptions, onEditName: _editName, onFriends: _showFriendsList, onToggleFollow: _toggleFollow, onSwitchAccount: _switchAccountDialog),
      const TabBar(labelColor: Colors.black, unselectedLabelColor: Colors.grey, indicatorColor: Colors.black, tabs: [Tab(icon: Icon(Icons.grid_on), text: "Posts"), Tab(icon: Icon(Icons.video_library), text: "Reels")]),
      const Divider(height: 1),
      Expanded(child: TabBarView(children: [
        StreamBuilder<QuerySnapshot>(stream: FirebaseFirestore.instance.collection('posts').snapshots(), builder: (c, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Colors.black));
          return ProfileGrid(docs: _sortDocs(_filterMine(snap.data!.docs)), onlyVideos: false, onPhoto: _openPhoto, onReel: _openReel);
        }),
        StreamBuilder<QuerySnapshot>(stream: FirebaseFirestore.instance.collection('posts').snapshots(), builder: (c, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Colors.black));
          return ProfileGrid(docs: _sortDocs(_filterMine(snap.data!.docs)), onlyVideos: true, onPhoto: _openPhoto, onReel: _openReel);
        }),
      ])),
    ])));
  }
}
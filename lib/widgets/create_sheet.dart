import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../global.dart';

class ProfileSheets {
  static const _shape = RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20)));
  static Widget _handle() => Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10)));

  // 1. DP Options - Camera / Gallery / Avatar / Remove
  static void showDPOptions(BuildContext context, {required bool hasPhoto, required VoidCallback onCamera, required VoidCallback onGallery, required VoidCallback onAvatar, required VoidCallback onRemove}) {
    showModalBottomSheet(context: context, backgroundColor: Colors.white, shape: _shape, builder: (ctx) => Container(padding: const EdgeInsets.all(15), child: Column(mainAxisSize: MainAxisSize.min, children: [
      _handle(), const SizedBox(height: 15),
      const Text("Profile Photo", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black)), const SizedBox(height: 15),
      ListTile(leading: const Icon(Icons.camera_alt, color: Colors.black), title: const Text("Camera se lo", style: TextStyle(color: Colors.black)), onTap: () { Navigator.pop(ctx); onCamera(); }),
      ListTile(leading: const Icon(Icons.photo_library, color: Colors.black), title: const Text("Gallery se chuno", style: TextStyle(color: Colors.black)), onTap: () { Navigator.pop(ctx); onGallery(); }),
      ListTile(leading: const Icon(Icons.face, color: Colors.black), title: const Text("Avatar chuno", style: TextStyle(color: Colors.black)), onTap: () { Navigator.pop(ctx); onAvatar(); }),
      if (hasPhoto) ListTile(leading: const Icon(Icons.delete, color: Colors.red), title: const Text("Photo hatao", style: TextStyle(color: Colors.red)), onTap: () { Navigator.pop(ctx); onRemove(); }),
    ])));
  }

  // 2. Avatar Picker
  static void showAvatarPicker(BuildContext context, {required List<String> avatars, required Function(String) onPick}) {
    showModalBottomSheet(context: context, backgroundColor: Colors.white, shape: _shape, builder: (ctx) => Container(padding: const EdgeInsets.all(15), height: 300, child: Column(children: [
      const Text("Avatar Chuno", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black)), const SizedBox(height: 15),
      Expanded(child: GridView.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 10, mainAxisSpacing: 10), itemCount: avatars.length, itemBuilder: (_, i) => GestureDetector(onTap: () { Navigator.pop(ctx); onPick(avatars[i]); }, child: CircleAvatar(backgroundImage: CachedNetworkImageProvider(avatars[i]))))),
    ])));
  }

  // 3. Switch Account
  static void showSwitchAccount(BuildContext context, {required String myPhoto, required String myName, required String myEmail, required String myUid, required List<Map<String, dynamic>> savedAccounts, required Future<void> Function(String uid) onRemoveAccount, required Function(Map<String, dynamic> acc) onTapAccount, required VoidCallback onAddAccount, required VoidCallback onLogout}) {
    showModalBottomSheet(context: context, backgroundColor: Colors.white, isScrollControlled: true, shape: _shape, builder: (ctx) => Container(padding: const EdgeInsets.all(15), child: Column(mainAxisSize: MainAxisSize.min, children: [
      _handle(), const SizedBox(height: 15),
      const Text("Switch Account", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black)), const SizedBox(height: 10),
      ListTile(leading: myPhoto.isNotEmpty ? CircleAvatar(radius: 22, backgroundImage: CachedNetworkImageProvider(optImage(myPhoto))) : CircleAvatar(radius: 22, child: Text(myName.isNotEmpty ? myName[0].toUpperCase() : "U")), title: Text(myName.isNotEmpty ? myName : "demo_me", style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold)), subtitle: Text(myEmail, style: const TextStyle(color: Colors.grey, fontSize: 12)), trailing: const Icon(Icons.check_circle, color: Colors.green)),
      const Divider(),
      ...savedAccounts.where((a) => a['uid'] != myUid).map((acc) => ListTile(
        leading: (acc['photo'] ?? "") != "" ? CircleAvatar(radius: 22, backgroundImage: CachedNetworkImageProvider(optImage(acc['photo']))) : CircleAvatar(radius: 22, child: Text((acc['name'] ?? "U")[0].toUpperCase())),
        title: Text(acc['name'] ?? "", style: const TextStyle(color: Colors.black)),
        subtitle: Text(acc['email'] ?? "", style: const TextStyle(color: Colors.grey, fontSize: 12)),
        trailing: IconButton(icon: const Icon(Icons.delete, size: 20), onPressed: () async { await onRemoveAccount(acc['uid']); Navigator.pop(ctx); }),
        onTap: () { Navigator.pop(ctx); onTapAccount(acc); },
      )),
      const SizedBox(height: 6),
      ListTile(leading: const CircleAvatar(backgroundColor: Colors.black12, child: Icon(Icons.add, color: Colors.black)), title: const Text("Add Account / Sign In", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)), subtitle: const Text("Dusre Gmail / Mobile se login karo", style: TextStyle(color: Colors.grey, fontSize: 12)), onTap: () { Navigator.pop(ctx); onAddAccount(); }),
      ListTile(leading: const CircleAvatar(backgroundColor: Colors.black12, child: Icon(Icons.person_add, color: Colors.black)), title: const Text("Create New Account / Sign Up", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)), subtitle: const Text("Naye Gmail se naya ID banao", style: TextStyle(color: Colors.grey, fontSize: 12)), onTap: () { Navigator.pop(ctx); onAddAccount(); }),
      const SizedBox(height: 10),
      SizedBox(width: double.infinity, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))), child: const Text("Logout", style: TextStyle(color: Colors.white)), onPressed: () { Navigator.pop(ctx); onLogout(); })),
      SizedBox(height: MediaQuery.of(ctx).viewInsets.bottom + 10),
    ])));
  }

  // 4. Friends List
  static void showFriendsList(BuildContext context, {required String uid, required Function(String fid, String name) onTapFriend}) {
    showModalBottomSheet(context: context, backgroundColor: Colors.white, isScrollControlled: true, shape: _shape, builder: (ctx) {
      return DraggableScrollableSheet(initialChildSize: 0.6, maxChildSize: 0.9, minChildSize: 0.4, expand: false, builder: (_, scrollCtrl) {
        return FutureBuilder<QuerySnapshot>(future: FirebaseFirestore.instance.collection('follows').where('follower_uid', isEqualTo: uid).get(), builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.black));
          var friends = snapshot.data?.docs ?? [];
          if (friends.isEmpty) return Column(children: [const SizedBox(height: 15), _handle(), const SizedBox(height: 20), const Text("Friends", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black)), const SizedBox(height: 40), const Icon(Icons.people_outline, size: 60, color: Colors.grey), const SizedBox(height: 10), const Text("Abhi koi friend nahi", style: TextStyle(color: Colors.grey))]);
          return Column(children: [const SizedBox(height: 10), _handle(), const SizedBox(height: 15), Text("Friends (${friends.length})", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black)), const SizedBox(height: 10), Expanded(child: ListView.builder(controller: scrollCtrl, itemCount: friends.length, itemBuilder: (_, i) {
            var f = friends[i].data() as Map<String, dynamic>; String fid = (f['following_uid'] ?? "").toString();
            return FutureBuilder<DocumentSnapshot>(future: FirebaseFirestore.instance.collection('users').doc(fid).get(), builder: (_, uSnap) {
              String name = fid; String photo = "";
              if (uSnap.hasData && uSnap.data!.exists) { var u = uSnap.data!.data() as Map<String, dynamic>; name = (u['username'] ?? u['name'] ?? fid).toString(); photo = (u['photoUrl'] ?? u['photo'] ?? "").toString(); }
              return ListTile(leading: photo.isNotEmpty ? CircleAvatar(backgroundImage: CachedNetworkImageProvider(optImage(photo))) : CircleAvatar(backgroundColor: Colors.black, child: Text(name.isNotEmpty ? name[0].toUpperCase() : "U", style: const TextStyle(color: Colors.white))), title: Text(name, style: const TextStyle(color: Colors.black, fontSize: 14)), onTap: () { Navigator.pop(ctx); onTapFriend(fid, name); }, trailing: ElevatedButton(onPressed: () { Navigator.pop(ctx); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("$name ko Message karo - Chat Page se"))); }, style: ElevatedButton.styleFrom(backgroundColor: Colors.black, minimumSize: const Size(80, 32)), child: const Text("Message", style: TextStyle(color: Colors.white, fontSize: 12))));
            });
          }))]);
        });
      });
    });
  }

  // 5. Edit Name Dialog
  static void showEditName(BuildContext context, {required String oldName, required Future<void> Function(String newName) onSave}) {
    TextEditingController ctrl = TextEditingController(text: oldName);
    showDialog(context: context, builder: (ctx) => AlertDialog(backgroundColor: Colors.white, title: const Text("Name Edit Karo", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)), content: TextField(controller: ctrl, style: const TextStyle(color: Colors.black), decoration: InputDecoration(hintText: "Naya naam", filled: true, fillColor: Colors.grey[100], border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none))), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.black), onPressed: () async { String n = ctrl.text.trim(); if (n.length < 2) return; Navigator.pop(ctx); await onSave(n); }, child: const Text("Save", style: TextStyle(color: Colors.white)))]));
  }
}
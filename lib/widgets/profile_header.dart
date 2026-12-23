import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../global.dart';

class ProfileHeader extends StatelessWidget {
  final String photoUrl, displayName;
  final bool loading, uploading, isMyProfile, isFollowing;
  final int followers, following;
  final VoidCallback onDpTap, onEditName, onFriends, onToggleFollow, onSwitchAccount;
  const ProfileHeader({super.key, required this.photoUrl, required this.displayName, required this.loading, required this.uploading, required this.isMyProfile, required this.isFollowing, required this.followers, required this.following, required this.onDpTap, required this.onEditName, required this.onFriends, required this.onToggleFollow, required this.onSwitchAccount});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      const SizedBox(height: 50),
      Stack(children: [
        GestureDetector(onTap: onDpTap, child: Stack(alignment: Alignment.center, children: [CircleAvatar(radius: 50, backgroundColor: Colors.deepOrange, backgroundImage: photoUrl.isNotEmpty && photoUrl.startsWith('http') ? CachedNetworkImageProvider(optImage(photoUrl)) : null, child: photoUrl.isEmpty ? Text(displayName.isNotEmpty ? displayName[0].toUpperCase() : "T", style: const TextStyle(fontSize: 35, color: Colors.white)) : null), if (uploading) const CircleAvatar(radius: 50, backgroundColor: Colors.black54, child: CircularProgressIndicator(color: Colors.white))])),
        Positioned(bottom: 0, right: 0, child: GestureDetector(onTap: onDpTap, child: Container(padding: const EdgeInsets.all(6), decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle), child: const Icon(Icons.camera_alt, size: 16, color: Colors.white)))),
        if (isMyProfile) Positioned(bottom: 30, left: 75, child: GestureDetector(onTap: onSwitchAccount, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.black12)), child: const Icon(Icons.switch_account, size: 16, color: Colors.black)))),
      ]),
      const SizedBox(height: 12),
      loading ? const CircularProgressIndicator(strokeWidth: 2) : Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text(displayName.isNotEmpty ? displayName : "demo_me", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)), const SizedBox(width: 8), if (isMyProfile) GestureDetector(onTap: onEditName, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(20)), child: const Row(children: [Icon(Icons.edit, size: 12, color: Colors.white), SizedBox(width: 4), Text("Edit", style: TextStyle(color: Colors.white, fontSize: 12))])))]),
      const SizedBox(height: 8),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        GestureDetector(onTap: onFriends, child: Text("$followers Followers", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black))),
        const Text("  •  ", style: TextStyle(color: Colors.grey)),
        Text("$following Following", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
      ]),
      const SizedBox(height: 12),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (isMyProfile) ...[
          ElevatedButton.icon(onPressed: onFriends, icon: const Icon(Icons.people, size: 16), label: const Text("Friends"), style: ElevatedButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)))),
          const SizedBox(width: 12),
          OutlinedButton.icon(onPressed: onEditName, icon: const Icon(Icons.edit, size: 16, color: Colors.black), label: const Text("Edit Profile", style: TextStyle(color: Colors.black)), style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.black12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)))),
        ] else ...[
          ElevatedButton(onPressed: onToggleFollow, style: ElevatedButton.styleFrom(backgroundColor: isFollowing ? Colors.grey[300] : Colors.black, foregroundColor: isFollowing ? Colors.black : Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))), child: Text(isFollowing ? "Following ✅" : "Follow")),
          const SizedBox(width: 12),
          OutlinedButton(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Message Page se Chat karo"))), child: const Text("Message", style: TextStyle(color: Colors.black))),
        ],
      ]),
      const SizedBox(height: 15),
    ]);
  }
}
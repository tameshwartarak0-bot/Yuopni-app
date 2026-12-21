import 'package:flutter/material.dart';
import '../screens/camera_page.dart';
import '../screens/upload_page.dart';
import '../global.dart';

class CreateSheet extends StatelessWidget {
  const CreateSheet({super.key});

  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => const CreateSheet(),
    );
  }

  void _open(BuildContext context, Widget page) {
    // ✅ Camera / Upload kholte hi Home + Reel ka Video + Gaana band kar do
    pauseHomeNotifier.value = true;
    pauseReelsNotifier.value = true;
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute(builder: (_) => page)).then((_) {
      // Wapas aane pe dobara chalu kar do
      pauseHomeNotifier.value = false;
      pauseReelsNotifier.value = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      height: 340,
      child: Column(
        children: [
          Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(10))),
          const SizedBox(height: 20),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: Colors.green,
                child: Icon(Icons.videocam, color: Colors.white)),
            title: const Text("Create Reel - Camera",
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: const Text("Beauty + Sticker + Song ke saath", style: TextStyle(color: Colors.white54, fontSize: 12)),
            onTap: () => _open(context, const CameraPage()),
          ),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: Colors.red,
                child: Icon(Icons.upload, color: Colors.white)),
            title: const Text("Upload - Gallery se",
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: const Text("Photo / Video / Reel Upload karo", style: TextStyle(color: Colors.white54, fontSize: 12)),
            onTap: () => _open(context, const UploadPage()),
          ),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: Colors.orange,
                child: Icon(Icons.auto_stories, color: Colors.white)),
            title: const Text("Story - 24 Ghante ke liye",
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: const Text("Photo lo, Story lagao", style: TextStyle(color: Colors.white54, fontSize: 12)),
            onTap: () => _open(context, const CameraPage()),
          ),
        ],
      ),
    );
  }
}
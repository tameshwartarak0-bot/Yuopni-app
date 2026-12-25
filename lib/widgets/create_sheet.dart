import 'dart:async';
import 'package:flutter/material.dart';
import '../screens/upload_page.dart';
import '../screens/ar_filter_page.dart';
import '../screens/camera_page.dart';

class CreateSheet extends StatelessWidget {
  const CreateSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade400, borderRadius: BorderRadius.circular(10))),
            const SizedBox(height: 16),
            const Text('Create', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _tile(context, Icons.grid_on_outlined, 'Post', 'Gallery se photo, caption ke saath', const UploadPage()),
            _tile(context, Icons.movie_outlined, 'Reel', 'Video chalegi, song lagega, trim hoga', const UploadPage()),
            _tile(context, Icons.camera_alt_outlined, 'Camera', 'Beauty, filter, sticker ke saath photo lo', const ARFilterPage()),
            _tile(context, Icons.add_circle_outline, 'Story', 'Camera se photo lo', const ARFilterPage()),
            _tile(context, Icons.sensors_outlined, 'Live', 'Live jao', const _LivePage()),
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, IconData icon, String title, String sub, Widget page) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
      onTap: () {
        Navigator.pop(context);
        Navigator.push(context, MaterialPageRoute(builder: (_) => page));
      },
    );
  }
}

class _LivePage extends StatefulWidget {
  const _LivePage();
  @override
  State<_LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<_LivePage> {
  bool _live = false;
  int _seconds = 0;
  Timer? _timer;

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  String get _time => '${(_seconds ~/ 60).toString().padLeft(2, '0')}:${(_seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('Live')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sensors, color: Colors.white, size: 80),
            const SizedBox(height: 16),
            Text(_live ? 'LIVE  $_time' : 'Live jaane ke liye ready ho?', style: const TextStyle(color: Colors.white, fontSize: 20)),
            const SizedBox(height: 24),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _live ? Colors.red : Colors.pink),
              onPressed: () {
                setState(() => _live = !_live);
                if (_live) {
                  _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _seconds++));
                } else {
                  _timer?.cancel();
                  Navigator.pop(context);
                }
              },
              child: Text(_live ? 'End Live' : 'Go Live', style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
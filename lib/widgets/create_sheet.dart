import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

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
            _tile(context, Icons.grid_on_outlined, 'Post', const _CreateMediaPage(type: 'Post', isVideo: false)),
            _tile(context, Icons.movie_outlined, 'Reel', const _CreateMediaPage(type: 'Reel', isVideo: true)),
            _tile(context, Icons.add_circle_outline, 'Story', const _CreateMediaPage(type: 'Story', isVideo: false)),
            _tile(context, Icons.sensors_outlined, 'Live', const _LivePage()),
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, IconData icon, String title, Widget page) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      onTap: () {
        Navigator.pop(context);
        Navigator.push(context, MaterialPageRoute(builder: (_) => page));
      },
    );
  }
}

class _CreateMediaPage extends StatefulWidget {
  final String type;
  final bool isVideo;
  const _CreateMediaPage({required this.type, required this.isVideo});
  @override
  State<_CreateMediaPage> createState() => _CreateMediaPageState();
}

class _CreateMediaPageState extends State<_CreateMediaPage> {
  File? _file;
  final _caption = TextEditingController();
  final _picker = ImagePicker();

  Future<void> _pick(ImageSource source) async {
    final XFile? picked = widget.isVideo
        ? await _picker.pickVideo(source: source)
        : await _picker.pickImage(source: source);
    if (picked != null) setState(() => _file = File(picked.path));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('New ${widget.type}'),
        actions: [
          if (_file != null)
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('${widget.type} share ho gaya')),
                );
              },
              child: const Text('Share'),
            ),
        ],
      ),
      body: _file == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.isVideo ? Icons.movie_outlined : Icons.image_outlined, size: 80, color: Colors.grey),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(onPressed: () => _pick(ImageSource.gallery), icon: const Icon(Icons.photo_library), label: const Text('Gallery se lo')),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(onPressed: () => _pick(ImageSource.camera), icon: const Icon(Icons.camera_alt), label: const Text('Camera se lo')),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.isVideo)
                  Container(height: 320, color: Colors.black, child: const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 70)))
                else
                  Image.file(_file!, height: 320, width: double.infinity, fit: BoxFit.cover),
                const SizedBox(height: 16),
                if (widget.type != 'Story')
                  TextField(controller: _caption, maxLines: 3, decoration: const InputDecoration(hintText: 'Caption likho...', border: OutlineInputBorder())),
                const SizedBox(height: 16),
                OutlinedButton(onPressed: () => setState(() => _file = null), child: const Text('Dusra select karo')),
              ],
            ),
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
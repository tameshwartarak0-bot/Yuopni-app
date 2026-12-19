import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:http/http.dart' as http;
import 'upload_page.dart';

class StickerItem {
  String url;
  double x, y, size;
  StickerItem({required this.url, this.x = 100, this.y = 200, this.size = 120});
}

class ARFilterPage extends StatefulWidget {
  const ARFilterPage({super.key});
  @override State<ARFilterPage> createState() => _ARFilterPageState();
}

class _ARFilterPageState extends State<ARFilterPage> {
  CameraController? _cam;
  List<CameraDescription>? _cams;
  int _camIndex = 0;
  bool _camInit = false;
  String _camError = "";
  List<StickerItem> _stickers = [];
  String _search = "";
  List<String> _stickerUrls = [];
  bool _loadingStickers = false;
  String _selectedFilter = "Normal";

  // Giphy ka Free Key - Gaane jaisa, lakhon Sticker milenge
  static const String _giphyKey = "dc6zaTOxFJmzC";

  // Filter - Photo pe rang badlega
  final Map<String, Color> _filters = {
    "Normal": Colors.transparent,
    "Warm": Colors.orange,
    "Cool": Colors.blue,
    "Pink": Colors.pink,
    "Black & White": Colors.grey,
  };

  @override void initState() {
    super.initState();
    _initCam();
    _getStickers("funny");
  }

  Future<void> _initCam() async {
    try {
      _cams = await availableCameras();
      if (_cams == null || _cams!.isEmpty) {
        if (mounted) setState(() => _camError = "Camera nahi mila");
        return;
      }
      _cam = CameraController(_cams![_camIndex], ResolutionPreset.high, enableAudio: false);
      await _cam!.initialize();
      if (mounted) setState(() => _camInit = true);
    } catch (e) {
      if (mounted) setState(() => _camError = "Camera Permission do: $e");
    }
  }

  Future<void> _switchCam() async {
    if (_cams == null || _cams!.length < 2) return;
    _camIndex = _camIndex == 0 ? 1 : 0;
    await _cam?.dispose();
    if (mounted) setState(() => _camInit = false);
    await _initCam();
  }

  // Gaane jaisa Sticker Search - Giphy se
  Future<void> _getStickers(String q) async {
    setState(() => _loadingStickers = true);
    try {
      String query = q.isEmpty ? "funny" : q;
      final res = await http.get(Uri.parse("https://api.giphy.com/v1/stickers/search?api_key=$_giphyKey&q=${Uri.encodeComponent(query)}&limit=50&rating=g"));
      if (res.statusCode == 200) {
        List data = jsonDecode(res.body)['data'] ?? [];
        List<String> urls = [];
        for (var e in data) {
          String? u = e['images']?['fixed_width']?['url'] ?? e['images']?['original']?['url'];
          if (u != null && u.isNotEmpty) urls.add(u.toString());
        }
        if (mounted) setState(() => _stickerUrls = urls);
      }
    } catch (e) {
      debugPrint("Sticker error $e");
    } finally {
      if (mounted) setState(() => _loadingStickers = false);
    }
  }

  void _openStickerSheet() {
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.black, builder: (_) {
      return StatefulBuilder(builder: (c, setM) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.75,
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[700], borderRadius: BorderRadius.circular(10))),
            const SizedBox(height: 12),
            const Text("Sticker Search karo - Gaane jaisa 🎭", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            TextField(
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search, color: Colors.white54), hintText: "Funny, Love, Birthday, Diwali...", hintStyle: const TextStyle(color: Colors.white54), filled: true, fillColor: Colors.white10, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
              onSubmitted: (v) { _search = v; _getStickers(v); setM(() {}); },
            ),
            const SizedBox(height: 8),
            SizedBox(height: 36, child: ListView(scrollDirection: Axis.horizontal, children: [
              for (var t in ["Funny", "Love", "Birthday", "Diwali", "Cute", "Angry", "Dance", "Good Morning", "Congrats", "Heart", "Cat", "Dog"])
                Padding(padding: const EdgeInsets.only(right: 8), child: ActionChip(label: Text(t, style: const TextStyle(color: Colors.white, fontSize: 12)), backgroundColor: Colors.white10, onPressed: () { _search = t; _getStickers(t); setM(() {}); })),
            ])),
            const SizedBox(height: 10),
            Expanded(child: _loadingStickers
                ? const Center(child: CircularProgressIndicator(color: Colors.pink))
                : _stickerUrls.isEmpty
                    ? const Center(child: Text("Koi Sticker nahi mila", style: TextStyle(color: Colors.white54)))
                    : GridView.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 8, mainAxisSpacing: 8), itemCount: _stickerUrls.length, itemBuilder: (_, i) {
                        return GestureDetector(
                          onTap: () {
                            setState(() => _stickers.add(StickerItem(url: _stickerUrls[i])));
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Sticker lag gaya ✅ - Ungli se ghuma sakte ho")));
                          },
                          child: Container(decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(10)), child: Image.network(_stickerUrls[i], fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.emoji_emotions, color: Colors.white24))),
                        );
                      })),
          ]),
        );
      });
    });
  }

  Future<void> _takePhoto() async {
    if (_cam == null || !_camInit) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Camera taiyaar nahi hai, thoda ruko...")));
      return;
    }
    try {
      XFile f = await _cam!.takePicture();
      File photoFile = File(f.path);
      if (!mounted) return;
      if (_stickers.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("${_stickers.length} Sticker wali Photo ja rahi hai...")));
      }
      Navigator.push(context, MaterialPageRoute(builder: (_) => UploadPage(prefile: photoFile, isVideo: false)));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  @override void dispose() { _cam?.dispose(); super.dispose(); }

  @override Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white), title: const Text("AR Camera 🎭", style: TextStyle(color: Colors.white)), actions: [IconButton(icon: const Icon(Icons.switch_camera), onPressed: _switchCam)]),
      body: Column(children: [
        Expanded(
          child: Stack(children: [
            _camError.isNotEmpty
                ? Center(child: Text(_camError, style: const TextStyle(color: Colors.white54), textAlign: TextAlign.center))
                : _camInit && _cam != null
                    ? CameraPreview(_cam!)
                    : const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [CircularProgressIndicator(color: Colors.pink), SizedBox(height: 12), Text("Camera khul raha hai...", style: TextStyle(color: Colors.white54))])),
            // Filter ka rang - halka sa
            if (_selectedFilter != "Normal")
              Positioned.fill(child: Container(color: (_filters[_selectedFilter] ?? Colors.transparent).withOpacity(0.18))),
            // Sticker - Ungli se ghuma sakte ho
            for (int i = 0; i < _stickers.length; i++)
              Positioned(
                left: _stickers[i].x,
                top: _stickers[i].y,
                child: GestureDetector(
                  onPanUpdate: (d) => setState(() { _stickers[i].x += d.delta.dx; _stickers[i].y += d.delta.dy; }),
                  onDoubleTap: () => setState(() => _stickers.removeAt(i)),
                  child: Stack(children: [
                    Image.network(_stickers[i].url, width: _stickers[i].size, height: _stickers[i].size),
                    Positioned(top: 0, right: 0, child: GestureDetector(onTap: () => setState(() => _stickers.removeAt(i)), child: Container(padding: const EdgeInsets.all(2), decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle), child: const Icon(Icons.close, color: Colors.white, size: 12)))),
                  ]),
                ),
              ),
            if (_stickers.isNotEmpty)
              Positioned(top: 10, left: 10, child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)), child: Text("${_stickers.length} Sticker - Double Tap se hatayein", style: const TextStyle(color: Colors.white, fontSize: 11)))),
          ]),
        ),
        // Filter - Normal, Warm, Cool, Pink
        SizedBox(height: 50, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: _filters.keys.map((f) {
          bool sel = _selectedFilter == f;
          return Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(f, style: TextStyle(color: sel ? Colors.white : Colors.white70, fontSize: 12)), selected: sel, selectedColor: Colors.pink, backgroundColor: Colors.white10, onSelected: (_) => setState(() => _selectedFilter = f)));
        }).toList())),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: Colors.black,
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            Column(children: [IconButton(onPressed: _openStickerSheet, icon: const Icon(Icons.emoji_emotions, color: Colors.yellow, size: 32)), const Text("Sticker", style: TextStyle(color: Colors.white, fontSize: 11))]),
            GestureDetector(onTap: _takePhoto, child: Container(width: 70, height: 70, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.pink, width: 3)), child: const Icon(Icons.camera_alt, color: Colors.black, size: 30))),
            Column(children: [IconButton(onPressed: () => setState(() => _stickers.clear()), icon: const Icon(Icons.clear_all, color: Colors.white, size: 28)), const Text("Clear", style: TextStyle(color: Colors.white, fontSize: 11))]),
          ]),
        ),
        const Padding(padding: EdgeInsets.only(bottom: 12), child: Text("Sticker ko ungli se ghumao • Double Tap se hatao • Gaane jaisa Search karo", style: TextStyle(color: Colors.white38, fontSize: 11))),
      ]),
    );
  }
}
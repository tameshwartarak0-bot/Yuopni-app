import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';

Future<List<Map<String, dynamic>>> getSongs(String search) async {
  String q = search.isEmpty ? "arijit singh hindi trending" : search;
  try {
    final res = await http.get(Uri.parse(
      "https://itunes.apple.com/search?term=${Uri.encodeComponent(q)}&media=music&limit=50&country=in"));
    if (res.statusCode == 200) {
      List results = jsonDecode(res.body)['results'] ?? [];
      return results.map((e) => {
        'name': e['trackName'] ?? "Unknown",
        'artist': e['artistName'] ?? "",
        'previewUrl': e['previewUrl'] ?? "",
        'image': e['artworkUrl100'] ?? "",
      }).toList();
    }
  } catch (_) {}
  return [];
}

// Gaana chunne par onPick(naam, url) chalega. Gaana hatane par ("No Song", null)
void showSongPicker(BuildContext context, AudioPlayer audio,
    String selectedSong, Function(String, String?) onPick) {
  String search = "";
  showModalBottomSheet(context: context,
    backgroundColor: const Color(0xFF111111), isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(builder: (c2, setModal) =>
      DraggableScrollableSheet(initialChildSize: 0.8, maxChildSize: 0.9,
        expand: false, builder: (c3, scroll) => Container(
          padding: const EdgeInsets.all(12), child: Column(children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(
              color: Colors.white24, borderRadius: BorderRadius.circular(10))),
            const SizedBox(height: 10),
            TextField(style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: "Koi bhi gaana search karo...",
                hintStyle: const TextStyle(color: Colors.white54),
                prefixIcon: const Icon(Icons.search, color: Colors.white54),
                filled: true, fillColor: Colors.white10,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
              onChanged: (v) => setModal(() => search = v)),
            const SizedBox(height: 10),
            Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
              future: getSongs(search), builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: Colors.pink));
                }
                var songs = snap.data ?? [];
                if (songs.isEmpty) {
                  return const Center(child: Text("Koi gaana nahi mila",
                    style: TextStyle(color: Colors.white54)));
                }
                return ListView.builder(controller: scroll,
                  itemCount: songs.length, itemBuilder: (_, i) {
                    var s = songs[i];
                    String name = s['name'].toString();
                    String url = (s['previewUrl'] ?? "").toString();
                    bool selected = selectedSong == name;
                    return ListTile(
                      leading: s['image'].toString().isNotEmpty
                        ? CircleAvatar(backgroundImage: NetworkImage(s['image'].toString()))
                        : const CircleAvatar(child: Icon(Icons.music_note)),
                      title: Text(name, style: TextStyle(
                        color: selected ? Colors.pink : Colors.white, fontSize: 14)),
                      subtitle: Text(s['artist'].toString(),
                        style: const TextStyle(color: Colors.white54, fontSize: 12)),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(icon: const Icon(Icons.play_circle, color: Colors.white70),
                          onPressed: () async {
                            if (url.isEmpty) return;
                            await audio.stop();
                            try { await audio.setUrl(url); await audio.play(); } catch (_) {}
                          }),
                        if (selected) IconButton(
                          icon: const Icon(Icons.clear, color: Colors.red),
                          onPressed: () async {
                            onPick("No Song", null);
                            await audio.stop();
                            Navigator.pop(context);
                          }),
                      ]),
                      onTap: () async {
                        if (url.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text("Is gaane ka preview nahi mila, dusra try karo")));
                          return;
                        }
                        onPick(name, url);
                        Navigator.pop(context);
                        await audio.stop();
                        try { await audio.setUrl(url); await audio.play(); } catch (_) {}
                      },
                    );
                  });
              })),
          ])))));
}
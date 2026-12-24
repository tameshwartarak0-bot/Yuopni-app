import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';

class UploadService {
  static const String cloudName = "b7qkm3lk";
  static const String uploadPreset = "yuopni_upload";

  static Future<String> _uploadToCloudinary(File file, bool isVideo) async {
    var type = isVideo ? "video" : "image";
    var url = Uri.parse("https://api.cloudinary.com/v1_1/$cloudName/$type/upload");
    var request = http.MultipartRequest("POST", url);
    request.fields['upload_preset'] = uploadPreset;
    request.files.add(await http.MultipartFile.fromPath('file', file.path));

    var response = await request.send();
    var resBody = await response.stream.bytesToString();
    var data = json.decode(resBody);
    String? fileUrl = data['secure_url'];
    if (fileUrl == null) {
      throw Exception(data['error']?['message'] ?? 'Cloudinary upload fail');
    }
    return fileUrl;
  }

  static Future<void> _savePost(String fileUrl, String caption, bool isVideo) async {
    var user = FirebaseAuth.instance.currentUser;
    String username = 'User';
    String userPhoto = '';
    if (user != null) {
      var myDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      username = myDoc.data()?['username'] ?? 'User';
      userPhoto = myDoc.data()?['photoUrl'] ?? myDoc.data()?['photo'] ?? '';
    }

    // Video ka thumbnail Cloudinary khud bana deta hai, .mp4 ko .jpg kar do
    String thumb = isVideo
        ? fileUrl.replaceAll(RegExp(r'\.(mp4|mov|mkv|webm)$'), '.jpg')
        : fileUrl;

    await FirebaseFirestore.instance.collection('posts').add({
      'mediaUrl': fileUrl,
      'videoUrl': isVideo ? fileUrl : '',
      'imageUrl': isVideo ? '' : fileUrl,
      'thumbnail': thumb,
      'caption': caption,
      'title': caption,
      'username': username,
      'userPhoto': userPhoto,
      'userId': user?.uid,
      'uid': user?.uid,
      'email': user?.email,
      'isVideo': isVideo,
      'likes': [],
      'views': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> uploadPost(File file, String caption) async {
    String url = await _uploadToCloudinary(file, false);
    await _savePost(url, caption, false);
  }

  static Future<void> uploadReel(File file, String caption) async {
    String url = await _uploadToCloudinary(file, true);
    await _savePost(url, caption, true);
  }
}
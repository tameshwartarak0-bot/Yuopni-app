import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';

class UploadService {
  static const String cloudName = "b7qkm3lk";
  static const String uploadPreset = "yuopni_upload";

  static Future<void> uploadPost(File file, String caption) async {
    // 1. Cloudinary pe photo upload
    var url = Uri.parse("https://api.cloudinary.com/v1_1/$cloudName/image/upload");
    var request = http.MultipartRequest("POST", url);
    request.fields['upload_preset'] = uploadPreset;
    request.files.add(await http.MultipartFile.fromPath('file', file.path));

    var response = await request.send();
    var resBody = await response.stream.bytesToString();
    var data = json.decode(resBody);
    String? imageUrl = data['secure_url'];
    if (imageUrl == null) {
      throw Exception(data['error']?['message'] ?? 'Cloudinary upload fail');
    }

    // 2. Apna naam aur DP users collection se lo
    var user = FirebaseAuth.instance.currentUser;
    String username = 'User';
    String userPhoto = '';
    if (user != null) {
      var myDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      username = myDoc.data()?['username'] ?? 'User';
      userPhoto = myDoc.data()?['photoUrl'] ?? myDoc.data()?['photo'] ?? '';
    }

    // 3. Firestore me save - wahi naam jo Home dhoondhta hai
    await FirebaseFirestore.instance.collection('posts').add({
      'mediaUrl': imageUrl,
      'imageUrl': imageUrl,
      'thumbnail': imageUrl,
      'caption': caption,
      'title': caption,
      'username': username,
      'userPhoto': userPhoto,
      'userId': user?.uid,
      'uid': user?.uid,
      'email': user?.email,
      'isVideo': false,
      'likes': [],
      'views': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../global.dart';

class UploadService {
  static const String cloudName = "b7qkm3lk";
  static const String uploadPreset = "yuopni_upload";
  static final FlutterLocalNotificationsPlugin _notif = FlutterLocalNotificationsPlugin();
  static bool _isUploading = false;

  static Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _notif.initialize(const InitializationSettings(android: android));
  }

  static Future<void> _updateNotif(double p, String msg) async {
    if (p < 0) p = 0; if (p > 100) p = 100;
    try { globalUploadProgress.value = p; isUploadingGlobal.value = p < 100; } catch (_) {}
    try {
      await _notif.show(0, 'Yuopni - ${p.toStringAsFixed(0)}% $msg', msg, NotificationDetails(android: AndroidNotificationDetails('yuopni_upload', 'Yuopni Uploads', importance: Importance.low, ongoing: p < 100, autoCancel: p >= 100, showProgress: true, maxProgress: 100, progress: p.toInt(), onlyAlertOnce: true)));
    } catch (_) {}
  }

  static String _videoThumb(String videoUrl) {
    try {
      String t = videoUrl.replaceFirst('/upload/', '/upload/so_1,w_540,q_auto,f_auto/');
      if (t.contains('.mp4')) t = t.substring(0, t.lastIndexOf('.mp4')) + '.jpg';
      return t;
    } catch (_) { return videoUrl; }
  }

  static Future<void> startUpload({
    required File file,
    required bool isVideo,
    required bool isLongVideo,
    required String title,
    required String desc,
    required String songName,
    required String songUrl,
    required int duration,
  }) async {
    if (_isUploading) return;
    _isUploading = true;
    await init();
    await _updateNotif(0, "Starting...");
    try {
      File fileToUpload = file;

      if (isVideo) {
        int size = 0;
        try { size = await fileToUpload.length(); } catch (_) {}
        if (size > 60 * 1024 * 1024) {
          throw "Video bahut bada hai (60MB+), chota Video chuno";
        }
      }

      dio.Dio dioClient = dio.Dio();
      dioClient.options.connectTimeout = const Duration(minutes: 5);
      dioClient.options.receiveTimeout = const Duration(minutes: 5);
      dioClient.options.sendTimeout = const Duration(minutes: 5);

      dio.FormData formData = dio.FormData.fromMap({
        'upload_preset': uploadPreset,
        'file': await dio.MultipartFile.fromFile(fileToUpload.path),
        if (isVideo) 'eager': 'q_auto:low,f_auto,w_540,ac_none',
        if (isVideo) 'eager_async': 'true',
      });

      var res = await dioClient.post(
        "https://api.cloudinary.com/v1_1/$cloudName/${isVideo ? "video" : "image"}/upload",
        data: formData,
        onSendProgress: (s, t) {
          if (t != 0) {
            double p = s / t * 100;
            if (p > 100) p = 100;
            _updateNotif(p, "Uploading...");
          }
        },
      );

      String url = (res.data?['secure_url'] ?? "").toString();
      if (url.isEmpty) throw "Cloudinary se URL nahi mila";

      await _updateNotif(95, "Saving...");

      String finalSongName = (songName == "No Song") ? "No Song" : songName;
      String finalSongUrl = (songName == "No Song") ? "" : songUrl.trim();
      if (finalSongUrl == " ") finalSongUrl = "";

      String finalVideoUrl = isVideo ? url : "";
      String finalMediaUrl = url;
      String finalImageUrl = isVideo ? _videoThumb(url) : url;
      String finalThumb = isVideo ? _videoThumb(url) : url;

      // ✅ FIX - Naam aur DP users collection se lo, Auth se nahi
      var me = FirebaseAuth.instance.currentUser!;
      String myName = me.displayName ?? "User";
      String myPhoto = me.photoURL ?? "";
      try {
        var myDoc = await FirebaseFirestore.instance.collection('users').doc(me.uid).get();
        String n = (myDoc.data()?['username'] ?? "").toString().trim();
        String p = (myDoc.data()?['photoUrl'] ?? myDoc.data()?['photo'] ?? "").toString().trim();
        if (n.isNotEmpty && !n.contains('@')) myName = n;
        if (p.isNotEmpty) myPhoto = p;
      } catch (_) {}

      DocumentReference docRef = FirebaseFirestore.instance.collection('posts').doc();
      String docId = docRef.id;
      await docRef.set({
        'uid': me.uid,
        'userId': me.uid,
        'title': title, 'caption': title, 'title_search': title.toLowerCase(), 'title_lower': title.toLowerCase(),
        'description': desc,
        'songName': finalSongName,
        'songUrl': finalSongUrl,
        'mediaUrl': finalMediaUrl,
        'videoUrl': finalVideoUrl,
        'imageUrl': finalImageUrl,
        'thumbnail': finalThumb,
        'isVideo': isVideo, 'isLongVideo': isLongVideo,
        'duration': duration,
        'username': myName,
        'userPhoto': myPhoto,
        'createdAt': FieldValue.serverTimestamp(), 'timestamp': FieldValue.serverTimestamp(),
        'likes': [], 'views': 0, 'views_count': 0, 'viewsCount': 0, 'likes_count': 0, 'comments_count': 0,
        'docId': docId, 'shareLink': "https://yuopni.com/video?id=$docId",
        'type': isVideo ? (isLongVideo ? 'video' : 'reel') : 'post',
        'compressed': true, 'quality': '540p',
      });

      await _notif.show(0, 'Yuopni - Upload ho gaya ✅', title, const NotificationDetails(android: AndroidNotificationDetails('yuopni_upload', 'Yuopni Uploads', importance: Importance.high, autoCancel: true)));
      try { isUploadingGlobal.value = false; globalUploadProgress.value = 0; } catch (_) {}
    } catch (e) {
      await _notif.show(0, 'Yuopni - Upload Fail ❌', "$e", const NotificationDetails(android: AndroidNotificationDetails('yuopni_upload', 'Yuopni Uploads', importance: Importance.high, autoCancel: true)));
      try { isUploadingGlobal.value = false; } catch (_) {}
    } finally {
      _isUploading = false;
    }
  }
}
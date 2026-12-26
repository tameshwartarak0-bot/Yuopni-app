import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../global.dart';

class UploadService {
  static const String cloudName = "b7qkm3lk";
  static const String uploadPreset = "yuopni_upload";
  static final FlutterLocalNotificationsPlugin _notif =
      FlutterLocalNotificationsPlugin();
  static bool _isUploading = false;
  static bool _ready = false;

  static Future<void> init() async {
    if (_ready) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _notif.initialize(
        const InitializationSettings(android: android));
    // Android 13+ me notification ki permission maangna zaroori hai
    try {
      await _notif
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
    _ready = true;
  }

  static Future<void> _updateNotif(double p, String msg) async {
    if (p < 0) p = 0;
    if (p > 100) p = 100;
    try {
      globalUploadProgress.value = p;
      isUploadingGlobal.value = p < 100;
    } catch (_) {}
    try {
      await _notif.show(
          0,
          'Yuopni - ${p.toStringAsFixed(0)}% $msg',
          msg,
          NotificationDetails(
              android: AndroidNotificationDetails(
                  'yuopni_upload', 'Yuopni Uploads',
                  importance: Importance.low,
                  ongoing: p < 100,
                  autoCancel: p >= 100,
                  showProgress: true,
                  maxProgress: 100,
                  progress: p.toInt(),
                  onlyAlertOnce: true)));
    } catch (_) {}
  }

  static Future<void> _doneNotif(String title, String body) async {
    try {
      await _notif.show(
          0,
          title,
          body,
          const NotificationDetails(
              android: AndroidNotificationDetails(
                  'yuopni_upload', 'Yuopni Uploads',
                  importance: Importance.high, autoCancel: true)));
    } catch (_) {}
  }

  static String _videoThumb(String videoUrl) {
    try {
      String t = videoUrl.replaceFirst(
          '/upload/', '/upload/so_1,w_540,q_auto,f_auto/');
      if (t.contains('.mp4')) {
        t = t.substring(0, t.lastIndexOf('.mp4')) + '.jpg';
      }
      return t;
    } catch (_) {
      return videoUrl;
    }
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
      if (!await file.exists()) throw "File nahi mili, phir se chuno";
      int size = await file.length();
      if (size == 0) throw "File khaali hai";
      if (isVideo && size > 60 * 1024 * 1024) {
        throw "Video bahut bada hai (60MB+), chota video chuno";
      }
      if (FirebaseAuth.instance.currentUser == null) {
        throw "Login nahi hai, pehle login karo";
      }

      dio.Dio dioClient = dio.Dio();
      dioClient.options.connectTimeout = const Duration(minutes: 5);
      dioClient.options.receiveTimeout = const Duration(minutes: 5);
      dioClient.options.sendTimeout = const Duration(minutes: 5);

      // Dhyaan: eager wali line hata di, unsigned upload me wo mana hai
      dio.FormData formData = dio.FormData.fromMap({
        'upload_preset': uploadPreset,
        'file': await dio.MultipartFile.fromFile(file.path),
      });

      var res = await dioClient.post(
        "https://api.cloudinary.com/v1_1/$cloudName/${isVideo ? "video" : "image"}/upload",
        data: formData,
        onSendProgress: (s, t) {
          if (t != 0) _updateNotif(s / t * 100, "Uploading...");
        },
      );

      String url = (res.data?['secure_url'] ?? "").toString();
      if (url.isEmpty) throw "Cloudinary se URL nahi mila: ${res.data}";

      await _updateNotif(95, "Saving...");

      String finalSongName = (songName == "No Song") ? "No Song" : songName;
      String finalSongUrl = (songName == "No Song") ? "" : songUrl.trim();

      var me = FirebaseAuth.instance.currentUser!;
      String myName = me.displayName ?? "User";
      String myPhoto = me.photoURL ?? "";
      try {
        var myDoc = await FirebaseFirestore.instance
            .collection('users').doc(me.uid).get();
        String n = (myDoc.data()?['username'] ?? "").toString().trim();
        String p = (myDoc.data()?['photoUrl'] ??
                myDoc.data()?['photo'] ?? "")
            .toString().trim();
        if (n.isNotEmpty && !n.contains('@')) myName = n;
        if (p.isNotEmpty) myPhoto = p;
      } catch (_) {}

      DocumentReference docRef =
          FirebaseFirestore.instance.collection('posts').doc();
      String docId = docRef.id;
      await docRef.set({
        'uid': me.uid,
        'userId': me.uid,
        'title': title,
        'caption': title,
        'title_search': title.toLowerCase(),
        'title_lower': title.toLowerCase(),
        'description': desc,
        'songName': finalSongName,
        'songUrl': finalSongUrl,
        'mediaUrl': url,
        'videoUrl': isVideo ? url : "",
        'imageUrl': isVideo ? _videoThumb(url) : url,
        'thumbnail': isVideo ? _videoThumb(url) : url,
        'isVideo': isVideo,
        'isLongVideo': isLongVideo,
        'duration': duration,
        'username': myName,
        'userPhoto': myPhoto,
        'createdAt': FieldValue.serverTimestamp(),
        'timestamp': FieldValue.serverTimestamp(),
        'likes': [],
        'views': 0,
        'views_count': 0,
        'viewsCount': 0,
        'likes_count': 0,
        'comments_count': 0,
        'docId': docId,
        'shareLink': "https://yuopni.com/video?id=$docId",
        'type': isVideo ? (isLongVideo ? 'video' : 'reel') : 'post',
        'compressed': true,
        'quality': '540p',
      });

      await _doneNotif('Yuopni - Upload ho gaya ✅', title);
      try {
        isUploadingGlobal.value = false;
        globalUploadProgress.value = 0;
      } catch (_) {}
    } on dio.DioException catch (e) {
      String msg = e.response?.data?.toString() ?? e.message ?? "$e";
      await _doneNotif('Yuopni - Upload Fail ❌', msg);
      try { isUploadingGlobal.value = false; } catch (_) {}
    } catch (e) {
      await _doneNotif('Yuopni - Upload Fail ❌', "$e");
      try { isUploadingGlobal.value = false; } catch (_) {}
    } finally {
      _isUploading = false;
    }
  }
}
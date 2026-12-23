import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'widgets/login_dialog.dart';

// Home pe % dikhane ke liye
ValueNotifier<double> globalUploadProgress = ValueNotifier(0);
ValueNotifier<bool> isUploadingGlobal = ValueNotifier(false);

// Reel ko rokne ke liye
ValueNotifier<bool> pauseReelsNotifier = ValueNotifier(false);

// Home ka Video rokne ke liye
ValueNotifier<bool> pauseHomeNotifier = ValueNotifier(false);

bool get isLoggedIn => FirebaseAuth.instance.currentUser != null;

Future<void> doIfLoggedIn(BuildContext context, Function action) async {
  if (FirebaseAuth.instance.currentUser == null) {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const LoginDialog()
    );
    if (FirebaseAuth.instance.currentUser != null) {
      if (context.mounted) {
        action();
      }
    }
  } else {
    action();
  }
}

// ✅ NOTIFICATION - Ek hi Function, sab jagah se yahi chalega
// Like / Comment / Share / Follow - sab isi se jayega
Future<void> sendNotification({
  required String toUserId,
  required String type, // like, comment, share, follow
  required String postId,
  String text = "",
}) async {
  var me = FirebaseAuth.instance.currentUser;
  if (me == null) return;
  if (me.uid == toUserId) return; // Khud ko Notification nahi
  if (toUserId.isEmpty) return;
  try {
    var myDoc = await FirebaseFirestore.instance.collection('users').doc(me.uid).get();
    String myName = myDoc.data()?['username'] ?? 'User';
    String myPhoto = myDoc.data()?['photoUrl'] ?? myDoc.data()?['photo'] ?? '';

    String msg = "";
    if (type == 'like') msg = "$myName ne teri Post ko Like kiya ❤️";
    if (type == 'comment') msg = "$myName ne Comment kiya: $text";
    if (type == 'share') msg = "$myName ne teri Post Share ki 🔥";
    if (type == 'follow') msg = "$myName ne tujhe Follow kiya 👥";

    await FirebaseFirestore.instance.collection('notifications').add({
      'toUserId': toUserId,
      'fromUserId': me.uid,
      'fromName': myName,
      'fromPhoto': myPhoto,
      'type': type,
      'postId': postId,
      'message': msg,
      'text': text,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  } catch (_) {}
}

// ==========================================================
// ✅ DATA SAVER - EK HI JAGAH, SAB JAGAH KAAM KAREGA
// Yaha badlega to Reel + Home + Profile sab jagah badlega
// ==========================================================

// Video ke liye - WiFi pe 540p, Mobile Data pe 360p
Future<String> smartOptUrl(String u, {bool hasSong = false}) async {
  if (u.isEmpty) return u;
  if (!u.contains('res.cloudinary.com')) return u;
  if (u.contains('q_auto')) return u;

  try {
    var conn = await Connectivity().checkConnectivity();
    bool isMobileData = conn.contains(ConnectivityResult.mobile);

    // 👇 BAS YAHI 1 LINE BADALNI HAI AAGE SE
    // Mobile Data pe 360p, WiFi pe 540p
    String quality = isMobileData ? "w_360,q_auto:low" : "w_540,q_auto:low";
    String audioPart = hasSong ? ",ac_none" : "";

    return u.replaceFirst('/upload/', '/upload/$quality,f_auto,c_limit$audioPart/');
  } catch (_) {
    return u;
  }
}

// Photo / Thumbnail ke liye - Hamesha 540p, Data bachega
String optImage(String u) {
  if (u.isEmpty) return u;
  if (!u.contains('res.cloudinary.com')) return u;
  if (u.contains('q_auto')) return u;
  return u.replaceFirst('/upload/', '/upload/w_540,q_auto:low,f_auto,c_limit/');
}
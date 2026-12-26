import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

// App band ho tab aane wala notification, upar wala hissa
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {}

class NotificationService {
  static final _local = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static String? _listeningUid;
  static final Set<String> _seen = {};

  static Future<void> init() async {
    if (_ready) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _local.initialize(const InitializationSettings(android: android));
    try {
      await _local
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}

    // FCM ki permission
    try {
      await FirebaseMessaging.instance.requestPermission(
          alert: true, badge: true, sound: true);
    } catch (_) {}

    // App khula ho tab push aaye to khud dikhao
    FirebaseMessaging.onMessage.listen((msg) {
      String title = msg.notification?.title ?? msg.data['title'] ?? 'Yuopni';
      String body = msg.notification?.body ?? msg.data['body'] ?? '';
      String id = (msg.data['notifId'] ?? msg.messageId ?? title).toString();
      _show(id.hashCode, title, body);
    });

    // Login badle to token aur sunna phir se shuru karo
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        _saveToken(user.uid);
        _listen(user.uid);
      } else {
        _listeningUid = null;
      }
    });

    var me = FirebaseAuth.instance.currentUser;
    if (me != null) {
      _saveToken(me.uid);
      _listen(me.uid);
    }
    _ready = true;
  }

  static Future<void> _saveToken(String uid) async {
    try {
      String? token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await FirebaseFirestore.instance.collection('users').doc(uid).set(
            {'fcmToken': token}, SetOptions(merge: true));
      }
      FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        FirebaseFirestore.instance.collection('users').doc(uid).set(
            {'fcmToken': token}, SetOptions(merge: true));
      });
    } catch (_) {}
  }

  // Firestore me mere naam ka notification aaye to phone par dikhao
  static void _listen(String uid) {
    if (_listeningUid == uid) return;
    _listeningUid = uid;
    bool first = true;
    FirebaseFirestore.instance
        .collection('notifications')
        .where('toUserId', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots()
        .listen((snap) {
      // Pehli baar purane notification mat dikhao, sirf yaad rakho
      if (first) {
        first = false;
        for (var d in snap.docs) _seen.add(d.id);
        return;
      }
      for (var change in snap.docChanges) {
        if (change.type != DocumentChangeType.added) continue;
        var doc = change.doc;
        if (_seen.contains(doc.id)) continue;
        _seen.add(doc.id);
        var data = doc.data() as Map<String, dynamic>? ?? {};
        String msg = (data['message'] ?? 'Naya notification').toString();
        _show(doc.id.hashCode, 'Yuopni', msg);
      }
    }, onError: (_) {});
  }

  static Future<void> _show(int id, String title, String body) async {
    try {
      await _local.show(
          id,
          title,
          body,
          const NotificationDetails(
              android: AndroidNotificationDetails(
                  'yuopni_general', 'Yuopni Notifications',
                  importance: Importance.high,
                  priority: Priority.high,
                  autoCancel: true)));
    } catch (_) {}
  }
}
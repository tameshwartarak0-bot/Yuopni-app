import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import '../global.dart';
import 'home_page.dart';
import 'reel_page.dart';
import 'message_page.dart';
import 'profile_page.dart';
import 'login_page.dart';
import '../widgets/create_sheet.dart';
import 'search_page.dart';
import 'notification_page.dart';

// ✅ FIX - Ab 2 alag Switch hai, taaki ek ka gaana dusre pe na baje
ValueNotifier<bool> pauseReelsNotifier = ValueNotifier(false); // Sirf ReelPage ke liye
ValueNotifier<bool> pauseHomeNotifier = ValueNotifier(false); // Sirf HomePage ke liye

class MainScreen extends StatefulWidget {
  @override
  _MainScreenState createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _index = 0;
  DateTime? _lastBackPress;

  bool get _isLoggedIn => fb_auth.FirebaseAuth.instance.currentUser != null;

  // ✅ Kaun sa Tab chal raha hai, us hisaab se dono Switch set karo
  void _updatePauseNotifiers() {
    // Home pe ho -> Home bajega, Reel band
    // Reel pe ho -> Reel bajega, Home band
    // Message / Profile / Create pe ho -> Dono band
    pauseHomeNotifier.value = _index != 0;
    pauseReelsNotifier.value = _index != 1;
  }

  void _onTap(int i) {
    if (i == 1) {
      if (!_isLoggedIn) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginPage()));
        return;
      }
      pauseHomeNotifier.value = true;
      pauseReelsNotifier.value = true;
      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.black,
        builder: (_) => CreateSheet()
      ).whenComplete(() {
        Future.delayed(const Duration(milliseconds: 500), () {
          if (!mounted) return;
          if (ModalRoute.of(context)?.isCurrent == true) {
            _updatePauseNotifiers();
          }
        });
      });
      return;
    }

    if (i == 3 && !_isLoggedIn) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginPage()));
      return;
    }

    int newIndex = i > 1 ? i - 1 : i;
    setState(() => _index = newIndex);
    _updatePauseNotifiers();
  }

  Future<bool> _onWillPop() async {
    if (_index != 0) {
      setState(() => _index = 0);
      _updatePauseNotifiers(); // Home pe aaye to Home bajega, Reel band
      return false;
    }
    if (_lastBackPress == null || DateTime.now().difference(_lastBackPress!) > const Duration(seconds: 2)) {
      _lastBackPress = DateTime.now();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Dubara back dabao app band karne ke liye"),
          duration: Duration(seconds: 2),
          backgroundColor: Colors.white24,
        ),
      );
      return false;
    }
    return true;
  }

  Widget _buildProfileTab() {
    return StreamBuilder<fb_auth.User?>(
      stream: fb_auth.FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          if (fb_auth.FirebaseAuth.instance.currentUser != null) {
            return ProfilePage();
          }
          return const Scaffold(
            backgroundColor: Colors.black,
            body: Center(child: CircularProgressIndicator(color: Colors.white)),
          );
        }
        if (snapshot.hasData && snapshot.data != null) {
          return ProfilePage();
        }
        if (fb_auth.FirebaseAuth.instance.currentUser != null) {
          return ProfilePage();
        }
        return const LoginPage();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(),
      ReelPage(),
      MessagePage(),
      _buildProfileTab(),
    ];

    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.black,
          title: const Text("Yuopni", style: TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            IconButton(icon: const Icon(Icons.search), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SearchPage()))),
            IconButton(icon: const Icon(Icons.notifications), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationPage()))),
          ],
        ),
        body: IndexedStack(
          index: _index,
          children: pages,
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _index == 0 ? 0 : _index + 1,
          onTap: _onTap,
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.black,
          selectedItemColor: Colors.white,
          unselectedItemColor: Colors.grey,
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.home), label: "Home"),
            BottomNavigationBarItem(icon: Icon(Icons.add_box_outlined), label: "Create"),
            BottomNavigationBarItem(icon: Icon(Icons.video_library), label: "Reel"),
            BottomNavigationBarItem(icon: Icon(Icons.message), label: "Message"),
            BottomNavigationBarItem(icon: Icon(Icons.person), label: "Profile"),
          ],
        ),
      ),
    );
  }
}
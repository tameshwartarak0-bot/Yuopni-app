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

class MainScreen extends StatefulWidget {
  @override
  _MainScreenState createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _index = 0;
  DateTime? _lastBackPress;

  // ✅ FIX - Pages ek baar hi banao, har Build pe naya mat banao
  // Pehle build() me pages ban rahe the, isliye har Tab badalne pe Video dobara Download ho raha tha
  late final List<Widget> _pages;

  bool get _isLoggedIn => fb_auth.FirebaseAuth.instance.currentUser != null;

  @override
  void initState() {
    super.initState();
    _pages = [
      HomePage(),
      ReelPage(),
      MessagePage(),
      _buildProfileTab(),
    ];
    _updatePauseNotifiers();
  }

  void _updatePauseNotifiers() {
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
      _updatePauseNotifiers();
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        bool shouldPop = await _onWillPop();
        if (shouldPop && mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.black,
          title: const Text("Yuopni", style: TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            IconButton(icon: const Icon(Icons.search), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SearchPage()))),
            IconButton(icon: const Icon(Icons.notifications), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationPage()))),
          ],
        ),
        // ✅ FIX - IndexedStack wapas laya, lekin Pause wala System rakha
        // IndexedStack = Tab badalne pe Page khatam nahi hoga, Video dobara Download nahi hoga
        // pauseHomeNotifier / pauseReelsNotifier = Jo Tab dikh nahi raha, uska Video/Song Pause rahega, ladega nahi
        body: IndexedStack(
          index: _index,
          children: _pages,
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
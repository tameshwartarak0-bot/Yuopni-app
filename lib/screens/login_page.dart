import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'phone_login_page.dart';
import 'main_screen.dart';

class LoginPage extends StatefulWidget {
  // Switch Account se aaye ho to true bhejna hai
  final bool isAddAccount;
  const LoginPage({super.key, this.isAddAccount = false});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _loading = false;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();

  @override
  void initState() {
    super.initState();
    // Add Account se aaye ho to auto-login mat karo
    if (!widget.isAddAccount) {
      _checkIfAlreadyLoggedIn();
    }
  }

  Future<void> _checkIfAlreadyLoggedIn() async {
    if (_auth.currentUser!= null) {
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => MainScreen()),
          (r) => false,
        );
      }
      return;
    }
    try {
      final GoogleSignInAccount? silentUser = await _googleSignIn.signInSilently();
      if (silentUser!= null) {
        final googleAuth = await silentUser.authentication;
        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );
        await _auth.signInWithCredential(credential);
        if (mounted && _auth.currentUser!= null) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => MainScreen()),
            (r) => false,
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _loginWithGmail() async {
    setState(() => _loading = true);
    try {
      // Add Account hai to pehle purane Google se SignOut karo, taaki naya Gmail chun sake
      if (widget.isAddAccount) {
        try { await _googleSignIn.signOut(); } catch (_) {}
        try { await _auth.signOut(); } catch (_) {}
      }
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final userCred = await _auth.signInWithCredential(credential);
      final User? user = userCred.user;

      if (user!= null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('seenDemo', true);

        var snap = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        bool hasUsername = false;
        if (snap.exists) {
          var data = snap.data() as Map<String, dynamic>?;
          if (data!= null && data['username']!= null && data['username'].toString().isNotEmpty) {
            hasUsername = true;
          }
        }

        if (!snap.exists ||!hasUsername) {
          if (mounted) {
            setState(() => _loading = false);
            _showUsernameDialog(user);
            return;
          }
        } else {
          await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
            'email': user.email,
            'name': (snap.data() as Map)['username'],
            'googleName': user.displayName,
            'photo': user.photoURL,
            'photoURL': user.photoURL,
            'lastLogin': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));

          if (mounted) {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => MainScreen()),
              (r) => false,
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Login Error: $e"), backgroundColor: Colors.red),
        );
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  void _showUsernameDialog(User user) {
    TextEditingController usernameCtrl = TextEditingController(text: user.displayName?? "");
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: const Color(0xFF2D2D2D),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.flutter_dash, size: 60, color: Colors.blue),
              const SizedBox(height: 15),
              const Text("Choose your ID", style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w500)),
              const SizedBox(height: 8),
              const Text("to continue to yuopni", style: TextStyle(color: Colors.white70, fontSize: 14)),
              const SizedBox(height: 25),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(10)),
                child: TextField(
                  controller: usernameCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: "Apna naam / ID likho",
                    hintStyle: const TextStyle(color: Colors.white38),
                    icon: CircleAvatar(
                      radius: 18,
                      backgroundColor: Colors.deepOrange,
                      backgroundImage: user.photoURL!= null? NetworkImage(user.photoURL!) : null,
                      child: user.photoURL == null? Text(user.displayName?[0]?? "T", style: const TextStyle(color: Colors.white)) : null,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                  ),
                  onPressed: () async {
                    String newUsername = usernameCtrl.text.trim();
                    if (newUsername.length < 3) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("ID 3 akshar se bada rakho")));
                      return;
                    }
                    String usernameLower = newUsername.toLowerCase().replaceAll(" ", "_");
                    var check = await FirebaseFirestore.instance.collection('users').where('username', isEqualTo: usernameLower).get();
                    if (check.docs.isNotEmpty) {
                      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Ye ID pehle se hai"), backgroundColor: Colors.red));
                      return;
                    }
                    await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
                      'uid': user.uid,
                      'email': user.email,
                      'name': newUsername,
                      'username': usernameLower,
                      'displayName': newUsername,
                      'googleName': user.displayName,
                      'photo': user.photoURL,
                      'photoURL': user.photoURL,
                      'createdAt': FieldValue.serverTimestamp(),
                      'lastLogin': FieldValue.serverTimestamp(),
                    }, SetOptions(merge: true));

                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setBool('seenDemo', true);
                    if (mounted) {
                      Navigator.pop(context);
                      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => MainScreen()), (r) => false);
                    }
                  },
                  child: const Text("Continue", style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(25),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.play_circle_fill, size: 100, color: Colors.pink),
              const SizedBox(height: 20),
              const Text("Yuopni", style: TextStyle(fontSize: 40, fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 10),
              if (widget.isAddAccount) const Text("Dusre account se Sign In karo", style: TextStyle(color: Colors.white70, fontSize: 14)),
              const SizedBox(height: 40),
              _loading
                 ? const CircularProgressIndicator(color: Colors.pink)
                  : Column(children: [
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          icon: Image.network("https://upload.wikimedia.org/wikipedia/commons/c/c1/Google_%22G%22_logo.svg", height: 20),
                          label: Text(widget.isAddAccount ? "Add Gmail Account" : "Continue with Gmail", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                          ),
                          onPressed: _loginWithGmail,
                        ),
                      ),
                      const SizedBox(height: 15),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.phone_android, color: Colors.white),
                          label: const Text("Continue with Mobile Number", style: TextStyle(color: Colors.white)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            side: const BorderSide(color: Colors.white),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                          ),
                          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PhoneLoginPage())),
                        ),
                      ),
                    ]),
            ],
          ),
        ),
      ),
    );
  }
}
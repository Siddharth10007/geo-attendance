import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  _AuthScreenState createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _name = TextEditingController();
  final _facultyCode = TextEditingController();
  String _role = 'student';
  bool _isLogin = true;
  bool _isLoading = false;

  Future<void> submit() async {
    setState(() => _isLoading = true);
    try {
      if (_isLogin) {
        await _auth.signInWithEmailAndPassword(email: _email.text, password: _pass.text);
      } else {
        if (_role == 'teacher' && _facultyCode.text != 'FACULTY2026') {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Invalid Faculty PIN", style: TextStyle(color: Colors.white)), backgroundColor: Colors.redAccent));
          setState(() => _isLoading = false);
          return;
        }
        UserCredential res = await _auth.createUserWithEmailAndPassword(email: _email.text, password: _pass.text);
        await _db.collection('users').doc(res.user!.uid).set({
          'uid': res.user!.uid, 'name': _name.text, 'email': _email.text, 'role': _role,
        });
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString(), style: const TextStyle(color: Colors.white)), backgroundColor: Colors.redAccent));
    }
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Colors.indigo, Colors.blueAccent], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Center(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Card(
                elevation: 8,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                child: Padding(
                  padding: const EdgeInsets.all(32.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.location_on, size: 60, color: Colors.indigo[400]),
                      const SizedBox(height: 16),
                      Text(_isLogin ? "Welcome Back" : "Create Account", style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black87)),
                      const SizedBox(height: 32),
                      if (!_isLogin) ...[
                        TextField(controller: _name, decoration: const InputDecoration(labelText: "Full Name", prefixIcon: Icon(Icons.person))),
                        const SizedBox(height: 16),
                      ],
                      TextField(controller: _email, decoration: const InputDecoration(labelText: "Email", prefixIcon: Icon(Icons.email))),
                      const SizedBox(height: 16),
                      TextField(controller: _pass, decoration: const InputDecoration(labelText: "Password", prefixIcon: Icon(Icons.lock)), obscureText: true),
                      const SizedBox(height: 16),
                      if (!_isLogin) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(12)),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: _role,
                              items: ['student', 'teacher'].map((r) => DropdownMenuItem(value: r, child: Text(r.toUpperCase()))).toList(),
                              onChanged: (val) => setState(() => _role = val!),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (_role == 'teacher')
                          TextField(controller: _facultyCode, decoration: const InputDecoration(labelText: "Faculty Secret PIN", prefixIcon: Icon(Icons.security)), obscureText: true),
                      ],
                      const SizedBox(height: 32),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo, foregroundColor: Colors.white),
                          onPressed: _isLoading ? null : submit,
                          child: _isLoading ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : Text(_isLogin ? "LOGIN" : "REGISTER", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () => setState(() => _isLogin = !_isLogin),
                        child: Text(_isLogin ? "Don't have an account? Register" : "Already have an account? Login", style: TextStyle(color: Colors.indigo[400])),
                      )
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
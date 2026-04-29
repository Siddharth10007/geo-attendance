import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'history_screen.dart';

class TeacherScreen extends StatefulWidget {
  const TeacherScreen({super.key});

  @override
  State<TeacherScreen> createState() => _TeacherScreenState();
}

class _TeacherScreenState extends State<TeacherScreen> {
  final TextEditingController _classNameController = TextEditingController();
  bool _isLoading = false;
  Timer? _refreshTimer;

  String _generateRandomPin() {
    return (Random().nextInt(9000) + 1000).toString();
  }

  void _startPinAutoRefresh(String sessionId) {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(minutes: 5), (timer) async {
      String newPin = _generateRandomPin();
      await FirebaseFirestore.instance
          .collection('sessions')
          .doc(sessionId)
          .update({'sessionPin': newPin});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("PIN Refreshed: $newPin"), duration: const Duration(seconds: 2))
        );
      }
    });
  }

  Future<void> startSession(BuildContext context) async {
    if (_classNameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please enter a class name first!", style: TextStyle(color: Colors.white)), backgroundColor: Colors.orange));
      return;
    }

    setState(() => _isLoading = true);
    try {
      LocationPermission permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        setState(() => _isLoading = false);
        return;
      }

      Position pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      User? user = FirebaseAuth.instance.currentUser;
      DocumentReference newSession = FirebaseFirestore.instance.collection('sessions').doc();

      String initialPin = _generateRandomPin();

      await newSession.set({
        'teacherId': user!.uid,
        'className': _classNameController.text.trim(),
        'sessionPin': initialPin,
        'teacherLat': pos.latitude,
        'teacherLog': pos.longitude,
        'isActive': true,
        'timestamp': FieldValue.serverTimestamp(),
      });

      _startPinAutoRefresh(newSession.id);

      _classNameController.clear();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Session Started!"), backgroundColor: Colors.green));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
    setState(() => _isLoading = false);
  }

  Future<void> stopSession(String sessionId) async {
    _refreshTimer?.cancel();
    await FirebaseFirestore.instance.collection('sessions').doc(sessionId).update({'isActive': false});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Class Session Ended."), backgroundColor: Colors.redAccent));
  }

  @override
  void dispose() {
    _classNameController.dispose();
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    User? currentUser = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Teacher Dashboard", style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
              icon: const Icon(Icons.history_edu),
              tooltip: 'Session History',
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const HistoryScreen()))
          ),
          IconButton(icon: const Icon(Icons.logout), onPressed: () => FirebaseAuth.instance.signOut())
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('sessions')
            .where('teacherId', isEqualTo: currentUser!.uid)
            .where('isActive', isEqualTo: true)
            .limit(1)
            .snapshots(),
        builder: (context, sessionSnapshot) {
          if (!sessionSnapshot.hasData) return const Center(child: CircularProgressIndicator());

          bool hasActiveSession = sessionSnapshot.data!.docs.isNotEmpty;

          if (hasActiveSession && (_refreshTimer == null || !_refreshTimer!.isActive)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _startPinAutoRefresh(sessionSnapshot.data!.docs.first.id);
            });
          }

          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Colors.indigo, Colors.blueAccent]),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: Colors.indigo.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 5))],
                  ),
                  child: hasActiveSession
                      ? _buildActiveSessionControl(sessionSnapshot.data!.docs.first)
                      : _buildStartSessionControl(),
                ),
                const SizedBox(height: 30),
                const Text("Live Attendance Log", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87)),
                const SizedBox(height: 10),
                Expanded(
                  child: hasActiveSession
                      ? _buildAttendanceList(sessionSnapshot.data!.docs.first.id)
                      : Center(child: Text("Start a class to see attendance.", style: TextStyle(color: Colors.grey[600]))),
                )
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStartSessionControl() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("Start a New Class", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        TextField(
          controller: _classNameController,
          decoration: InputDecoration(
            hintText: "e.g. Data Structures - Room 104",
            fillColor: Colors.white,
            filled: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 16),
        const Text("A 4-digit PIN will be generated and refreshed automatically.", style: TextStyle(color: Colors.white70, fontSize: 12)),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            icon: const Icon(Icons.play_arrow), label: const Text("Start Session"),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.indigo),
            onPressed: _isLoading ? null : () => startSession(context),
          ),
        ),
      ],
    );
  }

  Widget _buildActiveSessionControl(DocumentSnapshot activeSession) {
    return Column(
      children: [
        Row(
          children: [
            const Icon(Icons.sensors, color: Colors.greenAccent, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Live: ${activeSession['className']}", style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  Text("PIN: ${activeSession['sessionPin']}", style: const TextStyle(color: Colors.yellowAccent, fontSize: 22, fontWeight: FontWeight.bold, letterSpacing: 2)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            icon: const Icon(Icons.stop), label: const Text("Stop Accepting Attendance"),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () => stopSession(activeSession.id),
          ),
        ),
      ],
    );
  }

  Widget _buildAttendanceList(String activeSessionId) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('attendance')
          .where('sessionId', isEqualTo: activeSessionId)
          .orderBy('timestamp', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return Center(child: Text("No students checked in yet.", style: TextStyle(color: Colors.grey[600])));

        return ListView.builder(
          itemCount: snapshot.data!.docs.length,
          itemBuilder: (context, index) {
            var doc = snapshot.data!.docs[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              elevation: 2,
              child: ListTile(
                leading: CircleAvatar(backgroundColor: Colors.green[100], child: const Icon(Icons.check_circle, color: Colors.green)),
                title: Text(doc['studentName'], style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text("Verified at ${doc['distanceMeters']}m distance"),
              ),
            );
          },
        );
      },
    );
  }
}
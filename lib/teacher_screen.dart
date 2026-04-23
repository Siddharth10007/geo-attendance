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

      // We let Firestore generate a UNIQUE random ID for this session
      DocumentReference newSession = FirebaseFirestore.instance.collection('sessions').doc();

      await newSession.set({
        'teacherId': user!.uid,
        'className': _classNameController.text.trim(),
        'teacherLat': pos.latitude,
        'teacherLog': pos.longitude,
        'isActive': true,
        'timestamp': FieldValue.serverTimestamp(),
      });

      _classNameController.clear();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Session Started!"), backgroundColor: Colors.green));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
    setState(() => _isLoading = false);
  }

  Future<void> stopSession(String sessionId) async {
    await FirebaseFirestore.instance.collection('sessions').doc(sessionId).update({'isActive': false});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Class Session Ended."), backgroundColor: Colors.redAccent));
  }

  @override
  void dispose() {
    _classNameController.dispose();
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
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (context) => const HistoryScreen()));
              }
          ),
          IconButton(icon: const Icon(Icons.logout), onPressed: () => FirebaseAuth.instance.signOut())
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        // 1. First, we check if THIS specific teacher has an active session right now
        stream: FirebaseFirestore.instance.collection('sessions')
            .where('teacherId', isEqualTo: currentUser!.uid)
            .where('isActive', isEqualTo: true)
            .limit(1)
            .snapshots(),
        builder: (context, sessionSnapshot) {
          if (!sessionSnapshot.hasData) return const Center(child: CircularProgressIndicator());

          bool hasActiveSession = sessionSnapshot.data!.docs.isNotEmpty;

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

                // 2. If there is an active session, show ONLY the students for THAT session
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

  // UI for when a class is NOT running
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
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            icon: const Icon(Icons.play_arrow), label: const Text("Start Location Tracking"),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.indigo),
            onPressed: _isLoading ? null : () => startSession(context),
          ),
        ),
      ],
    );
  }

  // UI for when a class IS running
  Widget _buildActiveSessionControl(DocumentSnapshot activeSession) {
    return Column(
      children: [
        Row(
          children: [
            const Icon(Icons.sensors, color: Colors.greenAccent, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Text("Live: ${activeSession['className']}", style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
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

  // The filtered student list
  Widget _buildAttendanceList(String activeSessionId) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('attendance')
          .where('sessionId', isEqualTo: activeSessionId)
          .orderBy('timestamp', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        // 1. ADDED THIS: Show actual errors!
        if (snapshot.hasError) {
          // This prints the magic link in your terminal/browser console
          print("FIRESTORE ERROR: ${snapshot.error}");
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Text(
                "Database Index Required!\n\nOpen your Chrome/Android Studio Console to find the automatic creation link.",
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
            ),
          );
        }

        // 2. Proper waiting state
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Center(child: Text("No students checked in yet.", style: TextStyle(color: Colors.grey[600])));
        }

        return ListView.builder(
          itemCount: snapshot.data!.docs.length,
          itemBuilder: (context, index) {
            var doc = snapshot.data!.docs[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              elevation: 2,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                leading: CircleAvatar(
                  backgroundColor: Colors.green[100],
                  child: const Icon(Icons.check_circle, color: Colors.green),
                ),
                title: Text(doc['studentName'], style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text("Verified at ${doc['distanceMeters']}m distance", style: TextStyle(color: Colors.grey[600])),
              ),
            );
          },
        );
      },
    );
  }
}
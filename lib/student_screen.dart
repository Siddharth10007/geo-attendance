// student_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_auth/firebase_auth.dart';

class StudentScreen extends StatefulWidget {
  const StudentScreen({super.key});

  @override
  State<StudentScreen> createState() => _StudentScreenState();
}

class _StudentScreenState extends State<StudentScreen> {
  String _searchQuery = '';
  final Map<String, TextEditingController> _pinControllers = {};
  final Map<String, bool> _loadingStates = {};

  Future<void> markAttendance(BuildContext context, String sessionId, double tLat, double tLog, String correctPin) async {
    String enteredPin = _pinControllers[sessionId]?.text.trim() ?? '';

    if (enteredPin != correctPin) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Incorrect Session PIN", style: TextStyle(color: Colors.white)), backgroundColor: Colors.redAccent));
      return;
    }

    setState(() => _loadingStates[sessionId] = true);
    try {
      LocationPermission permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        setState(() => _loadingStates[sessionId] = false);
        return;
      }

      Position studentPos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      // if (studentPos.accuracy < 40.0) {
      //   ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      //       content: Text("GPS signal too weak. Please step near a window and try again.", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      //       backgroundColor: Colors.orange,
      //       behavior: SnackBarBehavior.floating
      //   ));
      //   setState(() => _loadingStates[sessionId] = false);
      //   return; // Stops the function here so it doesn't calculate bad distance
      // }
      double distance = Geolocator.distanceBetween(tLat, tLog, studentPos.latitude, studentPos.longitude);

      if (distance <= 60.0) {
        User? user = FirebaseAuth.instance.currentUser;
        var userDoc = await FirebaseFirestore.instance.collection('users').doc(user!.uid).get();

        await FirebaseFirestore.instance.collection('attendance').doc("${sessionId}_${user.uid}").set({
          'studentName': userDoc.data()!['name'],
          'sessionId': sessionId,
          'distanceMeters': distance.round(),
          'timestamp': FieldValue.serverTimestamp(),
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Attendance Marked Successfully!", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), backgroundColor: Colors.green, behavior: SnackBarBehavior.floating));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Verification Failed. You are ${distance.round()}m away.", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }

    if (mounted) {
      setState(() => _loadingStates[sessionId] = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Available Classes", style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.logout), onPressed: () => FirebaseAuth.instance.signOut())
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              decoration: InputDecoration(
                hintText: "Search for a class...",
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onChanged: (value) => setState(() => _searchQuery = value.toLowerCase()),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('sessions').where('isActive', isEqualTo: true).snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

                var docs = snapshot.data!.docs.where((doc) {
                  return doc['className'].toString().toLowerCase().contains(_searchQuery);
                }).toList();

                if (docs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.search_off, size: 80, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text("No active classes found.", style: TextStyle(fontSize: 18, color: Colors.grey[600])),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    var doc = docs[index];
                    String sessionId = doc.id;

                    _pinControllers.putIfAbsent(sessionId, () => TextEditingController());
                    bool isLoading = _loadingStates[sessionId] ?? false;

                    return StreamBuilder<DocumentSnapshot>(
                        stream: FirebaseFirestore.instance.collection('attendance').doc("${sessionId}_${FirebaseAuth.instance.currentUser!.uid}").snapshots(),
                        builder: (context, attSnapshot) {
                          bool hasCheckedIn = attSnapshot.hasData && attSnapshot.data!.exists;

                          return Card(
                            elevation: 4,
                            margin: const EdgeInsets.only(bottom: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            child: Padding(
                              padding: const EdgeInsets.all(20.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(color: Colors.indigo.withOpacity(0.1), shape: BoxShape.circle),
                                        child: const Icon(Icons.menu_book, color: Colors.indigo, size: 30),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(doc['className'], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                            const SizedBox(height: 4),
                                            const Text("Location tracking active", style: TextStyle(color: Colors.green, fontSize: 12)),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 20),
                                  if (!hasCheckedIn) ...[
                                    TextField(
                                      controller: _pinControllers[sessionId],
                                      keyboardType: TextInputType.number,
                                      maxLength: 4,
                                      decoration: InputDecoration(
                                        hintText: "Enter 4-digit Session PIN",
                                        counterText: "",
                                        filled: true,
                                        fillColor: Colors.grey[100],
                                        prefixIcon: const Icon(Icons.lock_outline),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      icon: Icon(hasCheckedIn ? Icons.check_circle : Icons.my_location),
                                      label: isLoading
                                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                          : Text(hasCheckedIn ? "Attendance Recorded" : "Verify Presence & Check-In", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                      style: ElevatedButton.styleFrom(
                                          backgroundColor: hasCheckedIn ? Colors.green : Colors.indigo,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(vertical: 16),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))
                                      ),
                                      onPressed: (hasCheckedIn || isLoading) ? null : () => markAttendance(context, doc.id, doc['teacherLat'], doc['teacherLog'], doc['sessionPin']),
                                    ),
                                  )
                                ],
                              ),
                            ),
                          );
                        }
                    );
                  },
                );
              },
            ),
          )
        ],
      ),
    );
  }
}
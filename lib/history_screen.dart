import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// --------------------------------------------------------
// SCREEN 1: List of Past Sessions
// --------------------------------------------------------
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    User? user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Session History", style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: StreamBuilder<QuerySnapshot>(
        // Query: Get only THIS teacher's sessions, newest first
        stream: FirebaseFirestore.instance.collection('sessions')
            .where('teacherId', isEqualTo: user!.uid)
            .orderBy('timestamp', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            print("FIRESTORE ERROR: ${snapshot.error}");
            return Center(
                child: Text(
                    "Database Index Required!\nCheck your console for the magic link.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)
                )
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.data!.docs.isEmpty) return const Center(child: Text("You haven't taught any classes yet."));

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (context, index) {
              var doc = snapshot.data!.docs[index];
              bool isActive = doc['isActive'];

              // Safely format the date
              Timestamp? t = doc['timestamp'] as Timestamp?;
              DateTime date = t?.toDate() ?? DateTime.now();
              String dateString = "${date.day}/${date.month}/${date.year} - ${date.hour}:${date.minute.toString().padLeft(2, '0')}";

              return Card(
                elevation: 3,
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  leading: Icon(
                    isActive ? Icons.sensors : Icons.folder_copy,
                    color: isActive ? Colors.green : Colors.indigo,
                    size: 30,
                  ),
                  title: Text(doc['className'], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  subtitle: Text(dateString),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {
                    // Open the Details Screen when tapped
                    Navigator.push(context, MaterialPageRoute(
                      builder: (context) => SessionDetailsScreen(
                        sessionId: doc.id,
                        className: doc['className'],
                        dateString: dateString,
                      ),
                    ));
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// --------------------------------------------------------
// SCREEN 2: The DataTable (Student List)
// --------------------------------------------------------
class SessionDetailsScreen extends StatelessWidget {
  final String sessionId;
  final String className;
  final String dateString;

  const SessionDetailsScreen({super.key, required this.sessionId, required this.className, required this.dateString});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(className),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            color: Colors.indigo.withOpacity(0.1),
            child: Text("Date: $dateString\nSession ID: $sessionId", style: TextStyle(color: Colors.indigo[800], fontWeight: FontWeight.w500)),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              // Query: Get attendance just for THIS specific session
              stream: FirebaseFirestore.instance.collection('attendance')
                  .where('sessionId', isEqualTo: sessionId)
                  .orderBy('timestamp', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                if (snapshot.data!.docs.isEmpty) return const Center(child: Text("No students marked attendance for this session."));

                // We wrap the DataTable in a horizontal scroll view in case student names are very long
                return SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowColor: MaterialStateProperty.all(Colors.grey[200]),
                      columns: const [
                        DataColumn(label: Text("Student Name", style: TextStyle(fontWeight: FontWeight.bold))),
                        DataColumn(label: Text("Distance", style: TextStyle(fontWeight: FontWeight.bold))),
                        DataColumn(label: Text("Check-In Time", style: TextStyle(fontWeight: FontWeight.bold))),
                      ],
                      rows: snapshot.data!.docs.map((doc) {
                        Timestamp? t = doc['timestamp'] as Timestamp?;
                        DateTime time = t?.toDate() ?? DateTime.now();
                        String timeString = "${time.hour}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}";

                        return DataRow(cells: [
                          DataCell(Text(doc['studentName'], style: const TextStyle(fontWeight: FontWeight.bold))),
                          DataCell(Text("${doc['distanceMeters']}m", style: const TextStyle(color: Colors.green))),
                          DataCell(Text(timeString)),
                        ]);
                      }).toList(),
                    ),
                  ),
                );
              },
            ),
          )
        ],
      ),
    );
  }
}
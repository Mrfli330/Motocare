import 'package:flutter/material.dart';
import 'package:motocare/data/database/database_helper.dart';

/// Layar diagnostik sementara untuk investigasi runtime dashboard User.
/// Menampilkan hanya metadata (User ID, jumlah baris, status query) —
/// TIDAK menampilkan data sensitif (password, Recovery Code, private key,
/// atau isi catatan pengguna).
class DiagnosticScreen extends StatefulWidget {
  final int userId;
  const DiagnosticScreen({super.key, required this.userId});

  @override
  State<DiagnosticScreen> createState() => _DiagnosticScreenState();
}

class _DiagnosticScreenState extends State<DiagnosticScreen> {
  String _status = "Loading...";
  int _maintenanceCount = 0;
  int _reminderCount = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDiagnostics();
  }

  Future<void> _loadDiagnostics() async {
    setState(() {
      _status = "Loading...";
      _error = null;
    });
    try {
      final db = await DatabaseHelper.instance.database;
      final maint = await db.query(
        'maintenance_records',
        columns: ['id'],
        where: 'user_id = ?',
        whereArgs: [widget.userId],
      );
      final rem = await db.query(
        'reminders',
        columns: ['id'],
        where: 'user_id = ?',
        whereArgs: [widget.userId],
      );
      if (!mounted) return;
      setState(() {
        _maintenanceCount = maint.length;
        _reminderCount = rem.length;
        _status = "OK";
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = "Error";
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Diagnostik Dashboard")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "User ID: ${widget.userId}",
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            Text(
              "Status DB: $_status",
              style: TextStyle(
                color: _status == "OK" ? Colors.green : Colors.red,
              ),
            ),
            if (_error != null)
              Text("Error: $_error", style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 20),
            ListTile(
              title: const Text("Total Maintenance"),
              trailing: Text("$_maintenanceCount"),
            ),
            ListTile(
              title: const Text("Total Reminders"),
              trailing: Text("$_reminderCount"),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _loadDiagnostics,
              child: const Text("Refresh"),
            ),
          ],
        ),
      ),
    );
  }
}

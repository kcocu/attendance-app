import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';

const String baseUrl = 'https://attendance-server-h8e3.onrender.com/api';

void main() => runApp(const AttendanceApp());

class AttendanceApp extends StatelessWidget {
  const AttendanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '출석 체크',
      theme: ThemeData(
        colorSchemeSeed: Colors.blue,
        useMaterial3: true,
      ),
      home: const AttendancePage(),
    );
  }
}

class AttendancePage extends StatefulWidget {
  const AttendancePage({super.key});

  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  final _nameController = TextEditingController();
  bool _nameSaved = false;
  List<Map<String, dynamic>> _records = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadName();
  }

  Future<void> _loadName() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('userName') ?? '';
    if (saved.isNotEmpty) {
      _nameController.text = saved;
      setState(() => _nameSaved = true);
      _fetchRecords();
    }
  }

  Future<void> _saveName() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('userName', name);
    setState(() => _nameSaved = true);
    _fetchRecords();
  }

  Future<void> _resetName() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('userName');
    _nameController.clear();
    setState(() {
      _nameSaved = false;
      _records = [];
    });
  }

  Future<void> _record(String type) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    setState(() => _loading = true);
    try {
      final now = DateTime.now().toIso8601String();
      final res = await http.post(
        Uri.parse('$baseUrl/attendance'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'name': name, 'type': type, 'timestamp': now}),
      );
      if (res.statusCode == 200) {
        _fetchRecords();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(type == 'in' ? '출근 기록됨' : '퇴근 기록됨')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('오류: $e')),
        );
      }
    }
    setState(() => _loading = false);
  }

  Future<void> _fetchRecords() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/attendance?name=${Uri.encodeComponent(name)}&date=$today'),
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List;
        setState(() {
          _records = list.cast<Map<String, dynamic>>();
        });
      }
    } catch (_) {}
  }

  Future<void> _showHistory() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/attendance?name=${Uri.encodeComponent(name)}'),
      );
      if (res.statusCode == 200) {
        final list = (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
        // 날짜별로 그룹핑
        final Map<String, List<Map<String, dynamic>>> grouped = {};
        for (final r in list) {
          final date = r['timestamp'].toString().substring(0, 10);
          grouped.putIfAbsent(date, () => []);
          grouped[date]!.add(r);
        }
        if (!mounted) return;
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (ctx) => DraggableScrollableSheet(
            initialChildSize: 0.7,
            maxChildSize: 0.9,
            minChildSize: 0.4,
            expand: false,
            builder: (ctx, scrollController) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('출석 기록', style: Theme.of(context).textTheme.titleLarge),
                ),
                const Divider(height: 1),
                Expanded(
                  child: grouped.isEmpty
                      ? const Center(child: Text('기록 없음'))
                      : ListView.builder(
                          controller: scrollController,
                          itemCount: grouped.length,
                          itemBuilder: (ctx, i) {
                            final date = grouped.keys.elementAt(i);
                            final dayRecords = grouped[date]!;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                                  child: Text(date,
                                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          )),
                                ),
                                ...dayRecords.map((r) {
                                  final isIn = r['type'] == 'in';
                                  return ListTile(
                                    dense: true,
                                    leading: Icon(
                                      isIn ? Icons.login : Icons.logout,
                                      color: isIn ? Colors.green : Colors.red,
                                      size: 20,
                                    ),
                                    title: Text(isIn ? '출근' : '퇴근'),
                                    trailing: Text(_formatTime(r['timestamp'])),
                                  );
                                }),
                                const Divider(height: 1),
                              ],
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('오류: $e')),
        );
      }
    }
  }

  String _formatTime(String iso) {
    try {
      final dt = DateTime.parse(iso);
      return DateFormat('HH:mm:ss').format(dt);
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('출석 체크'),
        centerTitle: true,
        actions: _nameSaved
            ? [
                IconButton(
                  icon: const Icon(Icons.history),
                  tooltip: '기록 가져오기',
                  onPressed: _showHistory,
                ),
                IconButton(
                  icon: const Icon(Icons.edit),
                  tooltip: '이름 변경',
                  onPressed: _resetName,
                ),
              ]
            : null,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // 이름 입력
            if (!_nameSaved) ...[
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: '이름 또는 전화번호',
                  border: OutlineInputBorder(),
                  hintText: '홍길동 / 010-1234-5678',
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saveName,
                  child: const Text('저장'),
                ),
              ),
            ] else ...[
              Text(
                _nameController.text,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ],
            const SizedBox(height: 32),

            // 출근/퇴근 버튼
            if (_nameSaved) ...[
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 80,
                      child: FilledButton.icon(
                        onPressed: _loading ? null : () => _record('in'),
                        icon: const Icon(Icons.login, size: 28),
                        label: const Text('출근', style: TextStyle(fontSize: 20)),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.green,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: SizedBox(
                      height: 80,
                      child: FilledButton.icon(
                        onPressed: _loading ? null : () => _record('out'),
                        icon: const Icon(Icons.logout, size: 28),
                        label: const Text('퇴근', style: TextStyle(fontSize: 20)),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),

              // 오늘 기록
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '오늘 기록 (${DateFormat('yyyy-MM-dd').format(DateTime.now())})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _records.isEmpty
                    ? const Center(child: Text('기록 없음'))
                    : ListView.builder(
                        itemCount: _records.length,
                        itemBuilder: (context, i) {
                          final r = _records[i];
                          final isIn = r['type'] == 'in';
                          return ListTile(
                            leading: Icon(
                              isIn ? Icons.login : Icons.logout,
                              color: isIn ? Colors.green : Colors.red,
                            ),
                            title: Text(isIn ? '출근' : '퇴근'),
                            trailing: Text(
                              _formatTime(r['timestamp']),
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          );
                        },
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }
}

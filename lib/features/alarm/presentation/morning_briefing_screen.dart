import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/briefing_repository.dart';
import '../domain/alarm_state.dart';
import 'alarm_theme.dart';

class MorningBriefingScreen extends StatefulWidget {
  const MorningBriefingScreen({
    super.key,
    required this.controller,
    required this.repository,
    required this.onDone,
  });
  final AlarmSessionController controller;
  final BriefingRepository repository;
  final VoidCallback onDone;
  @override
  State<MorningBriefingScreen> createState() => _MorningBriefingScreenState();
}

class _MorningBriefingScreenState extends State<MorningBriefingScreen> {
  List<Map<String, dynamic>> _tasks = [];
  bool _loading = true;
  String? _status;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final cached = await widget.repository.cached();
      if (mounted) {
        setState(() {
          _tasks = cached;
          _loading = false;
          _status = 'Dữ liệu đã lưu trên máy';
        });
      }
    } catch (_) {}
    try {
      final fresh = await widget.repository.refresh();
      if (mounted) {
        setState(() {
          _tasks = fresh;
          _loading = false;
          _status = 'Đã đồng bộ từ Drive';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _status = 'Đang dùng dữ liệu trên máy. Chưa đồng bộ được Drive.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 24),
            const Icon(Icons.wb_sunny_outlined, color: alarmAccent, size: 48),
            const SizedBox(height: 24),
            const Text(
              'Chào ngày mới!',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
            ),
            AlarmFeedback(c.feedback),
            const SizedBox(height: 24),
            if (c.sentence.isNotEmpty) ...[
              Text(
                c.word?.word ?? '',
                style: const TextStyle(
                  fontSize: 24,
                  color: alarmAccent,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Bạn đã viết\n${c.sentence}',
                style: const TextStyle(height: 1.6),
              ),
              if (c.corrected.isNotEmpty && c.corrected != c.sentence) ...[
                const SizedBox(height: 16),
                Text(
                  'Câu sửa của Z\n${c.corrected}',
                  style: const TextStyle(height: 1.6),
                ),
              ],
              const SizedBox(height: 32),
            ],
            const Text(
              'Việc ưu tiên hôm nay',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            if (_status != null)
              Text(
                _status!,
                style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
              ),
            if (_loading)
              const LinearProgressIndicator()
            else if (_tasks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('Chưa có việc hôm nay trong dữ liệu đã lưu.'),
              ),
            for (var i = 0; i < _tasks.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.check_box_outline_blank),
                title: Text(_tasks[i]['title'] as String? ?? ''),
                subtitle: Text(_tasks[i]['ai'] as String? ?? ''),
              ),
            const SizedBox(height: 32),
            FilledButton(
              onPressed: widget.onDone,
              child: const Text('Xong, bắt đầu ngày mới'),
            ),
          ],
        ),
      ),
    );
  }
}

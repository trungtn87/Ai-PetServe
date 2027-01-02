import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/alarm_platform.dart';
import '../domain/manage_alarm_tool.dart';
import 'alarm_theme.dart';
import 'countdown_screen.dart';

class AlarmListScreen extends StatefulWidget {
  const AlarmListScreen({
    super.key,
    required this.platform,
    this.create = false,
    this.time,
  });
  final bool create;

  /// Giờ HH:mm điền sẵn khi mở từ Chat.
  final String? time;
  final AlarmPlatform platform;
  @override
  State<AlarmListScreen> createState() => _AlarmListScreenState();
}

class _AlarmListScreenState extends State<AlarmListScreen>
    with WidgetsBindingObserver {
  List<Map<String, dynamic>> _alarms = [];
  Map<String, bool> _permissions = {};
  bool _loading = true, _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(
      _load().then((_) {
        if (!mounted ||
            !widget.create ||
            !widget.platform.supported ||
            _error != null) {
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_busy && ModalRoute.of(context)?.isCurrent == true) {
            unawaited(_edit(null, widget.time));
          }
        });
      }),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    if (!widget.platform.supported) {
      setState(() {
        _loading = false;
        _error = 'Báo thức Z hiện chỉ hỗ trợ Android.';
      });
      return;
    }
    try {
      final alarms = await widget.platform.list();
      final permissions = await widget.platform.permissions();
      alarms.sort(
        (a, b) => (a['time_hhmm'] as String? ?? '').compareTo(
          b['time_hhmm'] as String? ?? '',
        ),
      );
      if (mounted) {
        setState(() {
          _alarms = alarms;
          _permissions = permissions;
          _loading = false;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Không đọc được báo thức. Bấm tải lại để thử.';
        });
      }
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e.toString().contains('tải lại')
              ? 'Lịch đã thay đổi. Hãy tải lại trước khi sửa.'
              : 'Chưa lưu được báo thức. Kiểm tra quyền báo thức chính xác và thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? existing, String? start]) async {
    final parsed = (existing?['time_hhmm'] as String? ?? start ?? '07:00')
        .split(':');
    final time = await showTimePicker(
      context: context,
      builder: (context, child) => Theme(data: alarmTheme(), child: child!),
      initialTime: TimeOfDay(
        hour: int.parse(parsed[0]),
        minute: int.parse(parsed[1]),
      ),
    );
    if (time == null || !mounted) return;
    var englishMission = existing?['englishMission'] != false;
    var label = existing?['label'] as String? ?? 'Bắt đầu ngày mới';
    final days = (existing?['repeat_days'] as List? ?? []).cast<int>().toSet();
    final config = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: alarmBackground,
      builder: (context) => Theme(
        data: alarmTheme(),
        child: StatefulBuilder(
          builder: (context, update) => SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                24,
                24,
                MediaQuery.viewInsetsOf(context).bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        color: Color(0xFFF3F4F6),
                        fontFamily: 'BeVietnamPro',
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      initialValue: label,
                      onChanged: (value) => label = value,
                      maxLength: 100,
                      decoration: const InputDecoration(
                        labelText: 'Nhãn báo thức',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Lặp lại · bỏ trống để báo một lần',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (var day = 1; day <= 7; day++)
                          FilterChip(
                            label: Text(day == 7 ? 'CN' : 'T${day + 1}'),
                            selected: days.contains(day),
                            onSelected: (selected) => update(() {
                              selected ? days.add(day) : days.remove(day);
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Nhiệm vụ tiếng Anh'),
                      subtitle: Text(
                        englishMission
                            ? 'Làm bài để tắt chuông'
                            : 'Chạm một lần để tắt chuông',
                      ),
                      value: englishMission,
                      onChanged: (value) =>
                          update(() => englishMission = value),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, {
                        'label': label.trim(),
                        'englishMission': englishMission,
                        'repeat_days': days.toList()..sort(),
                      }),
                      child: const Text('Lưu báo thức'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (config == null || !mounted) return;
    final hhmm =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    await _act(() async {
      final next = ManageAlarmTool.nextTrigger(
        hhmm,
        (config['repeat_days'] as List).cast<int>(),
        DateTime.now(),
      );
      await widget.platform.invoke<void>(
        existing == null ? 'scheduleAlarm' : 'editAlarm',
        {
          if (existing != null) 'expectedRevision': existing['revision'] ?? 0,
          'id': existing?['id'] ?? 'z_${DateTime.now().microsecondsSinceEpoch}',
          'time_hhmm': hhmm,
          'triggerAtMillis': next.millisecondsSinceEpoch,
          ...config,
          'volumePercent': existing?['volumePercent'] ?? 80,
        },
      );
    });
  }

  Widget _permissionTile(String key, String label) {
    final priority =
        key == 'dndAlarmAllowed' && _permissions['dndPriority'] == true;
    final allowed = _permissions[key] == true;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: priority
          ? const Icon(Icons.info_outline, color: Color(0xFF9CA3AF))
          : Icon(
              allowed ? Icons.check_circle_outline : Icons.error_outline,
              color: allowed ? alarmAccent : alarmWarning,
            ),
      title: Text(priority ? 'Không làm phiền đang ở chế độ Ưu tiên' : label),
      subtitle: priority
          ? const Text(
              'Bạn có thể kiểm tra xem báo thức có được phép reo không.',
            )
          : null,
      trailing: allowed && !priority
          ? null
          : TextButton(
              onPressed: () => _act(() async {
                await widget.platform.invoke<void>('requestPermission', {
                  'permission': key,
                });
              }),
              child: Text(priority ? 'Kiểm tra' : 'Cài đặt'),
            ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: alarmTheme(),
    child: Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(
          title: const Text('Báo thức với Z'),
          actions: [
            IconButton(
              tooltip: 'Tải lại',
              onPressed: _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        floatingActionButton: widget.platform.supported
            ? FloatingActionButton.extended(
                onPressed: _busy ? null : _edit,
                icon: const Icon(Icons.add_alarm),
                label: const Text('Thêm báo thức'),
              )
            : null,
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
                  children: [
                    CountdownTile(platform: widget.platform),
                    const SizedBox(height: 16),
                    const Text(
                      'Sẵn sàng đánh thức bạn',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Chuông và nhiệm vụ dự phòng chạy trên máy. Mỗi lần thức dậy, học thêm một từ.',
                      style: TextStyle(color: Color(0xFF9CA3AF), height: 1.6),
                    ),
                    const SizedBox(height: 20),
                    for (final entry in const {
                      'exactAlarm': 'Báo thức chính xác',
                      'notification': 'Thông báo',
                      'batteryOptimization': 'Không hạn chế pin',
                      'fullScreenIntent': 'Hiện toàn màn hình',
                      'dndAlarmAllowed': 'Cho phép báo thức trong DND',
                    }.entries)
                      _permissionTile(entry.key, entry.value),
                    TextButton.icon(
                      onPressed: () => _act(() async {
                        await widget.platform.invoke<void>(
                          'requestPermission',
                          {'permission': 'autostart'},
                        );
                      }),
                      icon: const Icon(Icons.settings_outlined),
                      label: const Text('Kiểm tra tự khởi động theo hãng máy'),
                    ),
                    const Divider(height: 40),
                    if (_error != null) AlarmFeedback(_error!),
                    if (_alarms.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Text(
                          'Chưa có báo thức. Thêm giờ thức dậy đầu tiên của bạn.',
                          style: TextStyle(fontSize: 18, height: 1.6),
                        ),
                      ),
                    for (final alarm in _alarms)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Container(
                          decoration: BoxDecoration(
                            color: alarmSurface,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      onTap: _busy ? null : () => _edit(alarm),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            alarm['time_hhmm'] as String? ??
                                                '--:--',
                                            style: const TextStyle(
                                              fontSize: 40,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(alarm['label'] as String? ?? ''),
                                          if (alarm['englishMission'] == false)
                                            const Text(
                                              'Chỉ đổ chuông',
                                              style: TextStyle(
                                                color: alarmAccent,
                                              ),
                                            ),
                                          if (alarm['missed'] == true)
                                            const Text('Đã lỡ'),
                                          const SizedBox(height: 6),
                                          Text(
                                            (alarm['repeat_days'] as List? ??
                                                        [])
                                                    .isEmpty
                                                ? 'Một lần'
                                                : (alarm['repeat_days'] as List)
                                                      .map(
                                                        (d) => d == 7
                                                            ? 'CN'
                                                            : 'T${(d as int) + 1}',
                                                      )
                                                      .join(' · '),
                                            style: const TextStyle(
                                              color: Color(0xFF9CA3AF),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Switch(
                                    value: alarm['enabled'] == true,
                                    onChanged: _busy
                                        ? null
                                        : (value) => _act(() async {
                                            await ManageAlarmTool(
                                              widget.platform,
                                            ).execute({
                                              'action': 'toggle',
                                              'alarm_id': alarm['id'],
                                              'expectedRevision':
                                                  alarm['revision'] ?? 0,
                                              'enabled': value,
                                            });
                                          }),
                                  ),
                                ],
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: IconButton(
                                  tooltip: 'Xóa báo thức',
                                  onPressed: _busy
                                      ? null
                                      : () => _act(() async {
                                          await widget.platform.invoke<void>(
                                            'cancelAlarm',
                                            {
                                              'id': alarm['id'],
                                              'delete': true,
                                              'expectedRevision':
                                                  alarm['revision'] ?? 0,
                                            },
                                          );
                                        }),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    ),
  );
}

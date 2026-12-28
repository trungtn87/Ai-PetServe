import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../domain/alarm_state.dart';
import 'alarm_theme.dart';

class AlarmRingingScreen extends StatefulWidget {
  const AlarmRingingScreen({super.key, required this.controller, this.clock});
  final AlarmSessionController controller;
  final DateTime Function()? clock;
  @override
  State<AlarmRingingScreen> createState() => _AlarmRingingScreenState();
}

class _AlarmRingingScreenState extends State<AlarmRingingScreen> {
  Timer? _hold;
  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = (widget.clock ?? DateTime.now)();
    final c = widget.controller;
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 64),
                  Text(
                    '${now.weekday == 7 ? "Chủ nhật" : "Thứ ${now.weekday + 1}"}, ${now.day}/${now.month}/${now.year}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF9CA3AF)),
                  ),
                  const Spacer(),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontSize: 64,
                        fontWeight: FontWeight.bold,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    c.label.isEmpty ? 'Bắt đầu ngày mới cùng Z' : c.label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22),
                  ),
                  const SizedBox(height: 12),
                  if (c.englishMission)
                    const Text(
                      'Một câu tiếng Anh để đánh thức tâm trí.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF9CA3AF)),
                    ),
                  const Spacer(),
                  AlarmFeedback(c.feedback),
                  if (!c.englishMission)
                    FilledButton(
                      onPressed: c.busy
                          ? null
                          : () async {
                              if (await c.dismissDirectly() &&
                                  context.mounted) {
                                Navigator.pop(context);
                              }
                            },
                      child: const Text('TẮT BÁO THỨC'),
                    )
                  else
                    FilledButton(
                      onPressed: c.busy ? null : c.mission,
                      child: const Text('LÀM NHIỆM VỤ VỚI Z'),
                    ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
            if (c.englishMission)
              Positioned(
                top: 4,
                right: 8,
                child: Semantics(
                  label: 'Cửa thoát khẩn cấp. Nhấn giữ 5 giây.',
                  button: true,
                  child: Listener(
                    onPointerDown: (_) {
                      _hold?.cancel();
                      _hold = Timer(const Duration(seconds: 5), c.emergency);
                    },
                    onPointerUp: (_) => _hold?.cancel(),
                    onPointerCancel: (_) => _hold?.cancel(),
                    child: const SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(0xFF63676D),
                            shape: BoxShape.circle,
                          ),
                          child: SizedBox(width: 10, height: 10),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

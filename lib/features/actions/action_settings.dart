import 'package:material_ui/material_ui.dart';

import '../memory/memory_repository.dart';
import '../memory/conversation_events.dart';
import 'coordinator.dart';
import 'plan.dart';
import 'action_card.dart';

class ActionSettings extends StatefulWidget {
  const ActionSettings(this.repository, {super.key});
  final ChatMemoryRepository repository;
  @override
  State<ActionSettings> createState() => _ActionSettingsState();
}

class _ActionSettingsState extends State<ActionSettings> {
  late final slot = ActionSlot(widget.repository);
  late final runner = ActionRunner(slot);
  bool? enabled;
  List<Json>? rows;
  String message = '';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool list = false}) async {
    try {
      final value = (await slot.read()).$1;
      final items = list ? await runner.reminders() : null;
      if (mounted) {
        setState(() {
          enabled = value;
          rows = items;
        });
      }
    } catch (_) {
      if (mounted) setState(() => message = 'Chưa đọc được lịch nhắc.');
    }
  }

  Future<void> change(Json row, bool cancel) async {
    final args = {'id': row['id'], 'expected': row['at']};
    if (cancel) {
      if (await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Hủy lời nhắc?'),
              content: Text(row['title']),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Giữ'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Hủy nhắc'),
                ),
              ],
            ),
          ) !=
          true) {
        return;
      }
    } else {
      final draft = StepDraft(
        Kind.remind,
        row['title'],
        data: {'at': row['at']},
      );
      if (!await editDraft(context, draft)) return;
      args.addAll({'title': draft.label, 'at': draft.data['at']});
    }
    try {
      final result = await runner.platform.invoke<Object>(
        cancel ? 'cancelReminder' : 'putReminder',
        args,
      );
      message = switch (result) {
        true => 'Đã hủy nhắc.',
        'exact' => 'Đã đổi giờ hoặc nội dung.',
        'approx' => 'Android sẽ nhắc gần giờ đã chọn.',
        _ => 'Không đổi được. Kiểm tra lịch và quyền thông báo.',
      };
    } catch (_) {
      message = 'Cần kiểm tra lại lịch.';
    }
    await load(list: true);
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      title: const Text('AI · Xử lý nhiều việc'),
      leading: const Icon(Icons.checklist_rounded),
      onExpansionChanged: (open) {
        if (open) load(list: true);
      },
      children: [
        SwitchListTile(
          title: const Text('Tách lệnh trong Mini Chat'),
          subtitle: const Text(
            'Tối đa 3 việc. Tắt để bỏ thẻ đang chờ, giữ các việc đã làm.',
          ),
          value: enabled ?? false,
          onChanged: enabled == null
              ? null
              : (v) async {
                  await slot.enable(v);
                  ConversationEvents.changed();
                  if (mounted) setState(() => enabled = v);
                },
        ),
        ListTile(
          title: const Text('Nhắc cá nhân một lần'),
          trailing: IconButton(
            onPressed: () => load(list: true),
            icon: const Icon(Icons.refresh),
            tooltip: 'Tải lại',
          ),
        ),
        if (message.isNotEmpty) Text(message),
        if (rows?.isEmpty == true)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Chưa có lời nhắc.'),
          ),
        for (final r in rows ?? <Json>[])
          ListTile(
            title: Text(r['title']),
            subtitle: Text(stamp(DateTime.fromMillisecondsSinceEpoch(r['at']))),
            onTap: () => change(r, false),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Hủy nhắc',
              onPressed: () => change(r, true),
            ),
          ),
      ],
    ),
  );
}

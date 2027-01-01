import 'package:material_ui/material_ui.dart';

import '../memory/memory_repository.dart';
import '../memory/conversation_events.dart';
import '../tasks/tasks_screen.dart';
import 'coordinator.dart';
import 'phrase_screen.dart';

class ActionSettings extends StatefulWidget {
  const ActionSettings(this.repository, {super.key});
  final ChatMemoryRepository repository;

  @override
  State<ActionSettings> createState() => _ActionSettingsState();
}

class _ActionSettingsState extends State<ActionSettings> {
  late final slot = ActionSlot(widget.repository);
  bool? enabled;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final value = (await slot.read()).$1;
    if (mounted) setState(() => enabled = value);
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      title: const Text('Nhiều việc trong một câu'),
      leading: const Icon(Icons.checklist_rounded),
      children: [
        SwitchListTile(
          title: const Text('Tách lệnh trong Mini Chat'),
          subtitle: const Text(
            'Tối đa 3 việc. Câu nào Z chưa hiểu thì AI đọc giúp rồi chờ bạn bấm Làm. Tắt để bỏ thẻ đang chờ, giữ các việc đã làm.',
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
          title: const Text('Cách nói Z đã học'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => const PhraseScreen()),
          ),
        ),
        ListTile(
          title: const Text('Việc'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(
            context,
          ).push<void>(MaterialPageRoute(builder: (_) => const TasksScreen())),
        ),
      ],
    ),
  );
}

import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'local.dart';

String _time(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)}/${t.year} · ${two(t.hour)}:${two(t.minute)}';
}

class MemoryScreen extends StatelessWidget {
  const MemoryScreen({
    super.key,
    required this.memory,
    required this.otherGroups,
  });
  final ZMemory memory;
  final Widget otherGroups;

  Future<void> _notes(BuildContext context) async {
    if (memory.privateOn) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Dừng lưu ghi chú?'),
          content: const Text(
            'Xóa khóa sao lưu trên điện thoại này. Ghi chú trên máy và bản mã trên Drive vẫn còn. Cần mật khẩu để dùng lại bản mã.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Tắt và quên khóa'),
            ),
          ],
        ),
      );
      if (ok == true) await memory.disableNotes();
    } else {
      final password = await showDialog<String>(
        context: context,
        builder: (_) => const _Password(),
      );
      if (password != null) await memory.enableNotes(password);
    }
    if (context.mounted && memory.notice != null) {
      _show(context, memory.notice!);
    }
  }

  void _show(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _review(BuildContext context, MemoryGroup group) async {
    final plan = await memory.preview(group);
    if (!context.mounted) return;
    if (plan == null) {
      if (memory.notice != null) _show(context, memory.notice!);
      return;
    }
    final index = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('${group.label} trên Drive'),
        children: [
          for (final (i, version) in plan.versions.indexed)
            ListTile(
              title: Text(i == 0 ? 'Bản mới nhất' : 'Bản liền trước'),
              subtitle: Text('${version.count} mục · ${_time(version.time)}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(context, i),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
        ],
      ),
    );
    if (index == null || !context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Chép ${plan.versions[index].count} mục về máy?'),
        scrollable: true,
        content: Text(
          '${group.label} · ${_time(plan.versions[index].time)}\n\n${group.info}\n\nZ giữ dữ liệu đang có và dừng nếu gặp xung đột.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Chép về'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final result = await memory.restore(plan, previous: index == 1);
    if (context.mounted) {
      _show(context, result ?? memory.notice ?? 'Hãy thử lại.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Bộ nhớ của Z')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: memory,
          builder: (context, _) {
            final available = !memory.busy && memory.connected;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Card(
                  color: palette.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              memory.connected
                                  ? Icons.cloud_outlined
                                  : Icons.cloud_off_outlined,
                              color: palette.onPrimaryContainer,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                memory.connected
                                    ? 'Đã kết nối Drive'
                                    : 'Chưa kết nối Drive',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: palette.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Z lưu trên máy trước. Khi đang dùng app, Z kiểm tra lúc mở lại và mỗi 3 phút.',
                          style: TextStyle(color: palette.onPrimaryContainer),
                        ),
                        if (memory.pending > 0)
                          Text(
                            '${memory.pending} nhóm cần kiểm tra',
                            style: TextStyle(
                              color: palette.onPrimaryContainer,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          icon: const Icon(Icons.sync),
                          label: const Text('Đồng bộ ngay'),
                          onPressed: available && !memory.paused
                              ? () => memory.sync(force: true)
                              : null,
                        ),
                        if (memory.busy) const LinearProgressIndicator(),
                      ],
                    ),
                  ),
                ),
                if (memory.notice != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      memory.notice!,
                      style: TextStyle(color: palette.error),
                    ),
                  ),
                SwitchListTile(
                  title: const Text('Tự lưu các nhóm bên dưới'),
                  subtitle: const Text(
                    'Bao gồm nhãn báo thức, nội dung việc và lịch sử học. Chỉ lưu ghi chú khi bạn bật mã hóa.',
                  ),
                  value: !memory.paused,
                  onChanged: memory.busy ? null : (on) => memory.setPaused(!on),
                ),
                for (final group in MemoryGroup.values)
                  _group(context, group, available),
                const SizedBox(height: 18),
                Text('Các kho hiện có', style: theme.textTheme.titleMedium),
                const Text(
                  'Mỗi kho giữ lịch lưu và cách khôi phục riêng. Công tắc bên trên chỉ áp dụng cho 5 nhóm mới.',
                ),
                otherGroups,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _group(BuildContext context, MemoryGroup group, bool available) {
    final state = memory.status(group);
    final notes = group == MemoryGroup.notes;
    const icons = [
      Icons.alarm,
      Icons.event_note_outlined,
      Icons.school_outlined,
      Icons.tune,
      Icons.lock_outline,
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icons[group.index], size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    group.label,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (notes)
                  Switch(
                    value: memory.privateOn,
                    onChanged:
                        !memory.busy &&
                            (memory.privateOn || available && !memory.paused)
                        ? (_) => _notes(context)
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              state.message,
              style: state.pending
                  ? TextStyle(color: Theme.of(context).colorScheme.error)
                  : null,
            ),
            if (state.time != null)
              Text(
                _time(state.time!),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (notes && !memory.privateOn)
              const Text('Bật để đặt mật khẩu hoặc mở bản mã có sẵn.')
            else
              TextButton.icon(
                key: ValueKey('preview-${group.name}'),
                onPressed: available ? () => _review(context, group) : null,
                icon: const Icon(Icons.history, size: 19),
                label: const Text('Xem bản lưu'),
              ),
          ],
        ),
      ),
    );
  }
}

class _Password extends StatefulWidget {
  const _Password();
  @override
  State<_Password> createState() => _PasswordState();
}

class _PasswordState extends State<_Password> {
  final password = TextEditingController(), repeat = TextEditingController();
  String? error;
  @override
  void dispose() {
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Bản mã ghi chú riêng'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Đặt mật khẩu hoặc nhập lại mật khẩu đã dùng. Z mã hóa trước khi gửi lên Drive và giữ khóa trên máy. Quên mật khẩu có thể mất quyền đọc bản sao.',
        ),
        for (final field in [password, repeat])
          TextField(
            controller: field,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            maxLength: 512,
            decoration: InputDecoration(
              counterText: '',
              labelText: field == password
                  ? 'Mật khẩu (ít nhất 10 ký tự)'
                  : 'Nhập lại',
              errorText: field == repeat ? error : null,
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (password.text.trim().length < 10 ||
              password.text != repeat.text) {
            setState(() => error = 'Kiểm tra độ dài và hai lần nhập.');
            return;
          }
          Navigator.pop(context, password.text);
        },
        child: const Text('Bật bản mã'),
      ),
    ],
  );
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'commands.dart';
import 'controller.dart';
import 'model.dart';
import 'screen.dart';

/// Kết quả lệnh nhớ, hỏi, quên trong Chat. Chỉ hiện trên máy, không vào lịch sử
/// chat và không gọi AI.
class MemoryReply {
  const MemoryReply._({
    this.saved,
    this.items = const [],
    this.title = '',
    this.forgetting = false,
  });

  final MemoryItem? saved;
  final List<MemoryItem> items;
  final String title;
  final bool forgetting;

  /// Các điều đã gửi kèm một câu hỏi AI, theo nội dung hiện có trên máy.
  static Future<MemoryReply> used(SharedMemory memory, List<String> ids) async {
    await memory.load();
    final items = [
      for (final i in memory.items)
        if (ids.contains(i.id)) i,
    ];
    return MemoryReply._(
      items: items,
      title: items.length == ids.length
          ? 'Z gửi kèm ${ids.length} điều cho AI'
          : 'Z gửi kèm ${ids.length} điều cho AI, ${ids.length - items.length} điều đã quên',
    );
  }

  /// Chạy lệnh. Ném [SharedMemoryIssue] kèm lời báo khi không lưu được.
  static Future<MemoryReply> run(
    SharedMemory memory,
    MemoryCommand command,
  ) async {
    switch (command) {
      case Remember(:final text):
        return MemoryReply._(saved: await memory.add(text));
      case AskMemory(:final topic):
        if (topic.isEmpty) {
          await memory.load();
          final all = memory.items;
          return MemoryReply._(
            items: all.take(5).toList(),
            title: all.isEmpty
                ? 'Z chưa nhớ điều gì.'
                : 'Z đang nhớ ${all.length} điều${all.length > 5 ? ', đây là 5 điều đầu' : ''}',
          );
        }
        final found = await memory.search(topic);
        return MemoryReply._(
          items: found.take(8).toList(),
          title: found.isEmpty
              ? 'Z chưa nhớ điều gì về “$topic”.'
              : 'Z nhớ về “$topic”',
        );
      case ForgetMemory(:final topic):
        final found = await memory.search(topic);
        return MemoryReply._(
          items: found.take(8).toList(),
          forgetting: true,
          title: found.isEmpty
              ? 'Không thấy điều nào về “$topic”.'
              : 'Chọn điều cần quên',
        );
    }
  }
}

/// Dòng báo điều Z vừa tự nhớ, kèm nút Hoàn tác. Đọc chữ từ kho theo mã, nên
/// điều đã quên không còn hiện ở đây.
class AutoMemoryLine extends StatefulWidget {
  const AutoMemoryLine({super.key, required this.memory, required this.id});
  final SharedMemory memory;
  final String id;

  @override
  State<AutoMemoryLine> createState() => _AutoMemoryLineState();
}

class _AutoMemoryLineState extends State<AutoMemoryLine> {
  String _notice = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (!widget.memory.loaded) unawaited(widget.memory.load());
  }

  Future<void> _undo() async {
    setState(() => _busy = true);
    try {
      await widget.memory.forget(widget.id);
      _notice = '';
    } on SharedMemoryIssue catch (e) {
      _notice = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.memory,
    builder: (context, _) {
      if (!widget.memory.loaded) return const SizedBox.shrink();
      final item = widget.memory.items
          .where((i) => i.id == widget.id)
          .firstOrNull;
      const small = TextStyle(fontSize: 12);
      if (item == null) {
        return const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Đã bỏ điều vừa nhớ.', style: small),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text('Đã nhớ: ${item.text}', style: small),
              TextButton(
                key: Key('undo-memory-${widget.id}'),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  alignment: Alignment.centerLeft,
                ),
                onPressed: _busy ? null : () => unawaited(_undo()),
                child: const Text('Hoàn tác', style: small),
              ),
            ],
          ),
          if (_notice.isNotEmpty) Text(_notice, style: small),
        ],
      );
    },
  );
}

class MemoryReplyCard extends StatefulWidget {
  const MemoryReplyCard({
    super.key,
    required this.memory,
    required this.reply,
    required this.onClose,
    this.onOpen,
  });
  final SharedMemory memory;
  final MemoryReply reply;
  final VoidCallback onClose;

  /// Mở màn Điều Z nhớ. Z nổi không có màn này nên để trống.
  final VoidCallback? onOpen;

  @override
  State<MemoryReplyCard> createState() => _MemoryReplyCardState();
}

class _MemoryReplyCardState extends State<MemoryReplyCard> {
  late MemoryItem? _saved = widget.reply.saved;
  final _gone = <String>{};
  String _notice = '';
  bool _busy = false;

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
      _notice = '';
    } on SharedMemoryIssue catch (e) {
      _notice = e.message;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = _saved;
    final now = widget.memory.now();
    return ListView(
      key: const Key('memory-reply'),
      padding: const EdgeInsets.all(12),
      children: [
        if (saved != null) ...[
          Text('Đã nhớ · ${saved.kind.label}: ${saved.text}'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final k in MemoryKind.values)
                ChoiceChip(
                  label: Text(k.label),
                  selected: k == saved.kind,
                  onSelected: (_) => _run(() async {
                    if (k == saved.kind) return;
                    _saved = await widget.memory.edit(saved.id, kind: k);
                  }),
                ),
            ],
          ),
        ] else ...[
          Text(widget.reply.title),
          for (final i in widget.reply.items)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                i.text,
                style: _gone.contains(i.id)
                    ? const TextStyle(decoration: TextDecoration.lineThrough)
                    : null,
              ),
              subtitle: Text(memoryAbout(i, now)),
              trailing: !widget.reply.forgetting
                  ? null
                  : TextButton(
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                              if (_gone.contains(i.id)) {
                                await widget.memory.restore(i.id);
                                _gone.remove(i.id);
                              } else {
                                await widget.memory.forget(i.id);
                                _gone.add(i.id);
                              }
                            }),
                      child: Text(_gone.contains(i.id) ? 'Lấy lại' : 'Quên'),
                    ),
            ),
        ],
        if (_notice.isNotEmpty) Text(_notice),
        Wrap(
          alignment: WrapAlignment.end,
          children: [
            if (widget.onOpen != null)
              TextButton(
                onPressed: widget.onOpen,
                child: const Text('Mở Điều Z nhớ'),
              ),
            if (saved != null)
              TextButton(
                key: const Key('memory-undo'),
                onPressed: _busy
                    ? null
                    : () => unawaited(
                        _run(() async {
                          await widget.memory.forget(saved.id);
                          widget.onClose();
                        }),
                      ),
                child: const Text('Hoàn tác'),
              ),
            TextButton(onPressed: widget.onClose, child: const Text('Xong')),
          ],
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'note_store.dart';

String displayDay(String iso) => iso.split('-').reversed.join('/');

class NoteEditor extends StatefulWidget {
  const NoteEditor({
    super.key,
    required this.store,
    this.note,
    this.initial,
    this.onClose,
    this.source = NoteSource.typed,
  });
  final NoteStore store;
  final PersonalNote? note;
  final NoteFields? initial;
  final VoidCallback? onClose;
  final NoteSource source;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final _original =
      widget.note?.fields ??
      widget.initial ??
      const NoteFields(title: '', body: '');
  late final _title = TextEditingController(text: _original.title);
  late final _body = TextEditingController(text: _original.body);
  late final _tags = TextEditingController(text: _original.tags);
  late final _km = TextEditingController(text: _original.odometer?.toString());
  late NoteKind _kind = _original.kind;
  late String? _day = _original.day, _expiry = _original.expiry;
  late final _id = widget.note?.id ?? NoteStore.newId();
  bool _busy = false;
  String? _error;
  Timer? _watch;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    if (widget.note == null) return;
    _watch = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (_busy ||
          _checking ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      _checking = true;
      try {
        final current = await widget.store.get(_id);
        if (mounted && !_busy && current == null) _close();
      } catch (_) {
        // A transient read error is not a deletion. Saves still check revisions.
      } finally {
        _checking = false;
      }
    });
  }

  void _close() {
    _watch?.cancel();
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      final route = ModalRoute.of(context);
      if (route?.isCurrent == true) {
        Navigator.pop(context);
      } else if (route != null && route.isActive) {
        route.navigator?.removeRoute(route);
      }
    }
  }

  @override
  void dispose() {
    _watch?.cancel();
    for (final c in [_title, _body, _tags, _km]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _chooseDay(bool expiry) async {
    final date = await showDatePicker(
      context: context,
      useRootNavigator: false,
      firstDate: DateTime(1900),
      lastDate: DateTime(2199, 12, 31),
      initialDate:
          DateTime.tryParse((expiry ? _expiry : _day) ?? '') ?? DateTime.now(),
      helpText: expiry ? 'Hết bảo hành' : 'Ngày ghi nhận',
      cancelText: 'Hủy',
      confirmText: 'Chọn',
    );
    if (!mounted || date == null) return;
    final iso = date.toIso8601String().split('T').first;
    setState(() {
      if (expiry) {
        _expiry = iso;
      } else {
        _day = iso;
      }
    });
  }

  Future<String?> _duplicate(List<PersonalNote> matches) => showDialog<String>(
    context: context,
    useRootNavigator: false,
    builder: (ctx) => AlertDialog(
      title: const Text('Nội dung đã có trong sổ'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Chọn ghi chú để thay bằng thông tin đang nhập, hoặc giữ cả hai.',
            ),
            for (final note in matches)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(note.fields.title),
                subtitle: Text(
                  [
                    note.fields.kind.label,
                    if (note.fields.tags.isNotEmpty) note.fields.tags,
                    displayDay(
                      note.modified.toIso8601String().split('T').first,
                    ),
                  ].join(' · '),
                ),
                onTap: () => Navigator.pop(ctx, note.id),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, 'new'),
          child: Text(widget.note == null ? 'Lưu thêm bản mới' : 'Giữ cả hai'),
        ),
      ],
    ),
  );

  Future<bool> _confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(body)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Giữ lại'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _save({bool remove = false}) async {
    if (_busy) return;
    final body = _body.text;
    final title = _title.text.trim();
    final odometer = int.tryParse(_km.text);
    if (!remove &&
        (body.trim().isEmpty ||
            body.length > 50000 ||
            title.length > 200 ||
            _tags.text.length > 300 ||
            (_km.text.isNotEmpty && odometer == null))) {
      setState(() => _error = 'Nhập nội dung và kiểm tra độ dài các trường.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final original = widget.note;
      if (remove) {
        if (original == null ||
            !await _confirm(
              'Xóa ghi chú riêng?',
              '“${original.fields.title}” sẽ bị xóa khỏi sổ trên máy. Không thể hoàn tác.',
              'Xóa',
            )) {
          return;
        }
        if (!mounted) return;
        await widget.store.delete(original);
      } else {
        final fields = NoteFields(
          title: title.isEmpty
              ? body.trim().split('\n').first.characters.take(70).toString()
              : title,
          body: body,
          kind: _kind,
          tags: _tags.text.trim(),
          day: _day,
          expiry: _expiry,
          odometer: odometer,
        );
        Future<void> write(PersonalNote? prior, {bool allow = false}) async {
          await widget.store.save(
            fields,
            id: prior?.id ?? _id,
            source: prior?.source ?? widget.source,
            expectedRevision: prior?.revision,
            allowDuplicate: allow,
          );
        }

        try {
          await write(original);
        } on DuplicateNote catch (e) {
          if (!mounted) return;
          final choice = await _duplicate(e.matches);
          if (choice == null || !mounted) return;
          if (choice == 'new') {
            await write(original, allow: true);
          } else {
            final selected = e.matches.singleWhere((n) => n.id == choice);
            if (!await _confirm(
                  'Cập nhật “${selected.fields.title}”?',
                  'Thay nội dung và các trường của ghi chú đã chọn bằng bản đang nhập. Các ghi chú khác được giữ nguyên.',
                  'Cập nhật',
                ) ||
                !mounted) {
              return;
            }
            await write(selected, allow: true);
          }
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(remove ? 'Đã xóa ghi chú.' : 'Đã lưu trên máy.'),
          ),
        );
        _close();
      }
    } on NoteChanged {
      _error =
          'Ghi chú đã đổi hoặc bị xóa ở cửa sổ khác. Hãy mở lại từ danh sách.';
    } catch (_) {
      _error = 'Chưa cập nhật được sổ. Nội dung đang nhập vẫn còn ở đây.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _dateButton(bool expiry) {
    final value = expiry ? _expiry : _day;
    final label = expiry ? 'Hết bảo hành' : 'Ngày ghi nhận';
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _chooseDay(expiry),
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text(
              value == null ? label : '$label · ${displayDay(value)}',
            ),
          ),
        ),
        if (value != null)
          IconButton(
            tooltip: 'Bỏ ngày',
            icon: const Icon(Icons.close),
            onPressed: () => setState(() {
              if (expiry) {
                _expiry = null;
              } else {
                _day = null;
              }
            }),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    return Scaffold(
      appBar: AppBar(
        title: Text(note == null ? 'Ghi chú mới' : 'Sửa ghi chú'),
        actions: [
          if (note != null)
            IconButton(
              tooltip: 'Xóa ghi chú',
              onPressed: _busy ? null : () => _save(remove: true),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: _busy,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '${(note?.source ?? widget.source).label} · Ghi chú riêng',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _title,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Tiêu đề',
                  hintText: 'Để trống để dùng dòng đầu',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _body,
                minLines: 4,
                maxLines: 10,
                maxLength: 50000,
                decoration: const InputDecoration(
                  labelText: 'Nội dung',
                  alignLabelWithHint: true,
                  hintText: 'Điều bạn muốn nhớ…',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<NoteKind>(
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'Loại'),
                isExpanded: true,
                items: [
                  for (final k in NoteKind.values)
                    DropdownMenuItem(value: k, child: Text(k.label)),
                ],
                onChanged: (k) {
                  if (k != null) setState(() => _kind = k);
                },
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _tags,
                maxLength: 300,
                decoration: const InputDecoration(
                  labelText: 'Nhãn',
                  hintText: 'Xe máy, giấy tờ…',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 16),
              _dateButton(false),
              if (_kind == NoteKind.warranty ||
                  _kind == NoteKind.asset ||
                  _expiry != null)
                _dateButton(true),
              if (_kind == NoteKind.maintenance || _km.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextField(
                    controller: _km,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: 9,
                    decoration: const InputDecoration(
                      labelText: 'Số km',
                      suffixText: 'km',
                      counterText: '',
                    ),
                  ),
                ),
              if (note != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    'Tạo ${displayDay(note.created.toIso8601String().split("T").first)} · Bản ${note.revision}',
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _busy ? null : () => _save(),
                icon: const Icon(Icons.check),
                label: Text(_busy ? 'Đang xử lý…' : 'Lưu trên máy'),
              ),
              TextButton(
                onPressed: _busy ? null : _close,
                child: const Text('Hủy'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

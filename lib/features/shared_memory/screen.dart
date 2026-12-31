import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'commands.dart';
import 'controller.dart';
import 'model.dart';
import 'select.dart';

String _two(int n) => n.toString().padLeft(2, '0');
String memoryDay(int ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${t.day}/${t.month}';
}

String _clock(int ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${_two(t.hour)}:${_two(t.minute)} ${memoryDay(ms)}';
}

String memoryAbout(MemoryItem i, int now) => [
  i.kind.label,
  'ghi trên ${i.from.label}',
  memoryDay(i.at),
  if (i.state == MemoryState.off) 'đang tắt, AI không dùng',
  if (i.expiredAt(now))
    'đã hết hạn, AI không dùng'
  else if (i.until != null)
    'hết hạn ${memoryDay(i.until!)}',
].join(' · ');

/// Dòng "Đã khớp với PC" trên màn Điều Z nhớ và trong Cài đặt.
String memorySyncLine(SharedMemory m) {
  if (m.problem != null) return 'Chưa khớp, xem lý do bên trong';
  if (m.matchedAt == 0) {
    return m.driveOff ? 'Đang giữ trên máy này' : 'Chưa khớp với PC lần nào';
  }
  return 'Đã khớp · ${_clock(m.matchedAt)}';
}

/// Danh sách Điều Z nhớ, giống trang cùng tên trên Z Desk.
class SharedMemoryScreen extends StatefulWidget {
  const SharedMemoryScreen({
    super.key,
    required this.memory,
    this.legacy = '',
    this.query = '',
  });
  final SharedMemory memory;

  /// Chữ trong trang MemoryCore cũ, để xem lại một lần.
  final String legacy;
  final String query;

  static Route<void> route(
    SharedMemory memory, {
    String legacy = '',
    String query = '',
  }) => MaterialPageRoute(
    settings: const RouteSettings(name: 'shared-memory'),
    builder: (_) =>
        SharedMemoryScreen(memory: memory, legacy: legacy, query: query),
  );

  @override
  State<SharedMemoryScreen> createState() => _SharedMemoryScreenState();
}

class _SharedMemoryScreenState extends State<SharedMemoryScreen> {
  SharedMemory get memory => widget.memory;
  late final _search = TextEditingController(text: widget.query);
  MemoryKind? _kind;
  late final _old = splitLegacy(widget.legacy);
  Timer? _poll;

  bool get _hasLegacy =>
      memory.loaded && !memory.book.legacyDone && _old.items.isNotEmpty;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
    // Đang xem danh sách thì hỏi PC thường hơn, để điều vừa thêm hiện sau vài giây.
    _poll = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(memory.sync(drive: false)),
    );
  }

  Future<void> _open() async {
    await memory.load();
    if (!mounted) return;
    unawaited(memory.sync());
    if (_hasLegacy) await _reviewLegacy();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _say(String text, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), action: action, persist: false),
      );
  }

  Future<void> _run(Future<void> Function() job, [String? done]) async {
    try {
      await job();
      if (done != null) _say(done);
    } on SharedMemoryIssue catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Chưa lưu được. Hãy thử lại.');
    }
  }

  Future<void> _reviewLegacy() async {
    final count = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => LegacyReviewScreen(memory: memory, old: _old),
      ),
    );
    if (count != null) _say('Đã lưu $count điều.');
  }

  Future<void> _compose([MemoryItem? item]) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _Editor(memory: memory, item: item, kind: _kind),
  );

  Future<void> _forget(MemoryItem i) => _run(() async {
    await memory.forget(i.id);
    _say(
      'Đã quên. Bạn có 7 ngày để lấy lại.',
      action: SnackBarAction(
        label: 'Hoàn tác',
        onPressed: () => unawaited(_run(() => memory.restore(i.id))),
      ),
    );
  });

  List<MemoryItem> get _shown {
    var items = memory.items;
    final query = _search.text.trim();
    if (query.isNotEmpty) {
      items = searchMemories(items, query, memory.now(), all: true);
    }
    return [
      for (final i in items)
        if (_kind == null || i.kind == _kind) i,
    ];
  }

  Widget _banner(
    IconData icon,
    String text, {
    List<Widget> actions = const [],
  }) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 12),
              Expanded(child: Text(text)),
            ],
          ),
          if (actions.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(children: actions),
            )
          else
            const SizedBox(height: 4),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Điều Z nhớ')),
    floatingActionButton: FloatingActionButton.extended(
      key: const Key('memory-add'),
      onPressed: () => unawaited(_compose()),
      icon: const Icon(Icons.add),
      label: const Text('Thêm'),
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: memory,
        builder: (context, _) {
          final now = memory.now();
          final shown = _shown;
          final always = alwaysChars(memory.book.items, now);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: memory.busy
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        memory.problem == null
                            ? Icons.sync_rounded
                            : Icons.sync_problem_rounded,
                      ),
                title: Text(memorySyncLine(memory)),
                subtitle: memory.outdated
                    ? const Text(
                        'Cập nhật Z Desk để hai máy khớp ngay khi cùng bật.',
                      )
                    : null,
                trailing: TextButton(
                  key: const Key('memory-sync'),
                  onPressed: memory.busy
                      ? null
                      : () => unawaited(memory.sync()),
                  child: const Text('Đồng bộ'),
                ),
              ),
              if (memory.problem case final problem?)
                _banner(
                  Icons.info_outline,
                  problem,
                  actions: [
                    if (memory.other)
                      TextButton(
                        onPressed: () => unawaited(_adopt()),
                        child: const Text('Ghép vào tài khoản này'),
                      ),
                  ],
                ),
              if (_hasLegacy)
                _banner(
                  Icons.history_rounded,
                  'Có ${_old.items.length} điều cũ trong Google Sheet chưa xem lại.',
                  actions: [
                    TextButton(
                      onPressed: () => unawaited(_reviewLegacy()),
                      child: const Text('Xem lại'),
                    ),
                  ],
                ),
              if (always > maxAlwaysChars)
                _banner(
                  Icons.push_pin_outlined,
                  'Điều ghim và điều về bạn đang dài $always ký tự, quá mức $maxAlwaysChars. Bỏ ghim bớt để AI nhận đủ.',
                ),
              for (final i in memory.review)
                _banner(
                  Icons.help_outline,
                  'Máy này đã lâu không khớp với PC. Còn giữ điều này không?\n${i.text}',
                  actions: [
                    TextButton(
                      onPressed: () => unawaited(
                        _run(() => memory.settleReview(i, keep: false)),
                      ),
                      child: const Text('Bỏ'),
                    ),
                    TextButton(
                      onPressed: () => unawaited(
                        _run(() => memory.settleReview(i, keep: true)),
                      ),
                      child: const Text('Giữ'),
                    ),
                  ],
                ),
              TextField(
                key: const Key('memory-search'),
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Tìm trong điều Z nhớ',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Xóa chữ tìm',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(_search.clear),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final k in <MemoryKind?>[null, ...MemoryKind.values])
                    ChoiceChip(
                      label: Text(k?.label ?? 'Tất cả'),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = k),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (memory.loaded && shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    memory.items.isEmpty
                        ? 'Chưa có điều nào. Bấm Thêm, hoặc nhắn Z: “Nhớ giúp mình: báo cáo tuần viết dưới 80 từ”.'
                        : 'Không có điều nào khớp.',
                  ),
                ),
              for (final i in shown) _tile(i, now),
              if (memory.forgotten.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Đã quên trong 7 ngày (${memory.forgotten.length})',
                  ),
                  children: [
                    for (final i in memory.forgotten)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(i.text),
                        subtitle: Text('Quên ${memoryDay(i.at)}'),
                        trailing: TextButton(
                          onPressed: () => unawaited(
                            _run(() => memory.restore(i.id), 'Đã lấy lại.'),
                          ),
                          child: const Text('Lấy lại'),
                        ),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    ),
  );

  Future<void> _adopt() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ghép vào tài khoản này?'),
        content: const Text(
          'Mọi điều đang có trên máy sẽ ghép với bộ nhớ của tài khoản Google đang đăng nhập.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ghép'),
          ),
        ],
      ),
    );
    if (ok == true) await memory.adoptAccount();
  }

  Widget _tile(MemoryItem i, int now) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      key: Key('memory-${i.id}'),
      onTap: () => unawaited(_compose(i)),
      leading: i.pin ? const Icon(Icons.push_pin, size: 20) : null,
      minLeadingWidth: 20,
      title: Text(i.text),
      subtitle: Text(
        i.alt.isEmpty
            ? memoryAbout(i, now)
            : 'Có ${i.alt.length + 1} bản, chạm để chọn · ${memoryAbout(i, now)}',
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'Tùy chọn',
        onSelected: (v) => unawaited(switch (v) {
          'pin' => _run(() => memory.pin(i.id, !i.pin)),
          'on' => _run(() => memory.enable(i.id, i.state != MemoryState.on)),
          'extend' => _run(
            () => memory.extend(i.id),
            'Đã thêm ${nowKeep.inDays} ngày.',
          ),
          _ => _forget(i),
        }),
        itemBuilder: (_) => [
          PopupMenuItem(value: 'pin', child: Text(i.pin ? 'Bỏ ghim' : 'Ghim')),
          PopupMenuItem(
            value: 'on',
            child: Text(i.state == MemoryState.on ? 'Tắt tạm' : 'Bật lại'),
          ),
          if (i.kind == MemoryKind.now)
            const PopupMenuItem(value: 'extend', child: Text('Thêm 14 ngày')),
          const PopupMenuItem(value: 'forget', child: Text('Quên')),
        ],
      ),
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({required this.memory, this.item, this.kind});
  final SharedMemory memory;
  final MemoryItem? item;
  final MemoryKind? kind;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final _text = TextEditingController(text: widget.item?.text);
  late MemoryKind _kind = widget.item?.kind ?? widget.kind ?? MemoryKind.how;
  String? _problem;
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save(Future<Object?> Function() job) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await job();
      if (mounted) Navigator.pop(context);
    } on SharedMemoryIssue catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item, memory = widget.memory;
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            item == null ? 'Thêm điều cần nhớ' : 'Sửa điều này',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          if (item != null && item.alt.isNotEmpty) ...[
            const Text('Hai máy cùng sửa khi chưa khớp. Chọn bản đúng:'),
            for (final (n, t) in [item.text, ...item.alt].indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t),
                trailing: TextButton(
                  onPressed: _saving
                      ? null
                      : () => _save(() => memory.pick(item.id, n - 1)),
                  child: const Text('Dùng'),
                ),
              ),
            const Divider(),
          ],
          TextField(
            key: const Key('memory-text'),
            controller: _text,
            autofocus: item == null,
            minLines: 2,
            maxLines: 6,
            maxLength: maxMemoryText,
            decoration: InputDecoration(
              hintText: 'Ví dụ: Báo cáo tuần viết dưới 80 từ',
              errorText: _problem,
              errorMaxLines: 3,
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final k in MemoryKind.values)
                ChoiceChip(
                  label: Text(k.label),
                  selected: _kind == k,
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('memory-save'),
            onPressed: _saving
                ? null
                : () => _save(
                    () => item == null
                        ? memory.add(_text.text, kind: _kind)
                        : memory.edit(
                            item.id,
                            text: _text.text == item.text ? null : _text.text,
                            kind: _kind,
                          ),
                  ),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }
}

/// Xem lại các dòng cũ trong trang MemoryCore, một lần. Google Sheet giữ nguyên.
class LegacyReviewScreen extends StatefulWidget {
  const LegacyReviewScreen({
    super.key,
    required this.memory,
    required this.old,
  });
  final SharedMemory memory;
  final ({List<({String text, MemoryKind kind})> items, int skipped}) old;

  @override
  State<LegacyReviewScreen> createState() => _LegacyReviewScreenState();
}

class _LegacyReviewScreenState extends State<LegacyReviewScreen> {
  late final _keep = List.filled(widget.old.items.length, true);
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final count = await widget.memory.importLegacy([
        for (final (n, i) in widget.old.items.indexed)
          if (_keep[n]) i,
      ]);
      if (mounted) Navigator.pop(context, count);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is SharedMemoryIssue ? e.message : 'Chưa lưu được. Hãy thử lại.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Xem lại ghi nhớ cũ')),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton(
          key: const Key('legacy-save'),
          onPressed: _saving ? null : _save,
          child: Text('Lưu ${_keep.where((k) => k).length} điều'),
        ),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            'Z tách ghi nhớ trong Google Sheet thành từng điều. Bỏ chọn điều đã cũ rồi bấm Lưu. Google Sheet giữ nguyên, Z không đọc trang đó nữa.'
            '${widget.old.skipped > 0 ? '\n\nĐã bỏ ${widget.old.skipped} điều có mật khẩu, số tiền hoặc số đo sức khỏe.' : ''}',
          ),
        ),
        for (final (n, i) in widget.old.items.indexed)
          CheckboxListTile(
            value: _keep[n],
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(i.text),
            subtitle: Text(i.kind.label),
            onChanged: _saving
                ? null
                : (v) => setState(() => _keep[n] = v ?? false),
          ),
      ],
    ),
  );
}

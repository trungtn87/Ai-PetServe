import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../chat_log/vietnamese_fold.dart';
import 'note_editor.dart';
import 'note_store.dart';

/// For both chat entry points: inspect the original input before logging or
/// submitting it anywhere. The result is a route proposal, never a write.
({String? draft, String? query})? privateNoteCommand(String text) {
  final m = RegExp(
    r'^(?:(?:z|z[eé]t|d[eé]t)(?:\s+(?:ơi|oi|o\u031bi))?[\s,:!]+)?(\S+\s+\S+\s+[^\s:,.!?]+)(?:(?:[:,.!?]\s*|\s+:?\s*)(.*))?$',
    caseSensitive: false,
    dotAll: true,
  ).firstMatch(text.trim());
  if (m == null) return null;
  final value = m[2]?.trim() ?? '';
  return switch (foldVietnamese(m[1]!).replaceAll(RegExp(r'\s+'), ' ')) {
    'tim ghi chu' => (draft: null, query: value),
    'ghi chu rieng' => (draft: value, query: null),
    _ => null,
  };
}

String formatKm(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => '.',
);

class PersonalMemoryScreen extends StatefulWidget {
  const PersonalMemoryScreen({
    super.key,
    this.draft,
    this.query,
    this.store,
    this.initial,
    this.source,
    this.onClose,
  }) : assert(draft == null || query == null),
       assert(initial == null || (query == null && draft == null));

  final String? draft, query;
  final NoteFields? initial;
  final NoteSource? source;
  final NoteStore? store;
  final VoidCallback? onClose;

  @override
  State<PersonalMemoryScreen> createState() => _PersonalMemoryScreenState();
}

class _PersonalMemoryScreenState extends State<PersonalMemoryScreen>
    with WidgetsBindingObserver {
  late final _store = widget.store ?? NoteStore();
  late final _query = TextEditingController(text: widget.query);
  NoteKind? _filter;
  List<PersonalNote>? _items;
  int _request = 0;
  int? _version;
  bool _failed = false;
  Timer? _poll, _debounce;
  bool get _direct => widget.initial != null || widget.draft != null;

  @override
  void initState() {
    super.initState();
    if (!_direct) {
      WidgetsBinding.instance.addObserver(this);
      _resume();
    }
  }

  void _resume() {
    unawaited(_load());
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (_failed || ModalRoute.of(context)?.isCurrent != true) return;
      try {
        final version = await _store.dataVersion();
        if (mounted && version != _version) await _load();
      } catch (_) {
        if (mounted) setState(() => _failed = true);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resume();
    } else {
      _poll?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _debounce?.cancel();
    _query.dispose();
    if (widget.store == null) unawaited(_store.close());
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    final query = _query.text;
    try {
      final version = await _store.dataVersion();
      if (!mounted || request != _request) return;
      final notes = await _store.search(query, kind: _filter);
      if (!mounted || request != _request) return;
      setState(() {
        _items = notes;
        _version = version;
        _failed = false;
      });
    } catch (_) {
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  Future<void> _edit([PersonalNote? note]) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => NoteEditor(store: _store, note: note),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_direct) {
      return NoteEditor(
        store: _store,
        initial: widget.initial ?? NoteFields(title: '', body: widget.draft!),
        source: widget.source ?? NoteSource.chat,
        onClose: widget.onClose,
      );
    }
    final tokens = PetServeTokens.of(context);
    final items = _items;
    final emptyQuery = _filter == null && _query.text.trim().isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ghi chú riêng'),
        actions: [
          IconButton(
            tooltip: 'Nơi lưu dữ liệu',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Nơi lưu ghi chú'),
                content: const Text(
                  'Sổ nằm trong vùng riêng của Z, không có mã hóa riêng trên máy. Chỉ khi bạn bật sao lưu ghi chú trong Bộ nhớ của Z, bản mã hóa mới được gửi lên Drive. Không gửi cho AI. Gỡ ứng dụng sẽ làm mất bản trên máy.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Đã hiểu'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: tokens.accent,
        foregroundColor: tokens.onAccent,
        elevation: 0,
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Thêm ghi chú'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _query,
                maxLength: 120,
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'Tìm cả khi gõ không dấu',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Xóa từ tìm',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _query.clear();
                            unawaited(_load());
                          },
                        ),
                ),
                onChanged: (_) {
                  ++_request;
                  setState(() {});
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 180), _load);
                },
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  for (final k in <NoteKind?>[null, ...NoteKind.values])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(k?.label ?? 'Tất cả'),
                        selected: k == _filter,
                        showCheckmark: false,
                        onSelected: (_) {
                          setState(() => _filter = k);
                          unawaited(_load());
                        },
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _failed
                  ? Center(
                      child: TextButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Chưa đọc được sổ. Thử lại'),
                      ),
                    )
                  : items == null
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              emptyQuery
                                  ? Icons.lock_outline
                                  : Icons.search_off,
                              size: 44,
                              color: tokens.accentText,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              emptyQuery
                                  ? 'Sổ riêng của bạn'
                                  : 'Chưa tìm thấy ghi chú',
                              style: Theme.of(context).textTheme.titleLarge,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              emptyQuery
                                  ? 'Lưu vị trí đồ vật, ngày bảo dưỡng hoặc bảo hành. Mặc định, ghi chú chỉ lưu trên máy này.'
                                  : 'Thử từ ngắn hơn hoặc chọn Tất cả.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 70),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 100),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final n = items[i], f = n.fields;
                          final meta = [
                            f.kind.label,
                            if (f.expiry != null)
                              'Hạn ${displayDay(f.expiry!)}',
                            if (f.odometer != null)
                              '${formatKm(f.odometer!)} km',
                            if (f.tags.isNotEmpty) f.tags,
                          ];
                          return Material(
                            key: ValueKey(n.id),
                            color: tokens.surface,
                            shape: RoundedRectangleBorder(
                              side: BorderSide(color: tokens.border),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => _edit(n),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      meta.join(' · '),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: tokens.accentText,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      f.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    if (f.body.trim() != f.title)
                                      Text(
                                        f.body,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    const SizedBox(height: 9),
                                    Text(
                                      '${n.source.label} · ${displayDay(n.modified.toIso8601String().split("T").first)}',
                                      style: TextStyle(
                                        color: tokens.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

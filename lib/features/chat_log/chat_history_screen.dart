import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'chat_log_store.dart';
import 'chat_log_sync.dart';

String formatLogTime(int epochMs, {bool withDate = true}) {
  final t = DateTime.fromMillisecondsSinceEpoch(epochMs).toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  final time = '${two(t.hour)}:${two(t.minute)}';
  return withDate ? '${two(t.day)}/${two(t.month)}/${t.year} $time' : time;
}

/// Trang "Lịch sử chat": tìm (có dấu hoặc không dấu), xem lại và xóa từng phiên.
class ChatHistoryScreen extends StatefulWidget {
  const ChatHistoryScreen({
    super.key,
    required this.store,
    this.sync,
    this.onChanged,
  });

  final ChatLogStore store;
  final ChatLogSync? sync;

  /// Gọi sau khi xóa một phiên, để khung chat và các isolate khác tải lại.
  final Future<void> Function(bool currentChatChanged)? onChanged;

  @override
  State<ChatHistoryScreen> createState() => _ChatHistoryScreenState();
}

class _ChatHistoryScreenState extends State<ChatHistoryScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<ChatLogSession>? _sessions;
  ChatLogCounts _counts = const ChatLogCounts(pending: 0, deletes: 0);

  @override
  void initState() {
    super.initState();
    widget.sync?.status.addListener(_reloadCounts);
    unawaited(_load());
  }

  @override
  void dispose() {
    widget.sync?.status.removeListener(_reloadCounts);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _reloadCounts() => unawaited(_load());

  Future<void> _load() async {
    final sessions = await widget.store.sessions(query: _search.text);
    final counts = await widget.store.counts();
    if (!mounted) return;
    setState(() {
      _sessions = sessions;
      _counts = counts;
    });
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(_load()),
    );
  }

  Future<void> _open(ChatLogSession session) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ChatSessionScreen(
          store: widget.store,
          session: session,
          sync: widget.sync,
          onChanged: widget.onChanged,
        ),
      ),
    );
    await _load();
    if (deleted == true && mounted) {
      final waiting = (await widget.store.counts()).deletes > 0;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            session.onlyPrivate
                ? 'Đã xóa phiên chat trên máy.'
                : waiting
                ? 'Đã xóa trên máy, đang chờ xóa trên Drive.'
                : 'Đã xóa phiên chat trên máy và trên Drive.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final status = widget.sync?.status.value;
    final notes = <String>[
      if (status?.needsScriptUpdate == true)
        'Cần cập nhật Apps Script để lưu chat lên Drive.'
      else if (status?.error != null)
        status!.error!,
      if (_counts.pending > 0) '${_counts.pending} tin đang chờ lưu lên Drive.',
      if (_counts.deletes > 0)
        '${_counts.deletes} phiên đã xóa trên máy, đang chờ xóa trên Drive.',
    ];
    final sessions = _sessions;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lịch sử chat'),
        actions: [
          if (widget.sync != null)
            IconButton(
              tooltip: 'Lưu lên Drive ngay',
              icon: const Icon(Icons.cloud_upload_outlined),
              onPressed: () async {
                await widget.sync!.syncNow();
                await _load();
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PetServeSpace.lg,
              PetServeSpace.md,
              PetServeSpace.lg,
              PetServeSpace.sm,
            ),
            child: TextField(
              key: const Key('chat_history_search'),
              controller: _search,
              onChanged: _onSearch,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText:
                    'Tìm trong lịch sử (gõ có dấu hay không dấu đều được)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          for (final note in notes)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: PetServeSpace.lg,
                vertical: 2,
              ),
              child: Text(
                note,
                style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
              ),
            ),
          Expanded(
            child: sessions == null
                ? const Center(child: CircularProgressIndicator())
                : sessions.isEmpty
                ? Center(
                    child: Text(
                      _search.text.trim().isEmpty
                          ? 'Chưa có cuộc trò chuyện nào.'
                          : 'Không thấy phiên nào khớp.',
                      style: TextStyle(color: tokens.textSecondary),
                    ),
                  )
                : ListView.separated(
                    itemCount: sessions.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final s = sessions[i];
                      return ListTile(
                        key: ValueKey('chat_session_${s.id}'),
                        leading: s.privatePreview
                            ? const Tooltip(
                                message: 'Chỉ trên máy',
                                child: Icon(Icons.lock_outline, size: 16),
                              )
                            : null,
                        title: Text(
                          s.preview.isEmpty ? '(trống)' : s.preview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${formatLogTime(s.startedAt)} – ${formatLogTime(s.endedAt, withDate: false)} · ${s.count} tin'
                          '${s.onlyPrivate ? ' · Chỉ trên máy' : ''}'
                          '${s.pending > 0 ? ' · ${s.pending} chờ lưu' : ''}',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _open(s),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Xem lại một phiên chat và xóa nó.
class ChatSessionScreen extends StatefulWidget {
  const ChatSessionScreen({
    super.key,
    required this.store,
    required this.session,
    this.sync,
    this.onChanged,
  });

  final ChatLogStore store;
  final ChatLogSession session;
  final ChatLogSync? sync;
  final Future<void> Function(bool currentChatChanged)? onChanged;

  @override
  State<ChatSessionScreen> createState() => _ChatSessionScreenState();
}

class _ChatSessionScreenState extends State<ChatSessionScreen> {
  List<ChatLogEntry>? _entries;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    unawaited(
      widget.store.entries(widget.session.id).then((entries) {
        if (mounted) setState(() => _entries = entries);
      }),
    );
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa phiên chat này?'),
        content: Text(
          widget.session.onlyPrivate
              ? 'Xóa phiên chỉ lưu trên điện thoại này? Không lấy lại được.'
              : 'Xóa ${widget.session.count} tin của phiên trên điện thoại và trong '
                    'thư mục PetServe Z trên Drive. Không lấy lại được.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Thôi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _deleting = true);
    final changed = await widget.store.deleteSession(widget.session.id);
    await widget.onChanged?.call(changed);
    if (!widget.session.onlyPrivate) await widget.sync?.syncNow();
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final entries = _entries;
    return Scaffold(
      appBar: AppBar(
        title: Text(formatLogTime(widget.session.startedAt)),
        actions: [
          IconButton(
            key: const Key('chat_session_delete'),
            tooltip: 'Xóa phiên này',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: _deleting ? null : _delete,
          ),
        ],
      ),
      body: entries == null
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(PetServeSpace.lg),
              itemCount: entries.length,
              itemBuilder: (context, i) {
                final e = entries[i];
                final mine = e.role == 'user';
                return Align(
                  alignment: mine
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: PetServeSpace.sm),
                    padding: const EdgeInsets.all(PetServeSpace.md),
                    constraints: const BoxConstraints(maxWidth: 520),
                    decoration: BoxDecoration(
                      color: mine ? tokens.accentSoft : tokens.surfaceMuted,
                      borderRadius: BorderRadius.circular(PetServeRadius.md),
                      border: Border.all(color: tokens.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SelectableText(
                          e.content,
                          style: TextStyle(color: tokens.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        if (e.private)
                          const Wrap(
                            spacing: 4,
                            children: [
                              Icon(Icons.lock_outline, size: 14),
                              Text(
                                'Chỉ trên máy',
                                style: TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                        Text(
                          '${formatLogTime(e.createdAt, withDate: false)}'
                          '${e.modelUsed != null && !mine ? ' · ${e.modelUsed}' : ''}'
                          '${e.private || e.synced ? '' : ' · chờ lưu'}',
                          style: TextStyle(
                            fontSize: 11,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

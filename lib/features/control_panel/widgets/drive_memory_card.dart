import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../ai_brain/ai_config.dart';
import '../../chat_log/chat_history_screen.dart';
import '../../chat_log/chat_log_store.dart';
import '../../chat_log/chat_log_sync.dart';
import '../../rules/owner_rules.dart';

/// Thẻ "Bộ quy tắc & Lịch sử chat" (M1 + M2) trong phần Cài đặt.
class DriveMemoryCard extends StatefulWidget {
  const DriveMemoryCard({
    super.key,
    required this.config,
    this.chatLog,
    this.sync,
    this.onChatChanged,
  });

  final AiConfig config;
  final ChatLogStore? chatLog;
  final ChatLogSync? sync;
  final Future<void> Function(bool currentChatChanged)? onChatChanged;

  @override
  State<DriveMemoryCard> createState() => _DriveMemoryCardState();
}

class _DriveMemoryCardState extends State<DriveMemoryCard> {
  ChatLogCounts? _counts;

  @override
  void initState() {
    super.initState();
    widget.sync?.status.addListener(_refresh);
    _refresh();
  }

  @override
  void dispose() {
    widget.sync?.status.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    final store = widget.chatLog;
    if (store == null) return;
    unawaited(
      store.counts().then((counts) {
        if (mounted) setState(() => _counts = counts);
      }).catchError((Object _) {}),
    );
  }

  String _rulesStatus(AiConfig c) {
    if (c.rulesSupported == false) {
      return 'Apps Script trên Drive còn bản cũ nên chưa đọc được thư mục quy tắc. '
          'Dán Code.gs mới và triển khai lại (New version) để dùng.';
    }
    if (c.rulesLoadedAt == null) {
      return c.rulesError != null
          ? 'Chưa đọc được thư mục quy tắc trên Drive. Mở Apps Script, chạy một lần và cho phép quyền Drive.'
          : 'Chưa tải bộ quy tắc. Bấm "Đồng bộ ngay" ở thẻ Google Drive Hub.';
    }
    final parts = <String>[
      if (c.rules.isEmpty)
        'Tệp core.md và phone.md đang trống.'
      else
        'Đang dùng ${c.rules.length} ký tự quy tắc'
            '${c.rulesUpdatedAt != null ? ', bản sửa lúc ${formatLogTime(c.rulesUpdatedAt!)}' : ''}.',
      'Tải lúc ${formatLogTime(c.rulesLoadedAt!)}.',
      if (c.rulesTruncated)
        'Bộ quy tắc dài hơn ${OwnerRules.maxChars} ký tự nên Z chỉ đọc ${OwnerRules.maxChars} ký tự đầu.',
      if (c.rulesError != null)
        'Lần tải gần nhất bị lỗi, Z vẫn dùng bản trên.',
    ];
    return parts.join(' ');
  }

  String _chatStatus() {
    final counts = _counts;
    final status = widget.sync?.status.value;
    if (status?.needsScriptUpdate == true) {
      return 'Cần cập nhật Apps Script để lưu chat lên Drive.';
    }
    if (counts == null) return 'Đang đọc…';
    final parts = <String>[
      counts.pending == 0
          ? 'Mọi tin đã lưu vào PetServe Z/chats.'
          : '${counts.pending} tin đang chờ lưu lên Drive.',
      if (counts.deletes > 0)
        '${counts.deletes} phiên đã xóa trên máy, đang chờ xóa trên Drive.',
      if (status?.error != null && counts.pending + counts.deletes > 0)
        'Lần gửi gần nhất lỗi, app sẽ thử lại.',
    ];
    return parts.join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final c = widget.config;
    final store = widget.chatLog;
    TextStyle body = TextStyle(fontSize: 13, color: tokens.textSecondary);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PetServeSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: [
                Icon(Icons.rule_folder_outlined, color: tokens.accentText),
                const SizedBox(width: PetServeSpace.sm),
                Text(
                  'Bộ quy tắc',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: PetServeSpace.sm),
            Text(
              'Sửa rules/core.md và rules/phone.md trong thư mục PetServe Z trên Drive. '
              'App tải lại khi mở và 30 phút một lần trong lúc chat.',
              style: body,
            ),
            const SizedBox(height: PetServeSpace.sm),
            Text(
              _rulesStatus(c),
              key: const Key('rules_status'),
              style: body.copyWith(color: tokens.textPrimary),
            ),
            if (c.rules.isNotEmpty)
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text('Xem nội dung', style: body),
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(PetServeSpace.md),
                      decoration: BoxDecoration(
                        color: tokens.surfaceMuted,
                        borderRadius: BorderRadius.circular(PetServeRadius.sm),
                      ),
                      child: SelectableText(
                        c.rules,
                        style: TextStyle(fontSize: 12.5, color: tokens.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            if (store != null) ...[
              const Divider(height: PetServeSpace.xxl),
              Row(
                children: [
                  Icon(Icons.history_rounded, color: tokens.accentText),
                  const SizedBox(width: PetServeSpace.sm),
                  Text(
                    'Lịch sử chat',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: PetServeSpace.sm),
              Text(_chatStatus(), key: const Key('chat_log_status'), style: body),
              const SizedBox(height: PetServeSpace.md),
              OutlinedButton.icon(
                key: const Key('open_chat_history'),
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ChatHistoryScreen(
                        store: store,
                        sync: widget.sync,
                        onChanged: widget.onChatChanged,
                      ),
                    ),
                  );
                  _refresh();
                },
                icon: const Icon(Icons.manage_search_rounded),
                label: const Text('Mở Lịch sử chat'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

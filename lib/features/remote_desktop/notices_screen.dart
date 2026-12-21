import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'desk_notices.dart';

/// Danh sách "Thông báo từ PC": 7 ngày gần nhất, xóa được. Chỉ hiện chữ, không mở link hay chạy lệnh.
class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key, this.notices});

  final DeskNotices? notices;

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  late final DeskNotices _notices = widget.notices ?? DeskNotices.instance;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    await _notices.reload();
    await _notices.fetch();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _clearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa hết thông báo?'),
        content: const Text('Chỉ xóa trên điện thoại này.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Giữ lại')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Xóa hết')),
        ],
      ),
    );
    if (ok == true) await _notices.clear();
  }

  static String _when(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Thông báo từ PC'),
          actions: <Widget>[
            IconButton(tooltip: 'Làm mới', icon: const Icon(Icons.refresh), onPressed: _loading ? null : _refresh),
            IconButton(tooltip: 'Xóa hết', icon: const Icon(Icons.delete_sweep_outlined), onPressed: _clearAll),
          ],
        ),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: _notices,
            builder: (context, _) {
              final rows = _notices.items.reversed.toList();
              if (rows.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_loading ? 'Đang hỏi máy tính…' : 'Chưa có thông báo nào từ máy tính trong 7 ngày qua.', textAlign: TextAlign.center),
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: rows.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final n = rows[i];
                  return Dismissible(
                    key: ValueKey<String>(n.id),
                    direction: DismissDirection.endToStart,
                    background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), child: const Icon(Icons.delete_outline)),
                    onDismissed: (_) => unawaited(_notices.remove(n.id)),
                    child: ListTile(
                      leading: Icon(n.urgent ? Icons.priority_high_rounded : Icons.notifications_none_rounded, color: n.urgent ? Colors.redAccent : null),
                      title: Text(n.title),
                      subtitle: Text('${n.body.isEmpty ? '' : '${n.body}\n'}${n.source} · ${_when(n.at)}'),
                      isThreeLine: n.body.isNotEmpty,
                      trailing: IconButton(tooltip: 'Xóa', icon: const Icon(Icons.close), onPressed: () => unawaited(_notices.remove(n.id))),
                    ),
                  );
                },
              );
            },
          ),
        ),
      );
}

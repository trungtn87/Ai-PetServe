import 'dart:async';

import '../music/local_music.dart';

import 'package:material_ui/material_ui.dart';

import 'file_transfers.dart';

class TransferScreen extends StatefulWidget {
  const TransferScreen({super.key});
  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  final transfers = DeskTransfers.instance;
  @override
  void initState() {
    super.initState();
    unawaited(transfers.refresh());
  }

  Future<void> act(Future<void> Function() fn) async {
    try {
      await fn();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Chuyển tệp'),
      actions: [
        IconButton(
          tooltip: 'Làm mới',
          icon: const Icon(Icons.refresh),
          onPressed: transfers.refresh,
        ),
      ],
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: transfers,
        builder: (context, _) {
          final rows = transfers.items.values.toList().reversed.toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.upload_file),
                label: const Text('Chọn tệp gửi tới PC'),
                onPressed: () =>
                    act(() => DeskTransfers.native.invokeMethod<void>('pick')),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(transfers.status),
              ),
              for (final e in rows) _row(e),
            ],
          );
        },
      ),
    ),
  );
  Widget _row(Transfer e) {
    const labels = {
      'request': 'Chờ Z Desk',
      'queued': 'PC đang tải nhạc',
      'receive': 'Đang nhận',
      'save': 'Đã nhận · chọn nơi lưu',
      'ack': 'Đang xác nhận',
      'done': 'Hoàn tất',
      'failed': 'Tải thất bại',
      'cancel': 'Chờ xác nhận hủy',
      'cancelled': 'Đã hủy',
    };
    final state = e['state'],
        size = e['size'] as int? ?? 0,
        offset = e['offset'] as int? ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(e['name'], style: Theme.of(context).textTheme.titleMedium),
            Text(
              e['error'] ??
                  (state == 'done' && e['kind'] == 'music'
                      ? (LocalMusic.isPublic(e['target'] ?? '')
                            ? 'Đã lưu vào Music/PetServe'
                            : 'Đã lưu trong Nhạc trên máy')
                      : state == 'done' && e['kind'] == 'upload'
                      ? 'Đã lưu trong thư mục nhận trên PC'
                      : state == 'done' &&
                            e['kind'] == 'offer' &&
                            e['target'] != null
                      ? 'Đã lưu ở Download/PetServe'
                      : labels[state] ?? ''),
            ),
            if (size > 0 && !['done', 'cancelled'].contains(state)) ...[
              LinearProgressIndicator(
                value: (offset / size).clamp(0, 1).toDouble(),
              ),
              Text(
                '${(offset / 1048576).toStringAsFixed(1)} / ${(size / 1048576).toStringAsFixed(1)} MiB',
              ),
            ],
            Wrap(
              children: [
                if (e['kind'] == 'music' &&
                    ['ack', 'done'].contains(state) &&
                    e['target'] != null)
                  TextButton(
                    onPressed: () => act(() async {
                      final target = e['target'] as String;
                      if (!await LocalMusic.targetExists(target)) {
                        throw StateError('Bài đã bị xóa khỏi thư viện.');
                      }
                      await LocalMusic.instance.playImported(target);
                    }),
                    child: const Text('Phát ngay'),
                  ),
                if (state == 'done' &&
                    e['kind'] == 'music' &&
                    e['target'] != null &&
                    !LocalMusic.isPublic(e['target']))
                  TextButton(
                    onPressed: () => act(() async {
                      await DeskTransfers.native.invokeMethod<bool>('save', {
                        'id': e['id'],
                        'name': e['name'],
                        'libraryFile': e['target'],
                      });
                    }),
                    child: const Text('Lưu bản sao vào…'),
                  ),
                if (state == 'done' &&
                    e['kind'] == 'offer' &&
                    e['target'] != null)
                  TextButton(
                    onPressed: () => act(() async {
                      await DeskTransfers.native.invokeMethod<bool>('save', {
                        'id': e['id'],
                        'name': e['name'],
                        'download': true,
                      });
                    }),
                    child: const Text('Lưu bản sao vào…'),
                  ),
                if (state == 'save')
                  TextButton(
                    onPressed: () => act(() => transfers.export(e)),
                    child: const Text('Lưu vào…'),
                  ),
                if (state == 'failed')
                  TextButton(
                    onPressed: () => act(() => transfers.retry(e)),
                    child: const Text('Thử lại'),
                  ),
                if (!['done', 'cancelled', 'cancel', 'ack'].contains(state))
                  TextButton(
                    onPressed: () => act(() => transfers.cancel(e)),
                    child: const Text('Hủy'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/main.dart' show money;
import 'package:moneyflow/store.dart';

import 'drive_api_client.dart';
import 'money_backup.dart';

Future<void> runBackupJob({ZMoneyBackup? service}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final backup = service ?? ZMoneyBackup(MoneyStore.onDevice());
  Object retry = false;
  try {
    await backup.save(automatic: true);
  } catch (error) {
    // A positive delay requests an explicit 429 retry. Other transient
    // failures use the existing JobScheduler backoff (true).
    retry = switch (error) {
      BackupDeferred(:final delay) =>
        delay > Duration.zero ? delay.inMilliseconds : false,
      SocketException() || TimeoutException() || http.ClientException() => true,
      DriveApiException(:final statusCode) =>
        statusCode >= 500 && statusCode < 600,
      _ => false,
    };
  } finally {
    try {
      if (service == null) await backup.store.close();
    } finally {
      await const MethodChannel('petserve/money-job')
          .invokeMethod<void>('done', retry);
    }
  }
}

class ZBackupView extends StatefulWidget {
  const ZBackupView(this.command, this.store, {super.key, this.service});
  final String command;
  final MoneyStore store;
  final ZMoneyBackup? service;
  @override
  State<ZBackupView> createState() => _ZBackupViewState();
}

class _ZBackupViewState extends State<ZBackupView> {
  late final z = widget.service ?? ZMoneyBackup(widget.store);
  String message = '';
  List<DriveFile> files = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(run(start));
  }

  Future<void> run(Future<String> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      message = await action();
    } on BackupProblem catch (e) {
      message = e.message;
    } on FormatException {
      message = 'Không xác minh được bản sao lưu. Z giữ nguyên sổ trên máy.';
    } catch (_) {
      message =
          'Z chưa hoàn tất. Kiểm tra mạng và kết nối Google Drive rồi thử lại.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String> start() async {
    switch (widget.command) {
      case 'z-save':
        return z.save();
      case 'z-status':
        return z.status();
      case 'z-on':
      case 'z-off':
        final on = widget.command == 'z-on';
        await widget.store.setSetting('z_auto', on ? 'on' : 'off');
        return on
            ? 'Đã bật tự động sao lưu. Z sẽ thử khi có mạng và Drive đã kết nối.'
            : 'Đã tắt tự động sao lưu. Các bản trên Drive vẫn được giữ.';
      default:
        final yesterday = widget.command == 'z-yesterday';
        files = await z.choices(yesterday: yesterday);
        if (files.isEmpty) {
          return yesterday
              ? 'Không có bản cho hôm qua. Hãy nói “Khôi phục tài chính” để xem các ngày khác.'
              : 'Chưa có bản sao lưu trên Drive.';
        }
        return 'Chọn một bản để Z kiểm tra trước khi khôi phục.';
    }
  }

  String label(DriveFile f) => switch (f.name) {
    'current.json' => 'Mới nhất',
    'before-restore.json' => 'Trước lần khôi phục gần nhất',
    _ => f.name.replaceAll('.json', ''),
  };

  Future<String> choose(DriveFile file) async {
    final preview = await z.preview(file);
    if (!mounted) return '';
    final consent = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Khôi phục sổ tài chính?'),
        content: SingleChildScrollView(
          child: Text(
            '${label(file)} · ${ZMoneyBackup.stamp(file)}\n${preview.copy.events.length} thay đổi · Số dư ${money(preview.balance)}\n\nZ sẽ lưu sổ hiện tại lên Drive trước khi thay toàn bộ sổ trên máy. Nếu sổ vượt 15 MB, Z chỉ lưu bản dự phòng trên máy. Các giao dịch mới hơn sẽ chỉ còn trong bản dự phòng.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Khôi phục'),
          ),
        ],
      ),
    );
    if (!mounted || consent != true) {
      return 'Đã hủy. Sổ trên máy vẫn giữ nguyên.';
    }
    final result = await z.restore(preview);
    files = [];
    return result;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Z · Bộ nhớ tài chính')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 16),
        Text(busy ? 'Z đang kiểm tra…' : message),
        for (final file in files)
          ListTile(
            title: Text(label(file)),
            subtitle: Text(ZMoneyBackup.stamp(file)),
            trailing: const Icon(Icons.chevron_right),
            onTap: busy ? null : () => run(() => choose(file)),
          ),
        if (!busy)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Đóng'),
          ),
      ],
    ),
  );
}

import 'dart:async';
import 'dart:convert';

import '../shared_memory/remember.dart';
import 'remote_desktop_store.dart';
import 'zdesk_client.dart';
import 'zdesk_protocol.dart';

/// Kết quả một câu hỏi gửi sang AI trên PC.
sealed class DeskAnswer {
  const DeskAnswer();
}

class DeskAnswered extends DeskAnswer {
  const DeskAnswered(this.text, this.memories, [this.remember]);
  final String text;

  /// Mã các điều Z nhớ mà PC đã gửi kèm.
  final List<String> memories;

  /// Điều AI đề xuất nhớ. Điện thoại tự xét lại rồi mới lưu.
  final MemoryProposal? remember;
}

/// PC từ chối trước khi nhận, nên hỏi AI khác được.
class DeskRefused extends DeskAnswer {
  const DeskRefused();
}

/// PC đã nhận, hoặc không rõ đã nhận chưa. Không tự hỏi AI khác để khỏi gửi
/// một câu hai lần.
class DeskSilent extends DeskAnswer {
  const DeskSilent(this.reason);
  final String reason;
}

/// Hỏi AI trên PC qua Z Desk đã ghép. Chỉ gửi chữ và nhận chữ.
class DeskChat {
  DeskChat({
    required this.store,
    ZDeskClient? client,
    this.probe = const Duration(seconds: 3),
    this.poll = const Duration(milliseconds: 1500),
    this.limit = const Duration(seconds: 150),
  }) : client = client ?? ZDeskClient(store: store);

  final RemoteDesktopStore store;
  final ZDeskClient client;

  /// Chờ PC báo có dùng được AI không.
  final Duration probe;
  final Duration poll;
  final Duration limit;

  static const maxText = 4000;
  static const maxHistory = 6000;

  /// Gói lệnh của Z Desk tối đa 16 KB sau khi mã hóa, nên chữ gốc giữ dưới mức này.
  static const maxBytes = 9000;

  void close() => client.close();

  /// Máy đã ghép đang bật và AI trên đó đã mở khóa. Null thì dùng AI trên điện thoại.
  Future<PairedPeer?> ready() async {
    try {
      final peer = (await store.load()).desk;
      if (peer == null) return null;
      final reply = await client.command(peer, 'chat.ready').timeout(probe);
      return switch (reply.result) {
        {'ready': true} when reply.ok => peer,
        _ => null,
      };
    } catch (_) {
      return null;
    }
  }

  Future<DeskAnswer> ask(
    PairedPeer peer,
    String text, {
    List<String> history = const [],
    String? memoryRules,
    bool commands = false,
    Future<bool> Function()? current,
  }) async {
    if (text.length > maxText || _bytes(text) > maxBytes) {
      return const DeskRefused();
    }
    final params = <String, Object?>{
      'requestId': 'chat-${newRequestId()}',
      'text': text,
      'history': fitHistory(
        history,
        maxBytes - _bytes(text) - (memoryRules == null ? 0 : _bytes(memoryRules)),
      ),
      // Z Desk bản cũ bỏ qua các mục này nên chỉ trả lời bằng chữ.
      if (memoryRules != null) ...{'remember': true, 'memoryRules': memoryRules},
      if (commands) 'commands': true,
    };
    Future<RemoteResult> send(String action, Map<String, Object?> params) async {
      try {
        return await client.command(peer, action, extra: {'params': params});
      } catch (_) {
        return const RemoteResult.fail('UNREACHABLE', unreachableMessage);
      }
    }

    var reply = await send('chat.ask', params);
    if (_lost(reply)) {
      // Cùng mã yêu cầu nên PC không chạy AI hai lần.
      await Future<void>.delayed(poll);
      reply = await send('chat.ask', params);
    }
    if (_lost(reply)) {
      return const DeskSilent('Mất liên lạc với PC khi đang gửi câu hỏi.');
    }
    if (!reply.ok) return const DeskRefused();

    final waited = Stopwatch()..start();
    while (true) {
      final Object? id;
      switch (reply.result) {
        case {'state': 'done', 'text': final String answer}
            when answer.trim().isNotEmpty:
          final used = (reply.result! as Map)['memories'];
          return DeskAnswered(answer.trim(), [
            if (used is List) ...used.whereType<String>(),
          ], MemoryProposal.parse((reply.result! as Map)['remember']));
        case {'state': 'queued' || 'running', 'id': final String asked}:
          id = asked;
        case {'error': final String error}:
          return DeskSilent(error);
        default:
          return const DeskSilent('AI trên PC đã dừng trước khi trả lời.');
      }
      final stopped = current != null && !await current();
      if (stopped || waited.elapsed > limit) {
        unawaited(send('chat.cancel', {'id': id}));
        return DeskSilent(
          stopped ? 'Đã dừng hỏi AI trên PC.' : 'AI trên PC chưa trả lời xong.',
        );
      }
      await Future<void>.delayed(poll);
      final next = await send('chat.get', {'id': id});
      if (next.ok) {
        reply = next;
      } else if (!_lost(next)) {
        return const DeskSilent('PC không còn giữ câu hỏi này.');
      }
    }
  }

  // Không nhận được trả lời có chữ ký thì chưa biết PC đã nhận hay chưa.
  static bool _lost(RemoteResult reply) =>
      !reply.ok &&
      const {
        'UNREACHABLE',
        'BAD_REPLY',
        'COMMAND_FAILED',
      }.contains(reply.code);

  static int _bytes(Object value) => utf8.encode(jsonEncode(value)).length;

  /// Giữ các tin gần nhất vừa phần còn lại của một gói lệnh.
  static List<Map<String, String>> fitHistory(List<String> lines, int room) {
    final kept = <Map<String, String>>[];
    var chars = 0;
    for (final line in lines.reversed) {
      final model = line.startsWith('model:');
      final text = line.replaceFirst(RegExp(r'^(?:model|user):'), '').trim();
      if (text.isEmpty) continue;
      final turn = {'role': model ? 'model' : 'user', 'text': text};
      room -= _bytes(turn) + 1;
      chars += text.length;
      if (room < 0 || chars > maxHistory || kept.length == 10) break;
      kept.insert(0, turn);
    }
    return kept;
  }
}

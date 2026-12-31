import 'dart:convert';

import '../remote_desktop/remote_desktop_store.dart';
import '../remote_desktop/zdesk_client.dart';
import 'drive.dart';
import 'model.dart';
import 'store.dart';
import 'talk.dart';

/// Mỗi gói, để cả vỏ và chữ ký vẫn dưới 16 KB sau khi mã base64.
const memoryPacketBytes = 10000;

enum LinkResult {
  /// Chưa ghép PC, PC tắt hoặc Z Desk bản cũ: chỉ đi đường Drive.
  away,
  outdated,
  ok,
}

/// Ghép thẳng với Z Desk qua kết nối đã ghép cặp (lệnh `memory.sync`).
class MemoryLink {
  MemoryLink({required this.peers, ZDeskClient? client, this.command})
    : _client = client ?? ZDeskClient(store: peers);

  final RemoteDesktopStore peers;
  final ZDeskClient _client;

  /// Test thay phần gửi lệnh có chữ ký.
  final Future<RemoteResult> Function(Map<String, Object?> params)? command;

  Future<PairedPeer?> _peer() async {
    final state = await peers.load();
    return state.role == RemoteRole.main ? state.desk : null;
  }

  Future<LinkResult> sync(
    SharedMemoryStore store,
    int Function() now, {
    String? account,
    String Function()? newSpace,
  }) async {
    final peer = await _peer();
    if (peer == null) return LinkResult.away;
    if (command == null && !await _client.ping(peer)) return LinkResult.away;
    var space = (await store.read()).space;
    if (account != null && canJoinMemory(space, account)) space = account;

    Future<Map<String, dynamic>> call(Map<String, Object?> params) async {
      final body = {'space': space, ...params};
      final r = command != null
          ? await command!(body)
          : await _client.command(peer, 'memory.sync', extra: {'params': body});
      if (!r.ok) throw _LinkFailure(r.code, r.message);
      return Map<String, dynamic>.from(r.result! as Map);
    }

    try {
      final hello = await call({'op': 'hello'});
      final theirSpace = hello['space'] as String;
      if (space.isEmpty || space.startsWith('l-') && theirSpace.isNotEmpty) {
        space = theirSpace.isNotEmpty
            ? theirSpace
            : space.isNotEmpty
            ? space
            : newSpace?.call() ?? 'l-${newMemoryId()}';
      }
      final at = now();
      var book = await store.update(
        (b) => b
            .copyWith(space: space, items: tidyMemories(b.items, at))
            .expireTalks(at),
      );
      book = await _syncTalk(store, book, hello['talk'], call, at);
      final theirSync = hello['syncedAt'] as int;
      if (hello['hash'] != memoryDigest(book.items)) {
        final theirs = <String, String>{};
        String? after = '';
        while (after != null) {
          final page = await call({'op': 'list', 'after': after});
          for (final row in page['rows'] as List) {
            theirs[(row as List)[0] as String] = row[1] as String;
          }
          after = page['next'] as String?;
        }
        final mine = {for (final i in book.items) i.id: i};
        var want = [
          for (final e in theirs.entries)
            if (!_covers(mine[e.key], e.value)) e.key,
        ];
        final got = <MemoryItem>[];
        while (want.isNotEmpty) {
          final reply = await call({'op': 'get', 'ids': want.take(200).toList()});
          final items = parseMemoryItems(reply['items']);
          if (items.isEmpty) break;
          got.addAll(items);
          final have = {for (final i in items) i.id};
          want = [
            for (final id in want)
              if (!have.contains(id)) id,
          ];
        }
        final fetched = {for (final i in got) i.id};
        final snapshot = [
          ...got,
          for (final id in theirs.keys)
            if (!fetched.contains(id)) ?mine[id],
        ];
        book = await store.update(
          (b) => b.absorb(
            snapshot,
            now: at,
            mySync: b.syncedAt,
            theirSync: theirSync,
          ),
        );
        final push = [
          for (final i in book.items)
            if (theirs[i.id] != i.version) i,
        ];
        for (final packet in _packets(push)) {
          await call({'op': 'put', 'syncedAt': at, 'items': packet});
        }
      }
      // Khi không có gì đổi, chỉ báo lại mốc khớp mỗi 10 phút.
      if (hello['hash'] == memoryDigest(book.items) &&
          at - book.linkAt < 600000) {
        return LinkResult.ok;
      }
      final done = await call({
        'op': 'done',
        'hash': memoryDigest(book.items),
      });
      if (done['ok'] == true) {
        await store.update((b) => b.copyWith(linkAt: at, syncedAt: at));
      }
      return LinkResult.ok;
    } on _LinkFailure catch (e) {
      if (e.code == 'UNKNOWN_ACTION' || e.code == 'MEMORY_OFF') {
        return LinkResult.outdated;
      }
      if (e.code == 'MEMORY_OTHER') {
        throw const OtherMemorySpace(
          'PC đang giữ bộ nhớ của tài khoản Google khác. Mở Điều Z nhớ trên Z Desk để ghép.',
        );
      }
      return LinkResult.away;
    }
  }

  /// Đưa chuyện đang gửi sang PC và lấy chuyện PC gửi. Z Desk bản cũ không báo
  /// phần này nên không bị gọi lệnh lạ.
  static Future<MemoryBook> _syncTalk(
    SharedMemoryStore store,
    MemoryBook book,
    Object? theirs,
    Future<Map<String, dynamic>> Function(Map<String, Object?>) call,
    int at,
  ) async {
    if (theirs is! Map) return book;
    final id = theirs['id'] as String;
    final talk = book.talk;
    // PC đã nhận hoặc bỏ qua chuyện này rồi.
    final settled = talk != null && theirs['seen'] == talk.id;
    final send = talk != null && !settled && theirs['got'] != talk.id;
    if (!send && !settled && (id.isEmpty || id == book.inbox?.id)) return book;
    Talk? got;
    if (send || id.isNotEmpty && id != book.inbox?.id) {
      final reply = await call({
        'op': 'talk',
        if (send) 'talk': talk.toJson(),
        'seen': book.talkSeen?.id ?? '',
      });
      got = Talk.parse(reply['talk']);
    }
    return store.update(
      (b) => b
          .withTalks(
            talk: settled && b.talk?.id == talk.id ? null : b.talk,
            inbox: b.inbox,
          )
          .receiveTalk(got, at),
    );
  }

  static bool _covers(MemoryItem? mine, String version) {
    if (mine == null) return false;
    final v = version.split('.').map(int.parse).toList();
    if (mine.gen != v[0]) return mine.gen > v[0];
    return mine.p >= v[1] && mine.d >= v[2];
  }

  static Iterable<List<MemoryItem>> _packets(List<MemoryItem> items) sync* {
    var packet = <MemoryItem>[], size = 0;
    for (final item in items) {
      final bytes = utf8.encode(jsonEncode(item)).length + 1;
      if (packet.isNotEmpty && size + bytes > memoryPacketBytes) {
        yield packet;
        packet = [];
        size = 0;
      }
      packet.add(item);
      size += bytes;
    }
    if (packet.isNotEmpty) yield packet;
  }
}

class _LinkFailure implements Exception {
  const _LinkFailure(this.code, this.message);
  final String? code, message;
}

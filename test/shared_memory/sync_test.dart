import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/core/storage/google_drive_storage.dart';
import 'package:petserve/features/google_drive/drive_api_client.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';
import 'package:petserve/features/remote_desktop/zdesk_client.dart';
import 'package:petserve/features/shared_memory/controller.dart';
import 'package:petserve/features/shared_memory/drive.dart';
import 'package:petserve/features/shared_memory/link.dart';
import 'package:petserve/features/shared_memory/model.dart';
import 'package:petserve/features/shared_memory/store.dart';
import 'package:petserve/features/shared_memory/talk.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../fakes/fake_google.dart';

/// Z Desk giả, làm đúng các bước của desktop/src/memory/service.ts.
class FakeDesk {
  List<MemoryItem> items = [];
  String space = '';
  int syncedAt = 0;
  bool on = true, old = false;
  final calls = <String>[];
  int largest = 0;

  /// Phần tiếp chuyện. Z Desk 0.9 không có nên `hello` không nhắc tới.
  bool talks = false;
  Talk? talk, inbox;
  String talkSeen = '';

  /// Giữ PC chưa trả lời lệnh cuối, để thử việc xảy ra giữa lúc khớp.
  Completer<void>? hold;

  Map<String, Object?> _run(Map<String, Object?> p, int now) {
    switch (p['op']) {
      case 'hello':
        return {
          'space': space,
          'hash': memoryDigest(items),
          'count': items.length,
          'syncedAt': syncedAt,
          if (talks)
            'talk': {
              'id': talk?.id ?? '',
              'got': inbox?.id ?? '',
              'seen': talkSeen,
            },
        };
      case 'talk':
        inbox = Talk.parse(p['talk']) ?? inbox;
        if (talk?.id == p['seen']) talk = null;
        return {'talk': talk};
      case 'list':
        final after = p['after']! as String;
        final rest = items.where((i) => i.id.compareTo(after) > 0).toList();
        final page = rest.take(30).toList();
        return {
          'rows': [
            for (final i in page) [i.id, i.version],
          ],
          'next': rest.length > page.length ? page.last.id : null,
        };
      case 'get':
        final ids = p['ids']! as List;
        return {
          'items': items.where((i) => ids.contains(i.id)).take(10).toList(),
        };
      case 'put':
        if (space.isEmpty || space.startsWith('l-')) {
          space = p['space']! as String;
        }
        items = mergeMemories(
          mine: items,
          theirs: parseMemoryItems(p['items']),
          now: now,
          mySync: 0,
          theirSync: p['syncedAt']! as int,
        ).items;
        return {'hash': memoryDigest(items)};
      default:
        final ok = p['hash'] == memoryDigest(items);
        if (ok) syncedAt = now;
        return {'ok': ok};
    }
  }

  Future<RemoteResult> call(Map<String, Object?> params, int now) async {
    if (!on) return const RemoteResult.fail('OFFLINE', 'PC đang tắt.');
    if (old) {
      return const RemoteResult.fail('UNKNOWN_ACTION', 'Chưa biết lệnh.');
    }
    final sent = jsonEncode(params);
    calls.add(params['op']! as String);
    if (params['op'] == 'done') await hold?.future;
    if (sent.length > largest) largest = sent.length;
    final p = Map<String, Object?>.from(jsonDecode(sent) as Map);
    if (!canJoinMemory(space, p['space']! as String)) {
      return const RemoteResult.fail('MEMORY_OTHER', 'Tài khoản khác.');
    }
    return RemoteResult.ok(jsonDecode(jsonEncode(_run(p, now))));
  }

  void add(String text, int now) {
    items = tidyMemories([
      ...items,
      MemoryItem(
        id: newMemoryId(),
        gen: 0,
        p: 0,
        d: 1,
        at: now,
        by: MemorySide.desk,
        from: MemorySide.desk,
        kind: MemoryKind.how,
        text: text,
      ),
    ], now);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  const day = 86400000;
  late Directory dir;
  late FakeDrive google;
  late MemoryGoogleDriveStorage storage;
  late DriveApiClient api;
  late FakeDesk desk;
  late String folder;
  late int clock;
  final open = <SharedMemory>[];

  SharedMemory make({
    String file = 'a.db',
    bool drive = true,
    bool link = true,
    Duration debounce = const Duration(days: 1),
  }) {
    final state = RemoteDesktopState.fresh()
      ..role = RemoteRole.main
      ..desk = const PairedPeer(
        name: 'PC',
        host: '127.0.0.1',
        port: 1,
        peerKey: 'k',
      );
    final memory = SharedMemory(
      store: SharedMemoryStore(path: '${dir.path}/$file'),
      drive: drive ? MemoryDrive(api, storage) : null,
      link: link
          ? MemoryLink(
              peers: InMemoryRemoteDesktopStore(state),
              command: (p) => desk.call(p, clock),
            )
          : null,
      now: () => clock,
      debounce: debounce,
    );
    open.add(memory);
    return memory;
  }

  FakeNode? node(String name) => google.nodes.values
      .where((n) => n.name == name && !n.trashed)
      .firstOrNull;
  Map<String, dynamic> snapshot(String name) =>
      jsonDecode(node(name)!.content) as Map<String, dynamic>;
  List<String> texts(SharedMemory m) =>
      [for (final i in m.items) i.text]..sort();

  /// PC ghi thẳng vào tệp của mình, giữ nguyên mã tệp.
  void deskWrites(List<MemoryItem> items, {String? raw, int syncedAt = 0}) {
    final n = node(deskMemoryFile)!;
    n.content =
        raw ??
        jsonEncode({
          'v': 1,
          'space': accountSpace(google.email),
          'by': 'desk',
          'savedAt': clock,
          'syncedAt': syncedAt,
          'items': items,
        });
    n.modified += 60000;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('shared-memory');
    clock = 1800000000000;
    google = FakeDrive();
    final root = google.add('PetServe Z', 'root', folder: true).id;
    folder = google.add('memory', root, folder: true).id;
    storage = MemoryGoogleDriveStorage(
      GoogleDriveAccount(email: google.email, folderId: root, memoryId: folder),
    );
    api = DriveApiClient(
      tokens: FakeTokens(),
      email: () async => storage.account.email,
      httpClient: google.client,
    );
    desk = FakeDesk();
  });
  tearDown(() async {
    for (final m in open) {
      m.dispose();
      await m.store.close();
    }
    open.clear();
    api.dispose();
    await dir.delete(recursive: true);
  });

  final turns = <TalkTurn>[
    (user: true, text: 'Viết hộ thư mời'),
    (user: false, text: 'Mời bạn tới dự.'),
  ];
  Talk fromDesk(String id, int at) =>
      Talk(id: id, from: MemorySide.desk, at: at, turns: turns);

  test('tiếp chuyện qua Tailscale: hai chiều, gửi một lần, nhận một lần', () async {
    desk.talks = true;
    final phone = make(drive: false);
    await phone.sendTalk(turns);
    await phone.sync();
    expect(desk.inbox!.turns, turns);
    expect(desk.inbox!.from, MemorySide.phone);
    desk.calls.clear();
    await phone.sync();
    expect(desk.calls, isNot(contains('talk')), reason: 'PC đã nhận');
    // PC bấm Tiếp tục: điện thoại bỏ bản đang giữ.
    desk
      ..talkSeen = desk.inbox!.id
      ..inbox = null;
    await phone.sync();
    expect(phone.book.talk, isNull);
    expect(desk.calls, isNot(contains('talk')));

    desk.talk = fromDesk('talk-pc-1', clock);
    await phone.sync();
    expect(phone.inbox!.turns, turns);
    // App và Z nổi cùng hiện: chỉ bên bấm trước lấy được.
    final overlay = make(drive: false);
    await overlay.load();
    expect(overlay.inbox, isNotNull);
    expect((await phone.takeTalk('talk-pc-1'))!.turns, turns);
    expect(await overlay.takeTalk('talk-pc-1'), isNull);
    expect(phone.inbox, isNull);
    await phone.sync();
    expect(desk.talk, isNull, reason: 'PC biết điện thoại đã xem');
    expect(desk.largest, lessThan(16000));
  });

  test('Z Desk bản cũ không bị gọi lệnh lạ, ghi nhớ vẫn khớp', () async {
    final phone = make(drive: false);
    desk.add('Nhớ từ PC', clock);
    await phone.sendTalk(turns);
    await phone.sync();
    expect(desk.calls, isNot(contains('talk')));
    expect(texts(phone), ['Nhớ từ PC']);
    expect(phone.problem, isNull);
  });

  test('tiếp chuyện qua Drive khi PC tắt, quá 12 giờ thì xóa khỏi tệp', () async {
    final phone = make(link: false);
    await phone.sync();
    await phone.sendTalk(turns);
    await phone.sync();
    expect(Talk.parse(snapshot(phoneMemoryFile)['talk'])!.turns, turns);
    void deskTalk(Object talk) {
      deskWrites(const []);
      final n = node(deskMemoryFile)!;
      n.content = jsonEncode({
        ...jsonDecode(n.content) as Map<String, dynamic>,
        'talk': talk,
      });
    }

    deskTalk(fromDesk('talk-pc-1', clock));
    await phone.sync();
    expect(phone.inbox!.id, 'talk-pc-1');
    await phone.takeTalk('talk-pc-1');
    // Tệp cũ trên Drive không đưa chuyện đã xem trở lại.
    for (final (talk, id) in [
      (fromDesk('talk-pc-1', clock), null),
      (fromDesk('talk-pc-0', clock - 5), null),
      ({'id': 'x'}, null),
      (fromDesk('talk-pc-2', clock + 5), 'talk-pc-2'),
    ]) {
      deskTalk(talk);
      await phone.sync();
      expect(phone.inbox?.id, id);
      expect(phone.problem, isNull);
    }
    clock += talkKeep.inMilliseconds + 6;
    expect(phone.inbox, isNull);
    await phone.sync();
    expect(node(phoneMemoryFile)!.content, isNot(contains('Mời bạn')));
    expect(jsonEncode(phone.book), isNot(contains('Mời bạn')));
  });

  test('Drive: app tạo cả hai tệp, chỉ ghi tệp của mình, không ghi lại khi không đổi', () async {
    final phone = make(link: false);
    await phone.add('Nhớ từ điện thoại');
    await phone.sync();
    expect(phone.problem, isNull);
    expect(snapshot(phoneMemoryFile)['items'], hasLength(1));
    expect(snapshot(deskMemoryFile)['items'], isEmpty);
    expect(snapshot(phoneMemoryFile)['space'], accountSpace(google.email));
    expect(node(phoneMemoryFile)!.content, isNot(contains(google.email)));
    var writes = 0;
    google.extra = (r) async {
      if (r.url.path.contains('/upload/')) writes++;
      return null;
    };
    await phone.sync();
    await phone.sync();
    expect(writes, 0);
    // N2: PC ghi, app đang tắt, mở lại vẫn thấy.
    desk.add('Nhớ từ PC', clock);
    deskWrites(desk.items);
    final again = make(link: false);
    await again.sync();
    expect(texts(again), ['Nhớ từ PC', 'Nhớ từ điện thoại']);
    expect(again.matchedAt, clock);
    final id = node(deskMemoryFile)!.id;
    await again.sync();
    expect(node(deskMemoryFile)!.id, id);
  });

  test(
    'N3 N4 N5: mất mạng 20 mục, cùng sửa, quên rồi 30 ngày sau không sống lại',
    () async {
      final phone = make(link: false);
      await phone.sync();
      for (var i = 0; i < 10; i++) {
        await phone.add('Điện thoại $i');
        desk.add('Máy tính $i', clock);
      }
      deskWrites(desk.items);
      await phone.sync();
      expect(phone.items, hasLength(20));
      expect({for (final i in phone.items) i.text}, hasLength(20));
      final id = phone.items.first.id;
      clock += 100;
      final before = phone.items;
      await phone.edit(id, text: 'Sửa ở điện thoại');
      clock += 100;
      deskWrites([
        for (final i in before)
          i.id == id
              ? i.copyWith(
                  d: i.d + 1,
                  at: clock,
                  by: MemorySide.desk,
                  text: 'Sửa ở PC',
                )
              : i,
      ]);
      await phone.sync();
      final clash = phone.items.firstWhere((i) => i.id == id);
      expect(clash.text, 'Sửa ở PC');
      expect(clash.alt, ['Sửa ở điện thoại']);
      await phone.pick(id, 0);
      expect(phone.items.firstWhere((i) => i.id == id).alt, isEmpty);
      final stale = phone.book.items;
      await phone.forget(id);
      await phone.sync();
      clock += 30 * day;
      deskWrites(stale);
      await phone.sync();
      expect(phone.items, hasLength(19));
      expect(node(phoneMemoryFile)!.content, isNot(contains('Sửa ở')));
    },
  );

  test(
    'tệp PC hỏng, bản mới hơn: giữ kho, báo lý do, không ghi trống',
    () async {
      final phone = make(link: false);
      await phone.add('Có dữ liệu');
      await phone.sync();
      final good = node(phoneMemoryFile)!.content;
      for (final raw in [
        '{"v":1,',
        '{"v":2}',
        'x' * (maxMemoryFileBytes + 1),
      ]) {
        deskWrites([], raw: raw);
        await phone.sync();
        expect(phone.problem, contains('Tệp bộ nhớ của PC'));
        expect(texts(phone), ['Có dữ liệu']);
        expect(node(phoneMemoryFile)!.content, good);
      }
      deskWrites(desk.items);
      await phone.sync();
      expect(phone.problem, isNull);
      // Tệp của chính điện thoại bị hỏng: không ghi đè vội.
      final own = node(phoneMemoryFile)!
        ..content = '{hỏng'
        ..modified += 60000;
      await phone.sync();
      expect(phone.problem, contains('điện thoại'));
      expect(own.content, '{hỏng');
      expect(texts(phone), ['Có dữ liệu']);
    },
  );

  test(
    'cài lại app lấy lại từ Drive; đổi tài khoản Google thì không trộn',
    () async {
      final phone = make(link: false);
      await phone.add('Điều cũ');
      await phone.sync();
      final fresh = make(file: 'b.db', link: false);
      await fresh.add('Điều mới');
      await fresh.sync();
      expect(texts(fresh), ['Điều cũ', 'Điều mới']);
      google.email = 'khac@example.invalid';
      storage.account = storage.account.copyWith(email: google.email);
      final saved = node(phoneMemoryFile)!.content;
      await fresh.add('Điều sau khi đổi');
      await fresh.sync();
      expect(fresh.other, isTrue);
      expect(fresh.problem, contains('Tài khoản Google đã đổi'));
      expect(node(phoneMemoryFile)!.content, saved);
      expect(fresh.items, hasLength(3));
    },
  );

  test('điều lưu trong lúc đang khớp vẫn được gửi sau đó, không chờ mở lại app', () async {
    final phone = make(
      drive: false,
      debounce: const Duration(milliseconds: 5),
    );
    desk.hold = Completer();
    await phone.add('Điều thứ nhất');
    for (var i = 0; i < 100 && !desk.calls.contains('done'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(phone.busy, isTrue);
    await phone.add('Điều thứ hai');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    desk.hold!.complete();
    for (var i = 0; i < 100 && desk.items.length < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(desk.items, hasLength(2));
  });

  test('Tailscale: chỉ trao đổi mục lệch, gói nhỏ, hai bên giống nhau, PC cũ thì bỏ qua', () async {
    final phone = make(drive: false);
    for (var i = 0; i < 80; i++) {
      phone.book = await phone.store.update(
        (b) => b.copyWith(
          items: MemoryEdits(
            b.items,
            clock,
          ).add('Đt $i ${'ộ' * 200}', MemoryKind.how).items,
        ),
      );
      desk.add('Pc $i ${'ộ' * 200}', clock);
    }
    await phone.sync();
    expect(phone.problem, isNull);
    expect(phone.items, hasLength(160));
    expect(memoryDigest(phone.book.items), memoryDigest(desk.items));
    expect(phone.book.linkAt, clock);
    expect(desk.syncedAt, clock);
    expect(desk.largest, lessThan(11000));
    expect(desk.space, startsWith('l-'));
    desk.calls.clear();
    await phone.sync();
    expect(desk.calls, ['hello']);
    await phone.forget(phone.items.first.id);
    desk.calls.clear();
    await phone.sync();
    expect(desk.calls.where((c) => c == 'put'), hasLength(1));
    expect(desk.calls, isNot(contains('get')));
    expect(desk.items.where((i) => i.live), hasLength(159));
    desk.old = true;
    await phone.sync();
    expect((phone.outdated, phone.problem), (true, null));
    desk.on = false;
    await phone.sync();
    expect(phone.problem, isNull);
  });

  test('điều vừa lấy từ Drive được gửi tiếp cho PC đang bật; kho chưa gắn tài khoản nhận mã của tài khoản', () async {
    final first = make(link: false);
    await first.add('Từ Drive');
    await first.sync();
    desk
      ..space = 'l-chuadangnhap'
      ..add('Từ PC', clock);
    final phone = make(file: 'b.db');
    await phone.sync();
    expect(texts(phone), ['Từ Drive', 'Từ PC']);
    expect({for (final i in desk.items) i.text}, {'Từ Drive', 'Từ PC'});
    expect(phone.book.space, accountSpace(google.email));
    desk.space = 'g-taikhoankhac';
    await phone.sync();
    expect(
      phone.problem,
      contains('PC đang giữ bộ nhớ của tài khoản Google khác'),
    );
  });

  test(
    'app và Z nổi dùng chung kho: không mất mục, không đồng bộ cùng lúc',
    () async {
      final app = make(), overlay = make();
      await Future.wait([
        for (var i = 0; i < 10; i++) ...[
          app.add('App $i'),
          overlay.add('Nổi $i'),
        ],
      ]);
      await app.load();
      expect(app.items, hasLength(20));
      final owner = await overlay.store.lease();
      await app.sync();
      expect(desk.calls, isEmpty);
      expect(await overlay.store.renew(owner!), isTrue);
      await overlay.store.release(owner);
      await app.sync();
      expect(desk.items, hasLength(20));
    },
  );

  test('kho hỏng thì ngừng ghép và không ghi đè', () async {
    final phone = make();
    await phone.add('x');
    final raw = await openDatabase('${dir.path}/a.db', singleInstance: false);
    await raw.update('book', {'body': '{hỏng'});
    await phone.sync();
    expect(phone.problem, contains('không đọc được'));
    await expectLater(phone.add('y'), throwsA(isA<SharedMemoryIssue>()));
    expect((await raw.query('book')).single['body'], '{hỏng');
    expect((await phone.recall('x')).items, isEmpty);
    expect(
      google.nodes.values.where((n) => n.name == phoneMemoryFile),
      isEmpty,
    );
    await raw.close();
  });

  test(
    'gửi kèm AI không chờ PC quá 1 giây; ghi nhớ cũ chỉ nhập khi bạn chọn',
    () async {
      final phone = make(drive: false);
      await phone.add('Báo cáo tuần dưới 80 từ');
      final picked = await phone.recall('viết báo cáo tuần');
      expect(picked.items.single.text, 'Báo cáo tuần dưới 80 từ');
      expect(
        (await phone.recall('tháng này chi tiêu bao nhiêu')).text,
        isEmpty,
      );
      expect(phone.book.legacyDone, isFalse);
      expect(
        await phone.importLegacy([
          (text: 'Dự án mẫu dùng Flutter', kind: MemoryKind.project),
          (text: 'báo cáo tuần dưới 80 từ', kind: MemoryKind.how),
        ]),
        1,
      );
      expect(phone.book.legacyDone, isTrue);
    },
  );
}

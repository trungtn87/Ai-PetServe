import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/storage/google_drive_storage.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/alarm/data/alarm_storage.dart';
import 'package:petserve/features/google_drive/drive_api_client.dart';
import 'package:petserve/features/personal_memory/note_store.dart';
import 'package:petserve/features/z_memory/archive.dart';
import 'package:petserve/features/z_memory/controller.dart';
import 'package:petserve/features/z_memory/local.dart';
import 'package:petserve/features/z_memory/notes_key.dart';
import 'package:petserve/features/z_memory/screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes/fake_google.dart';
import 'health_chat_test.dart' show capture, prepare;

class _Device implements LocalMemory {
  final data = <MemoryGroup, Payload>{
    MemoryGroup.alarms: {
      'rows': [
        {'id': 'a', 'label': 'Mẫu'},
      ],
    },
    MemoryGroup.tasks: {'tasks': []},
    MemoryGroup.settings: {},
    MemoryGroup.words: {'rows': []},
    MemoryGroup.notes: {
      'rows': [
        {'body': 'ghi chú mẫu bí mật'},
      ],
    },
  };
  int noteReads = 0, imports = 0;
  @override
  Future<Payload> read(MemoryGroup group) async {
    if (group == MemoryGroup.notes) noteReads++;
    return data[group]!;
  }

  @override
  Future<String> restore(MemoryGroup group, Payload payload) async {
    if (group.count(data[group]!) > 0) throw occupied;
    imports++;
    data[group] = payload;
    return 'Đã chép';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Device device;
  late MemoryGoogleDriveStorage storage;
  late FakeDrive drive;
  late ZMemory memory;
  late DriveApiClient api;
  const alarm = MemoryGroup.alarms;
  void start() {
    memory = ZMemory(device, storage, api);
  }

  FakeNode node(MemoryGroup group) =>
      drive.nodes.values.singleWhere((n) => n.name == group.filename);
  void setAlarm(String label) => device.data[alarm] = {
    'rows': [
      {'id': 'a', 'label': label},
    ],
  };
  void clear(MemoryGroup group) => device.data[group] = {'rows': []};
  final bodies = <String>[];
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    drive = FakeDrive();
    final root = drive.add('PetServe Z', 'root', folder: true).id;
    final folder = drive.add('memory', root, folder: true).id;
    storage = MemoryGoogleDriveStorage(
      GoogleDriveAccount(email: drive.email, folderId: root, memoryId: folder),
    );
    device = _Device();
    bodies.clear();
    drive.extra = (r) async {
      if (r.url.path.contains('/upload/')) bodies.add(r.body);
      return null;
    };
    api = DriveApiClient(
      tokens: FakeTokens(),
      email: () async => storage.account.email,
      httpClient: drive.client,
    );
    start();
  });
  tearDown(() {
    memory.dispose();
    api.dispose();
  });

  test('04G auto-save and resume, unchanged data never rewritten, no private access', () async {
    await memory.sync();
    expect(memory.notice, isNull);
    expect(memory.pending, 0);
    expect(device.noteReads, 0);
    expect(bodies, hasLength(1));
    expect(bodies.single, isNot(contains('bí mật')));
    final requests = drive.requests.length;
    await memory.sync();
    expect(drive.requests.length, requests);
    await memory.sync(force: true);
    expect(bodies, hasLength(1));
    await memory.setPaused(true);
    setAlarm('B');
    memory.dispose();
    start();
    await memory.sync();
    expect(bodies, hasLength(1));
    expect(memory.connected, true);
    expect(memory.paused, true);
    expect(memory.status(alarm).time, isNotNull);
    expect(await memory.preview(alarm), isNotNull);
    await memory.setPaused(false);
    expect(bodies, hasLength(2));
    final p = (await memory.preview(alarm))!;
    expect(p.versions.length, 2);
    memory.dispose();
    SharedPreferences.setMockInitialValues({});
    clear(alarm);
    start();
    await memory.sync();
    expect(memory.status(alarm).pending, true);
    expect(bodies, hasLength(2));
    final preview = (await memory.preview(alarm))!;
    expect(await memory.restore(preview, previous: true), 'Đã chép');
    expect(canonical(device.data[alarm]), contains('Mẫu'));
    expect(await memory.restore(preview), isNull);
    expect(device.imports, 1);
    await memory.sync(force: true);
    expect(bodies, hasLength(2));
  });

  test(
    '04G reject stale preview, changed remote, missing and ambiguous files',
    () async {
      await memory.sync();
      final old = node(alarm).content;
      setAlarm('B');
      await memory.sync();
      final latest = node(alarm).content;
      clear(alarm);
      final preview = (await memory.preview(alarm))!;
      node(alarm).content = old;
      expect(await memory.restore(preview), isNull);
      expect(device.imports, 0);
      setAlarm('C');
      await memory.sync();
      expect(node(alarm).content, old);
      expect(memory.status(alarm).pending, isTrue);
      node(alarm).content = latest;
      final selected = (await memory.preview(alarm))!;
      setAlarm('D');
      expect(await memory.restore(selected), isNull);
      expect(device.imports, 0);
      node(alarm).content = '{';
      await memory.sync();
      expect(bodies, hasLength(2));
      node(alarm).trashed = true;
      await memory.sync();
      expect(bodies, hasLength(2));
      node(alarm).trashed = false;
      node(alarm).content = latest;
      drive.add(alarm.filename, storage.account.memoryId!);
      await memory.sync();
      expect(bodies, hasLength(2));
    },
  );

  test('04C–E preview, cancellation, stale copy and selective restore for each group', () async {
    final snapshots = <MemoryGroup, Payload>{
      MemoryGroup.tasks: {
        'tasks': [
          {'id': 't1'},
        ],
        'reminders': [],
        'occurrences': [],
      },
      MemoryGroup.words: {
        'rows': [
          {'vocab_id': 'w1', 'used_count': 5},
        ],
      },
      MemoryGroup.settings: {'app_theme_mode': 'dark'},
    };
    device.data.addAll(snapshots);
    await memory.sync();
    expect(bodies, hasLength(4));
    for (final group in snapshots.keys) {
      final file = node(group);
      final text = file.content;
      device.data[group] = switch (group) {
        MemoryGroup.tasks => {'tasks': []},
        MemoryGroup.settings => {},
        _ => {'rows': []},
      };
      final before = device.imports;
      final preview = (await memory.preview(group))!;
      expect(preview.versions.single.count, 1);
      expect(device.imports, before);
      file.content = '{}';
      expect(await memory.restore(preview), isNull);
      expect(device.imports, before);
      file.content = text;
      expect(await memory.restore((await memory.preview(group))!), 'Đã chép');
      expect(device.data[group], snapshots[group]);
      expect(device.imports, before + 1);
    }
    await memory.sync(force: true);
    expect(bodies, hasLength(4));
    expect(device.noteReads, 0);
  });

  test('04G interrupted verification, recovery without duplicate POST, then wrong account', () async {
    var drop = false;
    drive.extra = (r) async {
      if (drop) throw const SocketException('disconnect');
      if (r.url.path.contains('/upload/')) {
        bodies.add(r.body);
        drop = true;
      }
      return null;
    };
    await memory.sync();
    expect(memory.status(alarm).pending, isTrue);
    expect(memory.status(alarm).time, isNull);
    memory.dispose();
    start();
    drop = false;
    await memory.sync();
    expect(memory.status(alarm).pending, isFalse);
    expect(bodies, hasLength(1));
    await storage.save(
      GoogleDriveAccount(
        email: 'different@example.invalid',
        folderId: storage.account.folderId,
        memoryId: storage.account.memoryId,
      ),
    );
    setAlarm('C');
    await memory.sync();
    expect(memory.notice, accountChanged.message);
    expect(bodies, hasLength(1));
  });

  test(
    '04G offline edits, restart, credential revoked just before write',
    () async {
      drive.extra = (_) async => throw const SocketException('offline');
      await memory.sync();
      expect(memory.status(alarm).pending, isTrue);
      memory.dispose();
      start();
      var verifies = 0;
      drive.extra = (r) async {
        if (r.url.path.endsWith('/about') && ++verifies == 2) {
          await storage.clear();
        }
        return null;
      };
      await memory.sync();
      expect(drive.nodes.values.where((n) => !n.isFolder), isEmpty);
      expect(memory.status(alarm).pending, isTrue);
    },
  );

  test('04F opt-in, private content and password never sent, wrong key or modified bytes fail', () async {
    const group = MemoryGroup.notes, pass = 'mật khẩu ví dụ 42';
    await memory.enableNotes(pass);
    expect(memory.notice, isNull);
    expect(memory.privateOn, true);
    expect(bodies.join(), isNot(contains('bí mật')));
    expect(bodies.join(), isNot(contains(pass)));
    final bytes = node(group).content;
    expect(bytes, isNot(contains('bí mật')));
    final owner = fingerprint([
      storage.account.email,
      storage.account.folderId,
      storage.account.memoryId,
    ]);
    final key = (await NotesKey.load(owner))!;
    final encrypted = jsonDecode(bytes)['latest']['body'] as Payload;
    final wrong = NotesKey(key.salt, List.filled(32, 0));
    await expectLater(
      wrong.open(encrypted, owner),
      throwsA(isA<MemoryIssue>()),
    );
    final corrupted = base64Decode(encrypted['box'])..[18] ^= 1;
    await expectLater(
      key.open({...encrypted, 'box': base64Encode(corrupted)}, owner),
      throwsA(isA<MemoryIssue>()),
    );
    await memory.setPaused(true);
    memory.dispose();
    start();
    await memory.sync();
    expect(memory.privateOn, true);
    await memory.disableNotes();
    await memory.setPaused(false);
    clear(group);
    await memory.sync(force: true);
    expect(node(group).content, bytes);
    expect(await NotesKey.load(owner), isNull);
    await memory.enableNotes('mật khẩu không khớp');
    expect(memory.privateOn, false);
    expect(memory.notice, NotesKey.wrong.message);
    await memory.enableNotes(pass);
    final preview = (await memory.preview(group))!;
    expect(await memory.restore(preview), 'Đã chép');
    expect(canonical(device.data[group]), contains('bí mật'));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('04C–F SQLite round trip, duplicate rollback, settings allowlist, OS registration warnings', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('memory-test');
    final a = AlarmStorage(path: '${dir.path}/a.db');
    final b = AlarmStorage(path: '${dir.path}/b.db');
    final source = DeviceMemory(a, notes: NoteStore(path: '${dir.path}/n1.db'));
    final dest = DeviceMemory(b, notes: NoteStore(path: '${dir.path}/n2.db'));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() async {
      messenger.setMockMethodCallHandler(DeviceMemory.channel, null);
      await a.close();
      await b.close();
      await source.notes.close();
      await dest.notes.close();
      await dir.delete(recursive: true);
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('wake.enabled', true);
    await prefs.setString('api_key', 'example-not-secret');
    await prefs.setString('app_theme_mode', 'dark');
    await prefs.setInt('health_step_goal', 8000);
    const settings = MemoryGroup.settings;
    final clean = await source.read(settings);
    expect(clean, {'app_theme_mode': 'dark', 'health_step_goal': 8000});
    await prefs.clear();
    await expectLater(
      dest.restore(settings, {...clean, 'api_key': 'ignored'}),
      throwsFormatException,
    );
    expect(prefs.getKeys(), isEmpty);
    await dest.restore(settings, clean);
    expect(await dest.read(settings), clean);
    await expectLater(
      dest.restore(settings, {'daily_menu': true, 'app_theme_mode': 'light'}),
      throwsA(same(occupied)),
    );
    expect(await dest.read(settings), clean);
    await (await a.database).insert('vocab_progress', {
      'vocab_id': 'demo',
      'used_count': 4,
    });
    await source.notes.save(
      const NoteFields(title: 'Mẫu', body: 'Nội dung riêng'),
      id: 'id-1',
      source: NoteSource.typed,
    );
    for (final group in [MemoryGroup.notes, MemoryGroup.words]) {
      final data = await source.read(group);
      final doubleRows = {
        'rows': [...data['rows'], ...data['rows']],
      };
      await expectLater(dest.restore(group, doubleRows), throwsA(anything));
      expect(group.count(await dest.read(group)), 0);
      await dest.restore(group, data);
      expect(await dest.read(group), data);
      await expectLater(dest.restore(group, data), throwsA(isA<MemoryIssue>()));
    }
    expect(await dest.notes.search('noi dung'), hasLength(1));
    messenger.setMockMethodCallHandler(
      DeviceMemory.channel,
      (call) async => switch (call.method) {
        'readMemoryTasks' => {'tasks': []},
        'readMemoryAlarms' => [],
        'restoreMemoryTasks' => 'blocked',
        'restoreMemoryAlarms' => 'disabled',
        _ => throw StateError(call.method),
      },
    );
    expect(await dest.restore(alarm, {'rows': []}), contains('tắt'));
    expect(
      await dest.restore(MemoryGroup.tasks, {'tasks': []}),
      contains('quyền'),
    );
  });

  for (final dark in [false, true]) {
    testWidgets('04G small screen, cancel, confirm, paused · dark=$dark', (
      tester,
    ) async {
      await prepare(tester);
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await memory.sync();
      clear(alarm);
      await memory.sync();
      await tester.pumpWidget(
        RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 720),
                textScaler: TextScaler.linear(1.3),
              ),
              child: MemoryScreen(
                memory: memory,
                otherGroups: const SizedBox(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await capture(tester, 'memory-$dark');
      final preview = find.byKey(const ValueKey('preview-alarms'));
      for (final confirm in [false, true]) {
        await tester.scrollUntilVisible(preview, 160);
        await tester.pumpAndSettle();
        await tester.tap(preview);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bản mới nhất'));
        await tester.pumpAndSettle();
        if (!confirm) await capture(tester, 'restore-$dark');
        await tester.tap(find.text(confirm ? 'Chép về' : 'Hủy'));
        await tester.pumpAndSettle();
        expect(device.imports, confirm ? 1 : 0);
      }
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      expect(find.text('Ghi chú riêng'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}

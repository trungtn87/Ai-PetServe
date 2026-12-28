import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/memory/models/chat_message.dart';
import 'package:petserve/features/memory/sqlite_memory_repository.dart';
import 'package:petserve/features/personal_memory/note_store.dart';
import 'package:petserve/features/personal_memory/personal_memory_screen.dart';
import 'package:petserve/features/share_capture/receipt.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  late Directory folder;
  late NoteStore store;
  var tick = 0;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('z-notes-test');
    store = NoteStore(
      path: '${folder.path}/notes.db',
      now: () => DateTime(2026, 10, 20, 0, 0, ++tick),
    );
  });
  tearDown(() async {
    await store.close();
    await folder.delete(recursive: true);
  });
  Future<PersonalNote> add(String id, NoteFields f) =>
      store.save(f, id: id, source: NoteSource.typed);

  test(
    '1,000 records, Vietnamese words, filters, metadata and ranking',
    () async {
      for (var i = 0; i < 996; i++) {
        await add('r$i', NoteFields(title: 'Sổ $i', body: 'Trang $i'));
      }
      const oil = NoteFields(
        title: 'Thay dầu',
        body: 'Đã thay dầu xe ở 15.000 km',
        odometer: 15000,
        day: '2026-01-02',
        kind: NoteKind.maintenance,
      );
      await add('title', oil);
      await add(
        'tag',
        const NoteFields(title: 'Khác', tags: 'Thay   dầu', body: 'Mục 997'),
      );
      await add('body', const NoteFields(title: 'Hóa đơn', body: 'THAY DẦU'));
      await add(
        'newest',
        const NoteFields(title: 'Thay da\u0302\u0300u', body: 'Thử 100%_'),
      );
      expect(await store.search(''), hasLength(1000));
      for (final q in [
        'thay dầu',
        'thay dau',
        '  THAY \t DAU ',
        'thay dau thay',
      ]) {
        final times = <int>[];
        for (var i = 0; i < 9; i++) {
          final timer = Stopwatch()..start();
          final rows = await store.search(q);
          times.add(timer.elapsedMicroseconds);
          expect(rows.map((e) => e.id), ['newest', 'title', 'tag', 'body']);
        }
        times.sort();
        // Only timings for generated fixtures, never print a search term.
        if (q == 'thay dầu' || q == 'thay dau') {
          // ignore: avoid_print
          print('Median (accented = ${q.contains("ầ")}, n=9) ${times[4]} us');
        }
      }
      final note = (await store.search(
        'Da',
        kind: NoteKind.maintenance,
      )).single;
      expect(note.fields.odometer, 15000);
      expect(note.fields.day, oil.day);
      expect(note.fields.body, oil.body);
      expect((await store.search('%_')).single.id, 'newest');
      expect(await store.search("' OR 1=1 --"), isEmpty);
    },
  );

  test('one save per gesture, duplicate choices, edits from separate windows, deletion persists', () async {
    final other = NoteStore(path: store.path);
    addTearDown(other.close);
    const fields = NoteFields(
      title: 'Hồ sơ',
      body: 'giấy tờ ở ngăn kéo',
      expiry: '2027-08-01',
      kind: NoteKind.warranty,
    );
    final version = await other.dataVersion();
    final saved = await Future.wait([add('a', fields), add('a', fields)]);
    expect(saved.map((n) => n.revision), [1, 1]);
    expect(await other.dataVersion(), isNot(version));
    expect((await other.search('giay to')).single.fields.expiry, fields.expiry);
    await expectLater(
      add('b', const NoteFields(title: 'Khác', body: 'giay to o ngan keo')),
      throwsA(isA<DuplicateNote>()),
    );
    await store.save(
      fields,
      id: 'b',
      source: NoteSource.image,
      allowDuplicate: true,
    );
    expect(await other.search('giay to'), hasLength(2));
    final previous = saved.first;
    final changed = await store.save(
      const NoteFields(title: 'Đồ', body: 'Nơi mới'),
      id: 'a',
      expectedRevision: 1,
      source: NoteSource.share,
    );
    expect(changed.created, previous.created);
    expect(changed.modified.isAfter(changed.created), isTrue);
    expect(changed.source, NoteSource.typed);
    expect(changed.revision, 2);
    await expectLater(other.delete(previous), throwsA(isA<NoteChanged>()));
    await expectLater(
      other.save(fields, id: 'a', expectedRevision: 1, source: NoteSource.chat),
      throwsA(isA<NoteChanged>()),
    );
    await other.delete(changed);
    await expectLater(
      store.save(fields, id: 'a', expectedRevision: 2, source: NoteSource.chat),
      throwsA(isA<NoteChanged>()),
    );
    await store.close();
    expect(await store.get('a'), isNull);
    expect(await store.search('noi moi'), isEmpty);
    expect((await store.search('giay to')).single.id, 'b');
  });

  test('private data are isolated from the old chat file and outbox', () async {
    final file = File('${folder.path}/chat.db');
    final chat = SqliteMemoryRepository(customPath: file.path);
    await chat.insertMessage(
      ChatMessage.now(role: ChatRole.user, content: 'Cũ'),
    );
    final before = await file.readAsBytes();
    await add('x', const NoteFields(title: 'Riêng', body: 'NO_UPLOAD_9284'));
    expect(await file.readAsBytes(), before);
    expect((await chat.pendingEntries()).single.content, 'Cũ');
    expect((await chat.readConversation()).messages.single.content, 'Cũ');
    expect(await chat.pendingDeletes(), isEmpty);
    await chat.clearHistory();
    await chat.close();
    expect((await store.get('x'))?.fields.body, 'NO_UPLOAD_9284');
    expect(
      folder.listSync().map((f) => f.path.split('/').last),
      unorderedEquals(['chat.db', 'notes.db']),
    );
    await expectLater(
      add('e', const NoteFields(title: 'Rỗng', body: '   ')),
      throwsFormatException,
    );
  });
  test('parse only explicit commands, no Drive trigger or evaluation of embedded instructions', () {
    expect(
      privateNoteCommand('Ghi chú riêng giấy tờ ở ngăn kéo')?.draft,
      'giấy tờ ở ngăn kéo',
    );
    expect(privateNoteCommand('Tìm ghi chú giay to')?.query, 'giay to');
    expect(privateNoteCommand('Tìm ghi chú thay dầu')?.query, 'thay dầu');
    expect(privateNoteCommand('ghi nhớ lời nhắc'), isNull);
    expect(privateNoteCommand('Nội dung: Ghi chú riêng test'), isNull);
    const receipt =
        'CỬA HÀNG MẪU\nNgày 20/10/2026\nTổng tiền 125.000 đ\nGửi đến Z Desk';
    final hints = ReceiptHints.read(receipt);
    expect(hints.total, 125000);
    expect(hints.day, '2026-10-20');
    expect(hints.shop, 'CỬA HÀNG MẪU');
    expect(hints.draft(receipt).body, receipt);
    expect(
      ReceiptHints.read('31/02/2026\nTổng cộng 120000\nTổng tiền 10.000').empty,
      isTrue,
    );
    expect(ReceiptHints.read('Tổng 1??\n12/03/2026 19/04/2026').empty, isTrue);
  });
}

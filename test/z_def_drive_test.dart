import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/core/storage/google_drive_storage.dart';
import 'package:petserve/features/google_drive/drive_api_client.dart';
import 'package:petserve/features/z_def/archive.dart';
import 'package:petserve/features/z_def/drive_backup.dart';
import 'package:petserve/features/z_def/prefs_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/z_def.dart';

import 'fakes/fake_google.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const local = PrefsZDefStorage();
  late MemoryGoogleDriveStorage account;
  late FakeDrive drive;
  late ZDefDrive backup;
  late DateTime now;
  late Campaign campaign;
  late String parent;
  FakeNode file(String name) =>
      drive.nodes.values.singleWhere((n) => n.name == name && !n.trashed);
  int parts(String name) =>
      (jsonDecode(file(name).content)['progress']['parts'] as int);
  ZDefDrive create() => ZDefDrive(
    clock: () => now,
    connect: () => ZDefArchive.connect(
      storage: account,
      client: DriveApiClient(
        tokens: FakeTokens(),
        email: () async => drive.email,
        httpClient: drive.client,
      ),
    ),
  );
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    now = DateTime.utc(2026, 1, 1, 18);
    drive = FakeDrive();
    parent = drive.add('PetServe Z', 'root', folder: true).id;
    account = MemoryGoogleDriveStorage(
      GoogleDriveAccount(email: drive.email, folderId: parent),
    );
    backup = create();
    campaign = (await Campaign.open(local))..backup = backup;
  });
  tearDown(() => backup.dispose());
  Future<void> save(int value) async {
    campaign.progress.parts = value;
    await campaign.save();
    await backup.resume();
  }

  test(
    'Drive giữ ngọc, đặc tính, lượt chọn, công thức và năm trận thắng',
    () async {
      final p = campaign.progress
        ..chapter = 32
        ..showDamage = false;
      for (int i = 1; i <= 155; i++) {
        p.stars[i] = 2;
      }
      for (final t in [TowerType.cannon, TowerType.gun]) {
        p.towers[t] = 10;
        p.ammo[t] = 5;
        p.apex[t] = Apex.of(t).first;
      }
      p.recipes.add(Fusion.grove);
      p.gems.addAll([
        Gem(GemKind.damage, BigInt.two),
        Gem(GemKind.hunter, BigInt.one << 96, RobotType.runner),
      ]);
      expect(p.equip(TowerType.gun, p.gems.first), isTrue);
      for (int i = 0; i < 5; i++) {
        p.wonBattle(
          MatchStats()
            ..damage[TowerType.gun] = 2000000
            ..fused['grove'] = 500000,
          earn: true,
        );
      }
      final m = p.mastery[TowerType.gun]!;
      m.choose(TowerType.gun, m.offers(TowerType.gun).first);
      expect(m.pending, greaterThan(0));
      expect(p.resistance['gun'], 1);
      await save(541);
      final expected = p.encode();
      final copy = (await backup.preview())!;
      p.gems.clear();
      p.mounted.clear();
      p.mastery.clear();
      p.victories.clear();
      p.resistance.clear();
      p.recipes.clear();
      await save(0);
      await campaign.restore(copy);
      expect((await Campaign.open(local)).progress.encode(), expected);
    },
  );

  test('Drive khôi phục cả hai tháp, đạn, module và khe thứ năm', () async {
    final p = campaign.progress;
    for (int n = 1; n <= 15; n++) {
      p.stars[n] = 2;
    }
    p.towers.addAll({
      TowerType.coil: 7,
      TowerType.mortar: 10,
      TowerType.cannon: 5,
      TowerType.gun: 10,
      TowerType.ice: 3,
      TowerType.beam: 4,
    });
    p.ammo[TowerType.gun] = 5;
    p.apex[TowerType.gun] = Apex.through;
    p.refined[TowerType.gun] = 111;
    p.passives[Passive.wall] = 5;
    p.wallRank = 12;
    p.ammo[TowerType.mortar] = 4;
    p.modules.addAll({'surge': 2, 'capacitor': 1, 'smoke': 3, 'penetrator': 2});
    await save(47);
    final expected = p.encode();
    final copy = (await backup.preview())!;
    p.modules.clear();
    p.towers.clear();
    p.apex.clear();
    p.refined.clear();
    p.wallRank = 0;
    await save(0);
    await campaign.restore(copy);
    final restored = Progress.decode(await local.read());
    expect(restored.encode(), expected);
    expect(restored.towerLimit, 5);
  });

  test('04A máy mới và máy cũ không ghi đè bất kỳ bản nào', () async {
    await save(100);
    final prefs = await SharedPreferences.getInstance();
    final old = prefs.getString('z_def.drive.verified')!;
    now = now.add(ZDefDrive.interval);
    await save(140);
    final files = {for (final n in drive.nodes.values) n.id: n.content};
    for (final known in [null, old]) {
      if (known == null) {
        await prefs.remove('z_def.drive.verified');
      } else {
        await prefs.setString('z_def.drive.verified', known);
      }
      now = now.add(ZDefDrive.interval);
      await save(3);
      await backup.flush();
      expect(backup.status, ZDefDrive.conflict);
      expect({for (final n in drive.nodes.values) n.id: n.content}, files);
      expect(Progress.decode(await local.read()).parts, 3);
    }
  });

  test('04A mất xác nhận, mở lại hai lần, tệp bị mất', () async {
    await save(99);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('z_def.drive.verified');
    await prefs.setBool('z_def.drive.pending', true);
    final files = {for (final n in drive.nodes.values) n.id: n.content};
    now = now.add(const Duration(days: 2));
    await backup.flush();
    await backup.flush();
    expect(prefs.getString('z_def.drive.verified'), isNotNull);
    expect({for (final n in drive.nodes.values) n.id: n.content}, files);
    file('current.json').trashed = true;
    now = now.add(ZDefDrive.interval);
    await save(120);
    expect(backup.status, ZDefDrive.conflict);
    expect({for (final n in drive.nodes.values) n.id: n.content}, files);
  });

  test('04A máy mới không ghi đè lịch sử còn lại khi mất current', () async {
    await save(55);
    file('current.json').trashed = true;
    SharedPreferences.setMockInitialValues({});
    await save(9);
    expect(backup.status, ZDefDrive.conflict);
    expect(parts('2026-01-02.json'), 55);
    expect(parts('2026-01.json'), 55);
    expect(
      drive.nodes.values.where((n) => n.name == 'current.json' && !n.trashed),
      isEmpty,
    );
    await save(55);
    expect(parts('current.json'), 55);
  });

  test('04A dừng khi current trùng tên với tệp khác', () async {
    await save(40);
    drive.add('current.json', file('Z def').id);
    final original = {for (final n in drive.nodes.values) n.id: n.content};
    now = now.add(ZDefDrive.interval);
    await save(6);
    expect(backup.status, DriveChanged.message);
    expect({for (final n in drive.nodes.values) n.id: n.content}, original);
  });

  test('Tự lưu, gộp 5 phút và đẩy bản mới nhất khi rời game', () async {
    await save(100);
    expect(file('Z def').parents, [parent]);
    expect(file('current.json').parents, [file('Z def').id]);
    expect(parts('2026-01-02.json'), 100);
    expect(parts('2026-01.json'), 100);
    expect(backup.status, startsWith('Đã lưu tiến trình Z def lên Drive lúc'));
    final requests = drive.requests.length;
    now = now.add(const Duration(minutes: 4, seconds: 59));
    await save(90);
    await save(80);
    expect(drive.requests, hasLength(requests));
    now = now.add(const Duration(seconds: 1));
    await backup.resume();
    expect(parts('current.json'), 80);
    await save(10);
    await backup.flush();
    expect(parts('current.json'), 10);
    await campaign.reset();
    await backup.flush();
    expect(await local.read(), isNull);
    expect(parts('current.json'), 10);
    await save(5);
    expect(parts('2026-01-02.json'), 10);
  });

  test('Giữ 7 ngày, 12 tháng và không động tệp ngoài Z def', () async {
    for (int i = 1; i <= 14; i++) {
      now = DateTime.utc(2025, i, 1);
      await save(i);
      if (i == 1) drive.add('2000-01.json', file('backups').id);
    }
    final names = drive.filesIn(file('backups').id).map((n) => n.name);
    expect(names.where((s) => s.length == 15), hasLength(7));
    expect(names.where((s) => s.length == 12), hasLength(13));
    expect(
      names,
      containsAll(['2000-01.json', '2026-02.json', '2026-02-01.json']),
    );
    expect(names, isNot(contains('2025-02.json')));
  });

  test('Ngoại tuyến, chưa kết nối, mở lại và ghi khi có mạng', () async {
    final original = await account.read();
    await account.clear();
    await save(12);
    expect(drive.requests, isEmpty);
    await account.save(original);
    drive.extra = (_) async => throw const SocketException('offline');
    await save(13);
    expect(backup.status, ZDefDrive.unavailable);
    expect(Progress.decode(await local.read()).parts, 13);
    backup.dispose();
    backup = create();
    drive.extra = null;
    await backup.resume();
    expect(parts('current.json'), 13);
  });

  test('Xác nhận mới thay máy, phải đọc lại đúng before-restore', () async {
    campaign.progress.samples[Mutation.shield] = 137;
    campaign.progress.tech[Mutation.shield] = 2;
    await save(21);
    campaign.progress.tech[Mutation.shield] = 3;
    await save(42);
    final copy = (await backup.preview())!;
    expect(copy.progress.parts, 21);
    expect(copy.savedAt, now);
    expect(Progress.decode(await local.read()).parts, 42);
    drive.extra = (r) async {
      if (r.url.path.startsWith('/upload/')) {
        throw const SocketException('offline');
      }
      return null;
    };
    await expectLater(campaign.restore(copy), throwsA(anything));
    expect(Progress.decode(await local.read()).parts, 42);
    drive.extra = null;
    await campaign.restore(copy);
    expect(file('before-restore.json').parents, [file('backups').id]);
    expect(parts('before-restore.json'), 42);
    expect(campaign.progress.samples[Mutation.shield], 137);
    expect(campaign.progress.rank(Mutation.shield), 2);
    expect(
      jsonDecode(
        file('before-restore.json').content,
      )['progress']['tech']['shield'],
      3,
    );
    expect(Progress.decode(await local.read()).parts, 21);
    expect(campaign.progress.parts, 21);
    await backup.flush();
    expect(parts('current.json'), 21);
    file('current.json').content = '{}';
    await expectLater(campaign.restore(copy), throwsFormatException);
    expect(campaign.progress.parts, 21);
  });

  test('Bản hỏng trên máy vẫn được giữ trước khi lấy lại', () async {
    await save(98);
    final copy = (await backup.preview())!;
    await local.write('{');
    final damaged = (await Campaign.open(local))..backup = backup;
    expect(damaged.corrupt, isTrue);
    await damaged.restore(copy);
    expect(file('before-restore.json').content, '{');
    expect(damaged.progress.parts, 98);
  });

  test('Đổi tài khoản hay thư mục sau lần lưu, kể cả mở lại', () async {
    await save(22);
    final original = await account.read();
    final other = drive.add('PetServe Z', 'root', folder: true);
    now = now.add(ZDefDrive.interval);
    for (final changed in [
      original.copyWith(email: 'other@example.invalid'),
      original.copyWith(folderId: other.id),
    ]) {
      await account.save(changed);
      backup.dispose();
      campaign.backup = backup = create();
      await save(50);
      expect(backup.status, DriveChanged.message);
      expect(parts('current.json'), 22);
      expect(drive.filesIn(other.id), isEmpty);
    }
    await account.save(original);
    file('Z def').trashed = true;
    await backup.resume();
    expect(backup.status, DriveChanged.message);
    expect(parts('current.json'), 22);
  });

  test('Đổi tài khoản ngay sau ghi ngày thì dừng trước bản tháng', () async {
    await save(1);
    now = now.add(ZDefDrive.interval);
    drive.extra = (r) async {
      if (r.url.path.startsWith('/upload/')) await account.clear();
      return null;
    };
    await save(2);
    expect(backup.status, DriveChanged.message);
    expect(parts('2026-01.json'), 1);
    expect(parts('current.json'), 1);
  });
}

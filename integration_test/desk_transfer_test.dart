import 'dart:io';

import 'package:flutter/widgets.dart' show AppLifecycleState;

import 'package:petserve/features/music/local_music.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:petserve/features/remote_desktop/file_transfers.dart';
import 'package:petserve/features/remote_desktop/zdesk_protocol.dart';
import 'package:uuid/uuid.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const pairing = String.fromEnvironment('deskTest');
  testWidgets('Android pairs, sends, receives and imports the PC audio fixture', (
    tester,
  ) async {
    final service = DeskTransfers.forTesting();
    addTearDown(service.client.close);
    addTearDown(service.transport.close);
    final paired = await service.client.pair(
      PairingCode.tryParse(pairing, allowLoopbackForTesting: true)!,
      phoneName: 'Android fixture',
    );
    expect(paired.ok, isTrue, reason: paired.message);
    final out = Directory(
      (await DeskTransfers.native.invokeMethod<String>('outbox'))!,
    );
    final id = const Uuid().v4();
    final dir = await Directory(p.join(out.path, id)).create(recursive: true);
    await File(p.join(dir.path, 'name')).writeAsString('android-fixture.bin');
    await File(p.join(dir.path, 'data'))
        .writeAsBytes(List.filled(1048576 + 13, 27));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await service.sync();
    expect(service.items[id]?['state'], 'done', reason: service.status);
    for (
      var i = 0;
      i < 8 && !service.items.values.any((e) => e['kind'] == 'offer');
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await service.sync();
    }
    final offer = service.items.values.firstWhere((e) => e['kind'] == 'offer');
    expect(offer['state'], 'done', reason: service.status);
    expect(offer['target'], startsWith('content://media/'));
    final received = await File(
      '/storage/emulated/0/Download/PetServe/fixture.bin',
    ).readAsBytes();
    expect(received.length, 1048576 + 17);
    expect(received.every((b) => b == 41), isTrue);
    await service.music('https://youtu.be/abcdefghijk');
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await service.sync();
      if (service.items.values.any(
        (e) => e['kind'] == 'music' && e['state'] == 'done',
      )) {
        break;
      }
    }
    final music = service.items.values.firstWhere((e) => e['kind'] == 'music');
    expect(music['state'], 'done', reason: music.toString() + service.status);
    final target = music['target'] as String;
    expect(target, startsWith('content://media/'));
    final library = await LocalMusic.instance.visibleTracks();
    expect(library.any((track) => track.id == target), isTrue);
    final published = File(
      '/storage/emulated/0/Music/PetServe/${library.firstWhere((track) => track.id == target).name}',
    );
    expect(await published.length(), 32044);
  }, skip: pairing.isEmpty);
}

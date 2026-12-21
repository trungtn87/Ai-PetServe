import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/music/local_music.dart';
import 'package:petserve/features/remote_desktop/file_transfers.dart';
import 'package:petserve/features/remote_desktop/remote_desktop_store.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
  const block = 1048576;
  final bytes = Uint8List(block + 2)..last = 41;
  final sha = sha256.convert(bytes).toString();
  late Directory dir;
  late DeskTransfers transfers;
  final offsets = <int>[];
  final commands = <String>[];
  bool cut = false, cancel = false;
  setUp(() async {
    cut = cancel = false;
    offsets.clear();
    commands.clear();
    dir = await Directory.systemTemp.createTemp();
    final out = await Directory('${dir.path}/outbox').create();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      DeskTransfers.native,
      (call) async => out.path,
    );
    messenger.setMockMethodCallHandler(LocalMusic.publicChannel, (call) async {
      expect(call.method, 'download');
      expect(await File('${dir.path}/$id/part').readAsBytes(), bytes);
      return 'content://media/external/downloads/1';
    });
    final state = RemoteDesktopState.fresh()
      ..desk = const PairedPeer(
        name: 'PC',
        host: '127.0.0.1',
        port: 1,
        peerKey: 'fixture',
      );
    transfers = DeskTransfers.forTesting(
      testRoot: dir,
      store: InMemoryRemoteDesktopStore(state),
      mockCommand: (action, params) async {
        commands.add(action);
        if (action == 'file.list') {
          return {
            'entries': [
              {
                'id': id,
                'direction': 'offer',
                'size': bytes.length,
                'sha': sha,
                'name': 'fixture.bin',
              },
            ],
          };
        }
        expect(params['id'], id);
        return {};
      },
      mockChunk: (offset, _) async {
        offsets.add(offset);
        if (cancel) await transfers.cancel(transfers.items[id]!);
        if (cut && offset > 0) throw const SocketException('offline');
        return bytes.sublist(offset, offset == 0 ? block : null);
      },
    );
  });
  tearDown(() async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    transfers.client.close();
    transfers.transport.close();
    await dir.delete(recursive: true);
  });
  test(
    'paused and detached: single loop, resume verified offer from offset',
    () async {
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      cut = true;
      await Future.wait([transfers.sync(), transfers.sync()]);
      expect(commands, ['file.list']);
      expect(transfers.waiting, isTrue);
      expect(transfers.items[id]?['offset'], block);
      cut = false;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.detached);
      await transfers.sync();
      expect(offsets, [0, block, block]);
      expect(commands.last, 'file.ack');
      expect(transfers.items[id]?['state'], 'done');
      expect(transfers.remaining, 0);
    },
  );
  test('poll only lists once, cancel targets the current offer', () async {
    expect(await transfers.checkOffers(), isTrue);
    expect(commands, ['file.list']);
    expect(offsets, isEmpty);
    cancel = true;
    await transfers.sync();
    expect(offsets, [0]);
    expect(commands.last, 'file.cancel');
    expect(transfers.items[id]?['state'], 'cancelled');
  });
}

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:petserve/features/music/local_music.dart';
import 'package:petserve/features/music/music_card.dart';

/// Một tệp WAV im lặng, đủ dài để kiểm tra lúc đang phát.
Uint8List _silence(int seconds) {
  const rate = 8000;
  final data = rate * seconds * 2;
  final bytes = ByteData(44 + data);
  void text(int at, String value) {
    for (var i = 0; i < value.length; i++) {
      bytes.setUint8(at + i, value.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  bytes.setUint32(4, 36 + data, Endian.little);
  text(8, 'WAVEfmt ');
  bytes
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  text(36, 'data');
  bytes.setUint32(40, data, Endian.little);
  return bytes.buffer.asUint8List();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('phát nhạc thì Android hiện thẻ nhạc', (tester) async {
    await startMusicCard();
    final music = LocalMusic.instance;
    final file = File(p.join((await LocalMusic.library()).path, 'thu-the.wav'));
    await file.writeAsBytes(_silence(60));
    addTearDown(() async {
      await music.execute('stop');
      if (await file.exists()) await file.delete();
    });
    final track = MusicTrack.file(file);
    const card = AndroidMusicCard();

    Future<MusicCardStatus> until(bool Function(MusicCardStatus) ready) async {
      late MusicCardStatus status;
      for (var i = 0; i < 40; i++) {
        status = (await card.status())!;
        if (ready(status)) break;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      return status;
    }

    await music.select(track, [track]);
    final playing = await until((s) => s.shown && s.serviceForeground);
    expect(playing.problem, isNull);
    expect(playing.shown, isTrue);
    expect(playing.serviceForeground, isTrue);

    await music.execute('stop');
    expect((await until((s) => !s.shown)).shown, isFalse);

    // Phát lại sau khi tắt hẳn vẫn phải có thẻ.
    await music.select(track, [track]);
    expect((await until((s) => s.shown)).problem, isNull);
  });
}

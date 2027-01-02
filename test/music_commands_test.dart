import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:petserve/features/music/local_music.dart';
import 'package:petserve/features/music/music_commands.dart';

class _Player extends Fake implements AudioPlayer {
  final events = <String>[];

  @override
  bool playing = false;
  @override
  ProcessingState processingState = ProcessingState.ready;
  @override
  final sequence = <IndexedAudioSource>[
    AudioSource.uri(
      Uri.file('z.mp3'),
      tag: const MediaItem(id: 'z', title: 'Z'),
    ),
  ];
  @override
  SequenceState get sequenceState => SequenceState(
    sequence: sequence,
    currentIndex: 0,
    shuffleIndices: [0],
    shuffleModeEnabled: false,
    loopMode: LoopMode.off,
  );

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    expect(position, Duration.zero);
    events.add('seek');
  }

  @override
  Future<void> play() async => events.add('play');
  @override
  Future<void> pause() async => events.add('pause');
  @override
  Future<void> shuffle() async => events.add('shuffle');
  @override
  Future<void> setShuffleModeEnabled(bool enabled) async =>
      events.add('shuffle=$enabled');
}

class _Music extends LocalMusic {
  _Music(super.player) : super.withPlayer();
  int scans = 0;

  @override
  Future<List<MusicTrack>> visibleTracks() async {
    scans++;
    return [MusicTrack('z', 'z.mp3', Uri.file('z.mp3'))];
  }
}

class _Songs extends _Music {
  _Songs(super.player);
  @override
  Future<List<MusicTrack>> visibleTracks() async => [
    for (final name in ['Mưa xuân.mp3', 'Hát cho mẹ.mp3', 'Z.mp3'])
      MusicTrack(name, name, Uri.file(name)),
  ];
}

void main() {
  test('“Phát bài hát X” tìm bài X, tên bài có chữ hát vẫn đúng', () async {
    final music = _Songs(_Player());
    addTearDown(music.libraryChanges.close);
    expect(
      await music.execute('title', 'hát Không có bài này'),
      contains('chưa tìm thấy'),
    );
    // Bài tìm được thì chạy tới bước nạp bài của trình phát giả.
    for (final title in ['hát Mưa xuân', 'hát cho mẹ', 'mưa xuân']) {
      await expectLater(
        music.execute('title', title),
        throwsA(isA<UnimplementedError>()),
        reason: title,
      );
    }
  });

  test('Hỏi đang phát bài gì không đổi trạng thái phát', () async {
    final player = _Player();
    final music = _Music(player);
    addTearDown(music.libraryChanges.close);
    expect(await music.execute('now'), 'Đang tạm dừng Z.');
    player.playing = true;
    expect(await music.execute('now'), 'Đang phát Z.');
    expect(player.events, isEmpty);
    expect(music.scans, 0);
  });

  test(
    'Phát tiếp không quét lại thư viện, chỉ tua về đầu nếu đã hết bài',
    () async {
      final player = _Player();
      final music = _Music(player);
      addTearDown(music.libraryChanges.close);
      expect(await music.execute('play'), 'Đang phát Z.');
      player.processingState = ProcessingState.completed;
      await music.execute('play');
      expect(music.scans, 0);
      expect(player.events, ['play', 'seek', 'play']);
    },
  );

  test('Phát ngẫu nhiên bật shuffle trước khi phát lại', () async {
    final player = _Player()..playing = true;
    final music = _Music(player);
    addTearDown(music.libraryChanges.close);
    await music.execute('random');
    expect(player.events, ['pause', 'seek', 'shuffle', 'shuffle=true', 'play']);
  });

  test('overlay music calls return immediately after unregister', () async {
    const portName = 'petserve.local_music';
    const limit = Duration(milliseconds: 50);
    addTearDown(unregisterMusicCommands);
    registerMusicCommands();
    expect(IsolateNameServer.lookupPortByName(portName), isNotNull);

    unregisterMusicCommands();
    final timer = Stopwatch()..start();
    final status = await musicPlaybackContext();
    timer.stop();
    expect(timer.elapsed, lessThan(limit));
    expect(status, isNull);

    timer
      ..reset()
      ..start();
    final response = await dispatchMusicCommand('play', '');
    timer.stop();
    expect(timer.elapsed, lessThan(limit));
    expect(response.isError, isTrue);
    expect(response.text, contains('mở Petserve'));
    expect(IsolateNameServer.lookupPortByName(portName), isNull);
  });

  test(
    'download commands preserve the video ID and ordinary links stay in chat',
    () {
      const link = 'https://youtu.be/AbCdEf12345';
      expect(parseMusicCommand('Z ơi, tải bài này $link'), ('download', link));
      expect(parseMusicCommand('Bạn thấy bài này thế nào? $link'), isNull);
    },
  );

  test('Z recognizes accented and unaccented shuffle commands', () {
    expect(parseMusicCommand('Z ơi, mở nhạc ngẫu nhiên!'), ('random', ''));
    expect(parseMusicCommand('Z ơi, tắt nhạc!'), ('stop', ''));
    expect(parseMusicCommand('tạm dừng nhạc'), ('pause', ''));
    expect(parseMusicCommand('mo nhac random'), ('random', ''));
    expect(parseMusicCommand('tắt phát ngẫu nhiên'), ('linear', ''));
  });

  test('song titles are normalized and ordinary chat stays with the AI', () {
    expect(parseMusicCommand('Phát bài Đêm Mưa'), ('title', 'dem mua'));
    expect(parseMusicCommand('Làm thế nào để mở nhạc?'), isNull);
    expect(parseMusicCommand('mở bài'), isNull);
  });
}

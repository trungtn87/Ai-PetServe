import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:petserve/features/music/local_music.dart';
import 'package:petserve/features/music/track_titles.dart';

String _link(String id) => 'https://www.youtube.com/watch?v=$id';

Map<String, dynamic> _job(String id, String name, String target) => {
  'id': id,
  'kind': 'music',
  'url': _link(id),
  'name': name,
  'target': target,
  'state': 'done',
};

MusicTrack _track(String id, String name) =>
    MusicTrack(id, name, Uri.parse('content://media/$id'));

class _Player extends Fake implements AudioPlayer {
  _Player(this.sequence);
  @override
  List<IndexedAudioSource> sequence;
  List<String> loaded = [];
  int seeks = 0;
  @override
  bool get playing => false;
  @override
  Future<void> seek(Duration? position, {int? index}) async => seeks++;
  @override
  Future<Duration?> setAudioSources(
    List<AudioSource> audioSources, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
    ShuffleOrder? shuffleOrder,
  }) async {
    sequence = audioSources.cast<IndexedAudioSource>();
    loaded = [for (final s in sequence) (s.tag as MediaItem).title];
    return null;
  }

  @override
  Future<void> play() async {}
}

void main() {
  const broken = 'YT - Kh\uFFFDng M\uFFFDn ng.m4a';
  const upper = 'YT - NHC BUN.m4a';
  late Directory dir;
  late File file;
  late List<String> asked;
  late Map<String, http.Response> replies;
  late List<Map<String, dynamic>> jobs;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('titles');
    file = File('${dir.path}/music-titles.json');
    asked = [];
    replies = {};
    jobs = [];
    addTearDown(() => dir.delete(recursive: true));
  });

  TrackTitles titles() => TrackTitles(
    downloads: () async => jobs,
    file: () async => file,
    client: MockClient((request) async {
      expect(request.url.host, 'www.youtube.com');
      expect(request.url.path, '/oembed');
      final url = request.url.queryParameters['url']!;
      asked.add(url);
      return replies[url] ?? (throw const SocketException('mất mạng'));
    }),
  );

  http.Response reply(String title) => http.Response.bytes(
    utf8.encode(jsonEncode({'title': title})),
    200,
    headers: {'content-type': 'application/json'},
  );

  test('chỉ nghi các bài YouTube đã mất chữ có dấu', () {
    expect(TrackTitles.suspect(broken), isTrue);
    expect(TrackTitles.suspect(upper), isTrue);
    expect(TrackTitles.suspect('YT - Bài lành.m4a'), isFalse);
    expect(TrackTitles.suspect('Nhac cua toi.mp3'), isFalse);
  });

  test('lấy lại tên gốc, giữ nguyên tên tệp và nhớ cho lần sau', () async {
    jobs = [_job('aaaaaaaaaaa', broken, 'a'), _job('bbbbbbbbbbb', upper, 'b')];
    replies = {
      _link('aaaaaaaaaaa'): reply('Không Mặn  Nồng | Bản thử'),
      _link('bbbbbbbbbbb'): reply('NHẠC BUỒN'),
    };
    final tracks = [
      _track('a', broken),
      _track('b', upper),
      _track('c', 'YT - Bài lành.m4a'),
    ];
    final first = titles();
    expect((await first.apply(tracks)).map((t) => t.title), [
      for (final t in tracks) t.title,
    ]);
    expect(await first.refresh(tracks), isTrue);
    final fixed = await first.apply(tracks);
    expect(fixed.map((t) => t.title), [
      'YT - Không Mặn Nồng | Bản thử',
      'YT - NHẠC BUỒN',
      'YT - Bài lành',
    ]);
    expect(fixed.map((t) => t.name), tracks.map((t) => t.name));
    expect(fixed.map((t) => t.uri), tracks.map((t) => t.uri));

    // Mở lại app: đọc từ máy, không hỏi YouTube nữa.
    asked.clear();
    final second = titles();
    expect((await second.apply(tracks)).first.title, contains('Không Mặn'));
    expect(await second.refresh(tracks), isFalse);
    expect(asked, isEmpty);
  });

  test('bài trong thư mục Owner chọn được nhận ra theo tên tệp', () async {
    jobs = [_job('aaaaaaaaaaa', broken, 'content://media/1')];
    replies = {_link('aaaaaaaaaaa'): reply('Không Mặn Nồng')};
    final tracks = [_track('content://tree/x', broken)];
    final t = titles();
    await t.refresh(tracks);
    expect((await t.apply(tracks)).single.title, 'YT - Không Mặn Nồng');
  });

  test('hai video trùng tên hỏng thì không đoán', () async {
    jobs = [_job('aaaaaaaaaaa', broken, 'a'), _job('bbbbbbbbbbb', broken, 'b')];
    final t = titles();
    expect(await t.refresh([_track('khác', broken)]), isFalse);
    expect(asked, isEmpty);
  });

  test('tên vốn không dấu không bị thay bằng tên khác', () async {
    const english = 'YT - DEEP HOUSE 2026.m4a';
    jobs = [_job('aaaaaaaaaaa', english, 'a')];
    replies = {_link('aaaaaaaaaaa'): reply('Tên đã đổi hẳn')};
    final tracks = [_track('a', english)];
    final t = titles();
    await t.refresh(tracks);
    expect((await t.apply(tracks)).single.title, 'YT - DEEP HOUSE 2026');
  });

  test(
    'video bị gỡ thì giữ tên cũ và không hỏi lại, mất mạng thì hỏi lại',
    () async {
      jobs = [
        _job('aaaaaaaaaaa', broken, 'a'),
        _job('bbbbbbbbbbb', upper, 'b'),
      ];
      replies = {_link('aaaaaaaaaaa'): http.Response('Not Found', 404)};
      final tracks = [_track('a', broken), _track('b', upper)];
      final t = titles();
      expect(await t.refresh(tracks), isFalse);
      expect((await t.apply(tracks)).first.title, contains('\uFFFD'));
      replies[_link('bbbbbbbbbbb')] = reply('NHẠC BUỒN');
      asked.clear();
      expect(await t.refresh(tracks), isTrue);
      expect(asked, [_link('bbbbbbbbbbb')]);
    },
  );

  test('tệp tên bị hỏng hoặc không đọc được lượt tải vẫn hiện nhạc', () async {
    await file.writeAsString('{dở');
    final tracks = [_track('a', broken)];
    expect(await titles().apply(tracks), tracks);
    final failing = TrackTitles(
      downloads: () async => throw StateError('hỏng'),
      file: () async => file,
    );
    await file.writeAsString('{"x":"y"}');
    expect(await failing.apply(tracks), tracks);
    expect(await failing.refresh(tracks), isFalse);
  });

  test('tên vừa sửa được nạp lại để lên thẻ nhạc', () async {
    AudioSource source(String title) => AudioSource.uri(
      Uri.parse('content://media/a'),
      tag: MediaItem(id: 'a', title: title),
    );
    final player = _Player([source('YT - hỏng') as IndexedAudioSource]);
    final music = LocalMusic.withPlayer(player, titles: titles());
    addTearDown(music.libraryChanges.close);
    final track = _track('a', broken).withTitle('YT - Không Mặn Nồng');
    await music.select(track, [track]);
    expect(player.loaded, ['YT - Không Mặn Nồng']);
    await music.select(track, [track]);
    expect(player.seeks, 1);
  });
}

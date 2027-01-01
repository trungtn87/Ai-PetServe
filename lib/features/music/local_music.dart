import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'track_titles.dart';

class MusicTrack {
  final String id;
  final String name;
  final Uri uri;
  final String? _title;
  MusicTrack(this.id, this.name, this.uri, [this._title]);
  factory MusicTrack.file(File file) =>
      MusicTrack(file.path, p.basename(file.path), file.uri);
  static int compareByName(MusicTrack a, MusicTrack b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());

  String get title => _title ?? p.basenameWithoutExtension(name);

  /// Đổi tên hiển thị, giữ nguyên tệp.
  MusicTrack withTitle(String title) => MusicTrack(id, name, uri, title);

  /// Bài này đã nằm trong hàng phát, với đúng tên đang hiển thị.
  bool queuedAs(MediaItem item) =>
      item.id == id && (_title == null || item.title == _title);
}

/// Nối trình phát với thẻ nhạc của Android. Gọi một lần trước khi mở giao diện.
Future<void> startMusicCard() => JustAudioBackground.init(
  androidNotificationChannelId: 'com.trungtn87.petserve.music',
  androidNotificationChannelName: 'Nhạc trên máy',
  androidNotificationOngoing: true,
);

class LocalMusic {
  @visibleForTesting
  LocalMusic.withPlayer(this.player, {TrackTitles? titles})
    : titles = titles ?? TrackTitles.instance;
  static final instance = LocalMusic.withPlayer(AudioPlayer());
  final AudioPlayer player;
  final TrackTitles titles;
  final libraryChanges = StreamController<void>.broadcast();
  final _random = Random();
  Future<void> _pending = Future.value();

  Future<T> _ordered<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  static Future<Directory> library() async {
    final root = await getApplicationSupportDirectory();
    return Directory(p.join(root.path, 'local_music')).create(recursive: true);
  }

  static Future<List<File>> tracks() async {
    final files = await (await library())
        .list()
        .where((e) => e is File)
        .cast<File>()
        .toList();
    files.sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    return files;
  }

  String? get activePath =>
      (player.sequenceState.currentSource?.tag as MediaItem?)?.id;

  static const folderChannel = MethodChannel('petserve/music-folder');
  static const publicChannel = MethodChannel('petserve/public-music');
  static bool isPublic(String id) => id.startsWith('content://media/');
  static Future<bool> targetExists(String id) async {
    if (!isPublic(id)) return File(id).exists();
    try {
      return await publicChannel.invokeMethod<bool>('exists', id) == true;
    } on PlatformException {
      return false;
    }
  }

  String? folderName;
  String get playbackStatus {
    if (activePath == null) return 'chưa có bài';
    if (player.processingState == ProcessingState.completed) {
      return 'đã phát hết';
    }
    return player.playing ? 'đang phát' : 'đang tạm dừng';
  }

  String? get activeTitle =>
      (player.sequenceState.currentSource?.tag as MediaItem?)?.title;

  Future<List<MusicTrack>> visibleTracks() async => titles.apply(await _scan());

  Future<List<MusicTrack>> _scan() async {
    final folder = Platform.isAndroid
        ? await folderChannel.invokeMapMethod<String, dynamic>('list')
        : null;
    folderName = folder?['name'] as String?;
    if (folder == null) {
      final shared = Platform.isAndroid
          ? await publicChannel.invokeListMethod<dynamic>('tracks')
          : null;
      final combined = [
        ...(await tracks()).map(MusicTrack.file),
        for (final row in shared ?? [])
          MusicTrack(row['uri'], row['name'], Uri.parse(row['uri'])),
      ];
      combined.sort(MusicTrack.compareByName);
      return combined;
    }
    return [
      for (final row in folder['tracks'] as List)
        MusicTrack(row['uri'], row['name'], Uri.parse(row['uri'])),
    ];
  }

  Future<void> changeSource({required bool pick}) => _ordered(() async {
    if (pick) {
      if (await folderChannel.invokeMethod<bool>('pick') != true) return;
    } else {
      await folderChannel.invokeMethod<void>('library');
    }
    await _clearQueue();
    libraryChanges.add(null);
  });

  Future<void> _clearQueue() async {
    if (player.sequence.isEmpty) return;
    await player.stop();
    await player.clearAudioSources();
  }

  Future<void> remove(MusicTrack track) => _ordered(() async {
    if (isPublic(track.id)) {
      await publicChannel.invokeMethod<void>('hide', track.id);
    } else if (track.uri.scheme == 'content') {
      await folderChannel.invokeMethod<void>('hide', track.id);
    } else {
      final file = File.fromUri(track.uri);
      if (p.dirname(file.path) != (await library()).path) {
        throw StateError('Tệp nằm ngoài thư viện Z.');
      }
      if (await file.exists()) await file.delete();
    }
    final index = player.sequence.indexWhere(
      (s) => (s.tag as MediaItem).id == track.id,
    );
    if (index >= 0) {
      if (player.sequence.length == 1) {
        await _clearQueue();
      } else {
        await player.removeAudioSourceAt(index);
      }
    }
    libraryChanges.add(null);
  });

  AudioSource _source(MusicTrack track) => AudioSource.uri(
    track.uri,
    // Tên app và nguồn nhạc giúp thẻ nhạc ngoài màn hình khóa dễ nhận ra.
    tag: MediaItem(
      id: track.id,
      title: track.title,
      artist: 'PetServe Z',
      album: folderName ?? 'Nhạc trên máy',
    ),
  );

  Future<void> includeImported(List<File> added) =>
      includeTracks(added.map(MusicTrack.file).toList());

  Future<void> includeTracks(List<MusicTrack> added) => _ordered(() async {
    if (added.isNotEmpty) libraryChanges.add(null);
    if (player.sequence.isEmpty ||
        ((player.sequence.first.tag as MediaItem).id.startsWith('content://') &&
            !isPublic((player.sequence.first.tag as MediaItem).id))) {
      return;
    }
    final queued = player.sequence.map((s) => (s.tag as MediaItem).id).toSet();
    final newSources = [
      for (final f in added)
        if (queued.add(f.id)) _source(f),
    ];
    if (newSources.isNotEmpty) await player.addAudioSources(newSources);
  });

  Future<void> _start(
    List<MusicTrack> files,
    int index, {
    bool shuffle = false,
  }) async {
    if (shuffle && player.playing) await player.pause();
    final queue = player.sequence;
    if (queue.length == files.length &&
        files.indexed.every((f) => f.$2.queuedAs(queue[f.$1].tag as MediaItem))) {
      await player.seek(Duration.zero, index: index);
    } else {
      await player.setAudioSources(
        files.map(_source).toList(),
        initialIndex: index,
      );
    }
    if (shuffle) {
      await player.shuffle();
      await player.setShuffleModeEnabled(true);
    }
    _play();
  }

  void _play() {
    // play() completes when playback stops. Commands must return while it is playing.
    unawaited(player.play().catchError((Object _) {}));
  }

  Future<void> select(MusicTrack file, List<MusicTrack> files) =>
      _ordered(() => _start(files, files.indexOf(file)));

  Future<void> playImported(String id) => _ordered(() async {
    if (Platform.isAndroid) await folderChannel.invokeMethod<void>('library');
    final files = await visibleTracks();
    final index = files.indexWhere((f) => f.id == id);
    if (index < 0) throw StateError('Bài đã bị gỡ.');
    libraryChanges.add(null);
    await _start(files, index);
  });

  Future<String> execute(
    String action, [
    String title = '',
  ]) => _ordered(() async {
    if (action == 'stop') {
      await _clearQueue();
      return 'Nhạc đã tắt.';
    }
    if (action == 'pause') {
      if (activePath == null) return 'Chưa có bài nào đang phát.';
      await player.pause();
      return 'Đã tạm dừng nhạc.';
    }
    if (action == 'now') {
      final name = activeTitle ?? '';
      return activePath == null || name.isEmpty
          ? 'Chưa có bài nào đang phát.'
          : player.playing
          ? 'Đang phát $name.'
          : 'Đang tạm dừng $name.';
    }
    if (action == 'linear') {
      await player.setShuffleModeEnabled(false);
      return 'Đã tắt phát ngẫu nhiên.';
    }
    if (action == 'play' && activePath != null) {
      if (player.processingState == ProcessingState.completed) {
        await player.seek(Duration.zero);
      }
      _play();
    } else if (action == 'next' || action == 'previous') {
      final next = action == 'next';
      if (next ? !player.hasNext : !player.hasPrevious) {
        return next ? 'Không còn bài tiếp theo.' : 'Đây là đầu danh sách.';
      }
      if (next) {
        await player.seekToNext();
      } else {
        await player.seekToPrevious();
      }
      _play();
    } else {
      final files = await visibleTracks();
      if (files.isEmpty) {
        if (folderName != null) return 'Thư mục đã chọn chưa có bài để phát.';
        return 'Bạn vào Trang chủ → Nhạc → Chọn tệp nhạc để thêm bài nhé.';
      }
      if (action == 'all') {
        await player.setShuffleModeEnabled(false);
        await _start(files, 0);
      } else if (action == 'random') {
        final candidates = files.where((f) => f.id != activePath).toList();
        final first = candidates.isEmpty
            ? files.first
            : candidates[_random.nextInt(candidates.length)];
        await _start(files, files.indexOf(first), shuffle: true);
      } else if (action == 'title') {
        var query = normalizeMusicText(title);
        final names = files.map((f) => normalizeMusicText(f.title)).toList();
        // "Phát bài hát Mưa xuân" là bài Mưa xuân, trừ khi tên bài có chữ "hát".
        final plain = query.replaceFirst(RegExp('^hat '), '');
        if (!names.any((name) => name.contains(query))) query = plain;
        final exact = names.contains(query);
        final matches = names.indexed
            .where(
              (entry) => exact ? entry.$2 == query : entry.$2.contains(query),
            )
            .take(2)
            .toList();
        if (matches.length > 1) {
          return 'Có nhiều bài khớp “$title”. Bạn cho Z tên bài đầy đủ nhé.';
        }
        if (matches.isEmpty) {
          return 'Z chưa tìm thấy bài “$title” trong Nhạc trên máy.';
        }
        await _start(files, matches.single.$1);
      } else {
        await _start(files, 0);
      }
    }
    final name = activeTitle ?? '';
    return action == 'random'
        ? 'Đã bật phát ngẫu nhiên. Đang phát $name.'
        : 'Đang phát $name.';
  });
}

String normalizeMusicText(String input) {
  var value = input.trim().toLowerCase();
  const groups = {
    'a': 'àáảãạăằắẳẵặâầấẩẫậ',
    'e': 'èéẻẽẹêềếểễệ',
    'i': 'ìíỉĩị',
    'o': 'òóỏõọôồốổỗộơờớởỡợ',
    'u': 'ùúủũụưừứửữự',
    'y': 'ỳýỷỹỵ',
    'd': 'đ',
  };
  groups.forEach((letter, accents) {
    value = value.replaceAll(RegExp('[$accents]'), letter);
  });
  return value.replaceAll(RegExp(r'\s+'), ' ');
}

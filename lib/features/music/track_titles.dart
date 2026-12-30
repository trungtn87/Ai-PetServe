import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../remote_desktop/file_transfers.dart';
import 'local_music.dart';

/// Tên gốc của các bài mà Z Desk bản cũ tải về với tên vỡ chữ.
///
/// Chữ đã mất thì không đoán lại được từ tên tệp, nên Z lấy link YouTube đã lưu
/// trong lượt tải rồi hỏi YouTube tên bài, mỗi bài một lần. Chỉ tên hiển thị
/// trong Z đổi. Tệp nhạc và tên tệp giữ nguyên.
class TrackTitles {
  TrackTitles({
    Future<Iterable<Transfer>> Function()? downloads,
    Future<File> Function()? file,
    http.Client? client,
  }) : _downloads = downloads ?? _deskDownloads,
       _file = file ?? _deviceFile,
       _client = client ?? http.Client();

  static final instance = TrackTitles();
  static const _prefix = 'YT - ';

  final Future<Iterable<Transfer>> Function() _downloads;
  final Future<File> Function() _file;
  final http.Client _client;

  /// Link YouTube → tên gốc.
  Map<String, String>? _known;

  /// Link YouTube đã trả lời là không cho xem tên. Mở lại app mới hỏi lại.
  final _refused = <String>{};
  Future<bool>? _refreshing;

  static Future<Iterable<Transfer>> _deskDownloads() async {
    await DeskTransfers.instance.ready();
    return DeskTransfers.instance.items.values;
  }

  static Future<File> _deviceFile() async => File(
    p.join((await getApplicationSupportDirectory()).path, 'music-titles.json'),
  );

  /// Bài tải từ YouTube mà tên có thể đã mất chữ. Lỗi cũ làm mất mọi chữ có dấu,
  /// nên tên còn chữ có dấu đọc được là tên lành.
  static bool suspect(String name) =>
      name.startsWith(_prefix) &&
      (name.contains('\uFFFD') || !name.contains(RegExp(r'[^\x00-\x7F]')));

  static String _letters(String text) =>
      text.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');

  /// Tên không có dấu có thể vốn là tiếng Anh. Chỉ thay khi tên gốc đúng là tên
  /// này cộng thêm những chữ đã mất.
  static bool _restores(String real, String name) {
    if (name.contains('\uFFFD')) return true;
    final kept = _letters(p.basenameWithoutExtension(name).substring(5));
    return kept.isNotEmpty &&
        real.contains(RegExp(r'[^\x00-\x7F]')) &&
        _letters(real).startsWith(kept);
  }

  Future<Map<String, String>> _load() async {
    final known = _known;
    if (known != null) return known;
    final file = await _file();
    var stored = <String, String>{};
    if (await file.exists()) {
      try {
        stored = Map<String, String>.from(
          jsonDecode(await file.readAsString()) as Map,
        );
      } on Object {
        // Tệp ghi dở: hỏi lại từ đầu.
      }
    }
    return _known ??= stored;
  }

  /// Link YouTube của từng bài cần sửa tên, theo mã bài.
  Future<Map<String, String>> _links(Iterable<MusicTrack> tracks) async {
    final jobs = [
      for (final job in await _downloads())
        if (job['kind'] == 'music' && job['url'] is String) job,
    ];
    final links = <String, String>{};
    for (final track in tracks) {
      final exact = jobs.where((job) => job['target'] == track.id);
      // Thư mục Owner tự chọn dùng mã khác, nên so theo tên tệp.
      final same = exact.isNotEmpty
          ? exact
          : jobs.where((job) => job['name'] == track.name);
      final urls = {for (final job in same) job['url'] as String};
      if (urls.length == 1) links[track.id] = urls.single;
    }
    return links;
  }

  /// Gắn các tên đã biết, không dùng mạng.
  Future<List<MusicTrack>> apply(List<MusicTrack> tracks) async {
    final broken = tracks.where((t) => suspect(t.name));
    if (broken.isEmpty) return tracks;
    try {
      final known = await _load();
      if (known.isEmpty) return tracks;
      final links = await _links(broken);
      return [
        for (final track in tracks)
          switch (known[links[track.id]]) {
            final String real when _restores(real, track.name) =>
              track.withTitle('$_prefix$real'),
            _ => track,
          },
      ];
    } on Object {
      return tracks; // Tên đẹp không được làm hỏng danh sách nhạc.
    }
  }

  /// Hỏi YouTube tên gốc của các bài chưa biết. Trả về true khi có tên mới.
  Future<bool> refresh(List<MusicTrack> tracks) =>
      _refreshing ??= _refresh(tracks).whenComplete(() => _refreshing = null);

  Future<bool> _refresh(List<MusicTrack> tracks) async {
    var changed = false;
    try {
      final broken = tracks.where((t) => suspect(t.name));
      if (broken.isEmpty) return false;
      final known = await _load();
      final urls = (await _links(broken)).values.toSet()
        ..removeWhere(
          (url) => known.containsKey(url) || _refused.contains(url),
        );
      for (final url in urls) {
        final title = await _ask(url);
        if (title == null) {
          _refused.add(url);
          continue;
        }
        known[url] = title;
        changed = true;
      }
    } on Object {
      // Mất mạng: giữ tên cũ, lần mở sau hỏi tiếp.
    }
    if (changed) await _save();
    return changed;
  }

  Future<String?> _ask(String url) async {
    final response = await _client
        .get(
          Uri.https('www.youtube.com', '/oembed', {
            'format': 'json',
            'url': url,
          }),
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode == 429 || response.statusCode >= 500) {
      throw http.ClientException('YouTube đang bận');
    }
    if (response.statusCode != 200) return null;
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final title = body is Map ? body['title'] : null;
    if (title is! String) return null;
    final clean = title.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean.isEmpty ? null : clean;
  }

  Future<void> _save() async {
    try {
      final file = await _file();
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(_known), flush: true);
      await tmp.rename(file.path);
    } on FileSystemException {
      // Lần mở app sau sẽ hỏi lại.
    }
  }
}

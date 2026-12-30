import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;

import 'local_music.dart';
import 'music_card.dart';

class LocalMusicScreen extends StatefulWidget {
  const LocalMusicScreen({super.key});

  @override
  State<LocalMusicScreen> createState() => _LocalMusicScreenState();
}

class _LocalMusicScreenState extends State<LocalMusicScreen> {
  final _music = LocalMusic.instance;
  AudioPlayer get _player => _music.player;
  final _tracks = <MusicTrack>[];
  Directory? _library;
  bool _busy = true;
  bool _loadingTrack = false;
  String? _libraryError;
  late final StreamSubscription<PlayerException> _errors;
  late final StreamSubscription<void> _libraryChanges;

  @override
  void initState() {
    super.initState();
    _libraryChanges = _music.libraryChanges.stream.listen((_) {
      if (mounted && !_busy) unawaited(_loadLibrary());
    });
    _errors = _player.errorStream.listen(
      (_) => _message('Tệp này không phát được. Hãy chọn bài khác.'),
    );
    _loadLibrary();
  }

  Future<void> _loadLibrary() async {
    setState(() {
      _busy = true;
      _libraryError = null;
    });
    try {
      final library = await LocalMusic.library();
      final files = await _music.visibleTracks();
      if (!mounted) return;
      _library = library;
      _tracks
        ..clear()
        ..addAll(files);
      unawaited(_restoreTitles(files));
    } catch (_) {
      _tracks.clear();
      _libraryError =
          'Chưa đọc được nhạc. Hãy chọn lại thư mục hoặc mở thư viện Z.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Bài tải bằng Z Desk bản cũ bị vỡ tên: hỏi tên gốc rồi hiện lại danh sách.
  Future<void> _restoreTitles(List<MusicTrack> files) async {
    if (await _music.titles.refresh(files) && mounted && !_busy) {
      await _loadLibrary();
    }
  }

  Future<void> _source(bool pick) async {
    setState(() => _busy = true);
    try {
      await _music.changeSource(pick: pick);
    } catch (_) {
      _message('Chưa mở được thư mục. Hãy thử lại.');
    } finally {
      if (mounted) await _loadLibrary();
    }
  }

  Future<void> _remove(MusicTrack track) async {
    final folder = track.uri.scheme == 'content';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Gỡ “${track.title}”?'),
        content: Text(
          LocalMusic.isPublic(track.id)
              ? 'Tệp nhạc vẫn còn trong Music/PetServe sau khi gỡ khỏi thư viện Z.'
              : folder
              ? 'Bài sẽ được ẩn khỏi danh sách của thư mục này trong Z. Tệp gốc vẫn ở trên máy.'
              : 'Bản nhạc lưu trong thư viện Z sẽ bị xóa. Tệp bạn đã chọn để nhập vẫn ở vị trí ban đầu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Gỡ bài'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _music.remove(track);
    } catch (_) {
      _message('Chưa gỡ được bài. Hãy thử lại.');
    } finally {
      if (mounted) await _loadLibrary();
    }
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _import() async {
    final library = _library;
    if (_busy || library == null) return;
    setState(() => _busy = true);
    Directory? staging;
    var failed = 0;
    final imported = <File>[];
    try {
      final selected = await openFiles(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Âm thanh',
            mimeTypes: ['audio/*'],
            uniformTypeIdentifiers: ['public.audio'],
          ),
        ],
      );
      if (selected.isEmpty || !mounted) return;
      staging = await library.createTemp('import-');
      for (final input in selected) {
        try {
          final name = p.basename(input.name);
          if (name.isEmpty || name == '.' || name == '..') {
            failed++;
            continue;
          }
          final stem = p.basenameWithoutExtension(name);
          final extension = p.extension(name);
          var destination = File(p.join(library.path, name));
          var suffix = 2;
          while (await destination.exists()) {
            destination = File(
              p.join(library.path, '$stem (${suffix++})$extension'),
            );
          }
          final pending = File(p.join(staging.path, 'pending'));
          await input.saveTo(pending.path);
          final file = await pending.rename(destination.path);
          _tracks.add(MusicTrack.file(file));
          imported.add(file);
        } catch (_) {
          failed++;
        }
      }
      _tracks.sort(MusicTrack.compareByName);
      await _music.includeImported(imported);
      if (failed > 0) {
        _message(
          'Không thêm được $failed tệp. Hãy kiểm tra tệp và dung lượng máy.',
        );
      }
    } catch (_) {
      _message('Chưa mở được tệp. Hãy thử chọn lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
      if (staging != null) {
        try {
          await staging.delete(recursive: true);
        } on FileSystemException {
          /* A later import uses a fresh directory. */
        }
      }
    }
  }

  Future<void> _select(MusicTrack track) async {
    if (_loadingTrack) return;
    setState(() => _loadingTrack = true);
    try {
      await _music.select(track, List.of(_tracks));
    } catch (_) {
      _message('Không mở được bài này. Hãy chọn tệp âm thanh khác.');
    } finally {
      if (mounted) setState(() => _loadingTrack = false);
    }
  }

  Future<void> _command(String action) async {
    try {
      final message = await _music.execute(action);
      if (action == 'random' || action == 'linear') _message(message);
    } catch (_) {
      _message('Chưa điều khiển được nhạc. Hãy thử lại.');
    }
  }

  @override
  void dispose() {
    unawaited(_errors.cancel());
    unawaited(_libraryChanges.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SequenceState>(
      stream: _player.sequenceStateStream,
      builder: (context, _) {
        final active = _music.activePath;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Nhạc trên máy'),
            actions: [
              if (_tracks.isNotEmpty)
                StreamBuilder<bool>(
                  stream: _player.shuffleModeEnabledStream,
                  builder: (context, _) => IconButton(
                    tooltip: _player.shuffleModeEnabled
                        ? 'Tắt phát ngẫu nhiên'
                        : 'Phát ngẫu nhiên',
                    isSelected: _player.shuffleModeEnabled,
                    selectedIcon: Icon(
                      Icons.shuffle_on,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    icon: const Icon(Icons.shuffle),
                    onPressed: _loadingTrack
                        ? null
                        : () => _command(
                            _player.shuffleModeEnabled ? 'linear' : 'random',
                          ),
                  ),
                ),

              if (_tracks.isNotEmpty && _music.folderName == null)
                IconButton(
                  tooltip: 'Thêm nhạc',
                  onPressed: _busy ? null : _import,
                  icon: const Icon(Icons.playlist_add),
                ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                if (Platform.isAndroid)
                  ListTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(
                      _music.folderName ?? 'Thư viện Z',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: PopupMenuButton<bool>(
                      enabled: !_busy,
                      tooltip: 'Chọn nguồn nhạc',
                      onSelected: _source,
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: true,
                          child: Text('Chọn thư mục…'),
                        ),
                        PopupMenuItem(
                          value: false,
                          child: Text('Mở thư viện Z'),
                        ),
                      ],
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Chọn thư mục ▾'),
                      ),
                    ),
                  ),
                if (Platform.isAndroid)
                  MusicCardBanner(playing: _player.playingStream),
                if (_tracks.isNotEmpty && _music.folderName != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _busy ? null : () => _command('all'),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Phát tất cả'),
                    ),
                  ),
                if (_busy) const LinearProgressIndicator(),
                Expanded(
                  child: _tracks.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _libraryError ??
                                      (_music.folderName == null
                                          ? 'Thư viện nhạc của bạn'
                                          : 'Thư mục chưa có bài để phát'),
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _music.folderName == null
                                      ? 'Chọn tệp âm thanh để lưu và nghe ngoại tuyến.'
                                      : 'Chọn thư mục khác hoặc thêm tệp âm thanh vào thư mục này.',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 20),
                                FilledButton(
                                  onPressed: _busy
                                      ? null
                                      : _libraryError != null
                                      ? _loadLibrary
                                      : _music.folderName == null
                                      ? _import
                                      : () => _source(true),
                                  child: Text(
                                    _libraryError != null
                                        ? 'Thử lại'
                                        : _music.folderName == null
                                        ? 'Chọn tệp nhạc'
                                        : 'Chọn thư mục khác',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _tracks.length,
                          itemBuilder: (context, i) {
                            final file = _tracks[i];
                            final selected = file.id == active;
                            return ListTile(
                              selected: selected,
                              leading: selected
                                  ? const Icon(Icons.graphic_eq)
                                  : Text('${i + 1}'),
                              title: Text(
                                file.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                p
                                    .extension(file.name)
                                    .replaceFirst('.', '')
                                    .toUpperCase(),
                              ),
                              trailing: IconButton(
                                tooltip: 'Gỡ khỏi danh sách',
                                onPressed: _busy || _loadingTrack
                                    ? null
                                    : () => _remove(file),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                              onTap: _busy || _loadingTrack
                                  ? null
                                  : () => _select(file),
                            );
                          },
                        ),
                ),
                if (active != null) _controls(),
              ],
            ),
          ),
        );
      },
    );
  }

  String _time(Duration value) =>
      '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  Widget _controls() => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          Text(
            _music.activeTitle ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          StreamBuilder<Duration>(
            stream: _player.positionStream,
            builder: (context, snapshot) {
              final length = _player.duration ?? Duration.zero;
              final position = snapshot.data ?? Duration.zero;
              return Row(
                children: [
                  Text(_time(position)),
                  Expanded(
                    child: Slider(
                      value: position.inMilliseconds
                          .clamp(0, length.inMilliseconds)
                          .toDouble(),
                      max: length.inMilliseconds > 0
                          ? length.inMilliseconds.toDouble()
                          : 1,
                      onChanged: length == Duration.zero || _loadingTrack
                          ? null
                          : (v) =>
                                _player.seek(Duration(milliseconds: v.round())),
                    ),
                  ),
                  Text(_time(length)),
                ],
              );
            },
          ),
          StreamBuilder<PlayerState>(
            stream: _player.playerStateStream,
            builder: (context, _) {
              final playing =
                  _player.playing &&
                  _player.processingState != ProcessingState.completed;
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Bài trước',
                    icon: const Icon(Icons.skip_previous),
                    onPressed: !_loadingTrack && _player.hasPrevious
                        ? () => _command('previous')
                        : null,
                  ),
                  IconButton.filled(
                    tooltip: playing ? 'Tạm dừng' : 'Phát',
                    icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                    onPressed: _loadingTrack
                        ? null
                        : playing
                        ? () => _command('pause')
                        : () => _command('play'),
                  ),
                  IconButton(
                    tooltip: 'Bài sau',
                    icon: const Icon(Icons.skip_next),
                    onPressed: !_loadingTrack && _player.hasNext
                        ? () => _command('next')
                        : null,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;

import 'local_music.dart';

class LocalMusicScreen extends StatefulWidget {
  const LocalMusicScreen({super.key});

  @override
  State<LocalMusicScreen> createState() => _LocalMusicScreenState();
}

class _LocalMusicScreenState extends State<LocalMusicScreen> {
  final _music = LocalMusic.instance;
  AudioPlayer get _player => _music.player;
  final _tracks = <File>[];
  Directory? _library;
  bool _busy = true;
  bool _loadingTrack = false;
  String? _libraryError;
  late final StreamSubscription<PlayerException> _errors;
  late final StreamSubscription<void> _libraryChanges;

  @override
  void initState() {
    super.initState();
    _libraryChanges=_music.libraryChanges.stream.listen((_) {if(mounted && !_busy) unawaited(_loadLibrary());});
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
      final files = await LocalMusic.tracks();
      if (!mounted) return;
      _library = library;
      _tracks
        ..clear()
        ..addAll(files);
    } catch (_) {
      _libraryError = 'Chưa mở được thư viện nhạc.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _title(File file) => p.basenameWithoutExtension(file.path);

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
          _tracks.add(file);
          imported.add(file);
        } catch (_) {
          failed++;
        }
      }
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

  Future<void> _select(File track) async {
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

              if (_tracks.isNotEmpty)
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
                                  _libraryError ?? 'Thư viện nhạc của bạn',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Chọn tệp âm thanh để lưu và nghe ngoại tuyến.',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 20),
                                FilledButton(
                                  onPressed: _busy
                                      ? null
                                      : _libraryError != null
                                      ? _loadLibrary
                                      : _import,
                                  child: Text(
                                    _libraryError != null
                                        ? 'Thử lại'
                                        : 'Chọn tệp nhạc',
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
                            final selected = file.path == active;
                            return ListTile(
                              selected: selected,
                              leading: selected
                                  ? const Icon(Icons.graphic_eq)
                                  : Text('${i + 1}'),
                              title: Text(
                                _title(file),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                p
                                    .extension(file.path)
                                    .replaceFirst('.', '')
                                    .toUpperCase(),
                              ),
                              onTap: _loadingTrack ? null : () => _select(file),
                            );
                          },
                        ),
                ),
                if (active != null) _controls(active),
              ],
            ),
          ),
        );
      },
    );
  }

  String _time(Duration value) =>
      '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  Widget _controls(String path) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          Text(
            _title(File(path)),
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

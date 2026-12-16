import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Tình trạng thẻ nhạc (thông báo của trình phát) ngoài màn hình và màn hình khóa.
class MusicCardStatus {
  const MusicCardStatus({
    required this.appAllowed,
    required this.channelAllowed,
    required this.lockHidden,
    required this.shown,
    this.serviceRunning = true,
    this.serviceForeground = true,
  });

  factory MusicCardStatus.fromMap(Map<Object?, Object?> map) => MusicCardStatus(
    appAllowed: map['appAllowed'] != false,
    channelAllowed: map['channelAllowed'] != false,
    lockHidden: map['lockHidden'] == true,
    shown: map['shown'] != false,
    serviceRunning: map['serviceRunning'] != false,
    serviceForeground: map['serviceForeground'] != false,
  );

  final bool appAllowed;
  final bool channelAllowed;
  final bool lockHidden;
  final bool shown;

  /// Trình phát nền (audio_service) đang chạy.
  final bool serviceRunning;

  /// Trình phát nền đã báo Android là đang phát (chạy ở tiền cảnh).
  final bool serviceForeground;

  /// Lỗi nằm ở cài đặt thông báo, nên nút mở cài đặt giúp được.
  bool get fixInSettings => !appAllowed || !channelAllowed || (shown && lockHidden);

  /// Câu giải thích cho Owner, hoặc null khi thẻ nhạc đang hiện bình thường.
  String? get problem {
    if (!appAllowed) {
      return 'Thông báo của PetServe đang tắt, nên thẻ nhạc không hiện ngoài '
          'màn hình và trên màn hình khóa.';
    }
    if (!channelAllowed) {
      return 'Mục thông báo "Nhạc trên máy" của PetServe đang tắt, nên thẻ '
          'nhạc không hiện.';
    }
    if (!shown) {
      // Thông báo đã bật mà thẻ vẫn không hiện: lỗi nằm trong app, không phải ở
      // cài đặt. Mã ngắn giúp Owner báo lại đúng bước bị hỏng.
      if (!serviceRunning) {
        return 'Nhạc đang phát nhưng trình phát nền của PetServe chưa chạy, nên '
            'Android chưa có thẻ nhạc. Bạn đóng hẳn PetServe, mở lại rồi phát thử. '
            'Nếu vẫn thấy dòng này, bạn chụp màn hình gửi Z (mã AS1).';
      }
      if (!serviceForeground) {
        return 'Nhạc đang phát nhưng trình phát nền chưa nhận lệnh phát, nên '
            'Android chưa có thẻ nhạc. Bạn chụp màn hình gửi Z (mã AS2).';
      }
      return 'Trình phát nền đang chạy nhưng Android chưa hiện thẻ nhạc. Bạn '
          'chụp màn hình gửi Z (mã AS3).';
    }
    if (lockHidden) {
      return 'Mục "Nhạc trên máy" đang ẩn trên màn hình khóa. Bạn chọn hiện '
          'trên màn hình khóa trong cài đặt thông báo.';
    }
    return null;
  }
}

abstract class MusicCardPlatform {
  const MusicCardPlatform();
  Future<MusicCardStatus?> status();
  Future<void> openSettings();
}

class AndroidMusicCard extends MusicCardPlatform {
  const AndroidMusicCard();
  static const _channel = MethodChannel('petserve/music-card');

  @override
  Future<MusicCardStatus?> status() async {
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>('status');
      return map == null ? null : MusicCardStatus.fromMap(map);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> openSettings() async {
    try {
      await _channel.invokeMethod<void>('openSettings');
    } on MissingPluginException {
      // Không phải Android.
    } on PlatformException {
      // Máy không mở được trang cài đặt.
    }
  }
}

/// Báo khi nhạc đang phát mà thẻ nhạc không hiện, kèm nút mở cài đặt thông báo.
class MusicCardBanner extends StatefulWidget {
  const MusicCardBanner({
    super.key,
    required this.playing,
    this.platform = const AndroidMusicCard(),
    this.settle = const Duration(seconds: 2),
  });

  final Stream<bool> playing;
  final MusicCardPlatform platform;

  /// Chờ Android kịp hiện thẻ sau khi bắt đầu phát.
  final Duration settle;

  @override
  State<MusicCardBanner> createState() => _MusicCardBannerState();
}

class _MusicCardBannerState extends State<MusicCardBanner>
    with WidgetsBindingObserver {
  StreamSubscription<bool>? _sub;
  Timer? _timer;
  bool _playing = false;
  MusicCardStatus? _status;
  String? get _problem => _status?.problem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = widget.playing.listen((playing) {
      _playing = playing;
      _timer?.cancel();
      if (!playing) {
        if (_status != null && mounted) setState(() => _status = null);
        return;
      }
      _timer = Timer(widget.settle, _check);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Quay lại từ trang cài đặt: kiểm tra lại.
    if (state == AppLifecycleState.resumed && _playing) unawaited(_check());
  }

  Future<void> _check() async {
    final status = await widget.platform.status();
    if (!mounted || !_playing) return;
    setState(() => _status = status);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    unawaited(_sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    if (problem == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: const Key('music-card-banner'),
      color: scheme.tertiaryContainer,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(problem, style: TextStyle(color: scheme.onTertiaryContainer)),
            if (_status!.fixInSettings)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => unawaited(widget.platform.openSettings()),
                  child: const Text('Mở cài đặt thông báo'),
                ),
              )
            else
              const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

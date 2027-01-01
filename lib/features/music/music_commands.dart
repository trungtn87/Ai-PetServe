import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import '../ai_brain/models/ai_response.dart';
import 'local_music.dart';
import 'youtube_link.dart';
import '../remote_desktop/file_transfers.dart';

const _musicPort = 'petserve.local_music';
ReceivePort? _musicReceivePort;

void unregisterMusicCommands() {
  IsolateNameServer.removePortNameMapping(_musicPort);
  _musicReceivePort?.close();
  _musicReceivePort = null;
}

/// Trình phát nằm ở app chính. App chính bị Android dọn mà nút Z nổi còn sống thì
/// cổng cũ vẫn đăng ký nhưng không ai nghe. Cổng còn sống trả lời "status" ngay cả
/// khi đang bận phát hay tải.
Future<bool> _answers(SendPort target) async {
  final reply = ReceivePort();
  try {
    target.send(['status', '', reply.sendPort]);
    await reply.first.timeout(const Duration(seconds: 2));
    return true;
  } on TimeoutException {
    return false;
  } finally {
    reply.close();
  }
}

/// The floating Z runs in a separate engine. Both chats address the same player.
void registerMusicCommands() {
  unregisterMusicCommands();
  final port = ReceivePort();
  _musicReceivePort = port;
  IsolateNameServer.registerPortWithName(port.sendPort, _musicPort);
  port.listen((dynamic request) async {
    final parts = request as List;
    final action = parts[0] as String;
    final title = parts[1] as String;
    final reply = parts[2] as SendPort;
    try {
      if (action == 'status') {
        reply.send(LocalMusic.instance.playbackStatus);
        return;
      }
      reply.send(
        action == 'download'
            ? await DeskTransfers.instance.music(title)
            : await LocalMusic.instance.execute(action, title),
      );
    } catch (_) {
      reply.send('Z chưa phát được nhạc. Bạn thử lại trong Nhạc trên máy nhé.');
    }
  });
}

(String, String)? parseMusicCommand(String text, {bool preserveTitle = false}) {
  final ask = readYoutube(text);
  if (ask != null && ask.clear) return ('download', ask.link);
  final url = RegExp(r'https://\S+', caseSensitive: false).firstMatch(text);
  if (url != null &&
      text.substring(url.end).trim().isEmpty &&
      RegExp(
        r'^(?:z(?: oi)?[, ]+)?tai (?:bai(?: nay)?|nhac)(?: youtube)?\s*[:\-]?\s*$',
      ).hasMatch(normalizeMusicText(text.substring(0, url.start)))) {
    return ('download', url.group(0)!);
  }
  final query = normalizeMusicText(text)
      .replaceFirst(RegExp(r'^z(?: oi)?[, ]+'), '')
      .replaceFirst(RegExp(r'[.!?]+$'), '')
      .trim();
  const commands = {
    'phat nhac': 'play',
    'mo nhac': 'play',
    'bat nhac': 'play',
    'tat nhac': 'stop',
    'ngung phat nhac': 'stop',
    'nghe tiep': 'play',
    'phat tiep': 'play',
    'tam dung': 'pause',
    'tam dung nhac': 'pause',
    'dung nhac': 'stop',
    'phat tiep nhac': 'play',
    'tiep tuc nhac': 'play',
    'tiep tuc phat nhac': 'play',
    'nghe tiep nhac': 'play',
    'dung phat nhac': 'stop',
    'dung han nhac': 'stop',
    'chuyen bai sau': 'next',
    'chuyen bai truoc': 'previous',
    'tam dung phat nhac': 'pause',
    'bai sau': 'next',
    'bai tiep theo': 'next',
    'chuyen bai': 'next',
    'bai truoc': 'previous',
    'phat ngau nhien': 'random',
    'bat phat ngau nhien': 'random',
    'mo nhac random': 'random',
    'phat nhac random': 'random',
    'mo nhac ngau nhien': 'random',
    'phat nhac ngau nhien': 'random',
    'tat phat ngau nhien': 'linear',
    'tat ngau nhien': 'linear',
    'tat random': 'linear',
    'bat nhac len': 'play',
    'mo nhac len': 'play',
    'nghe nhac': 'play',
    'mo nhac tiep': 'play',
    'bat nhac tiep': 'play',
    'tiep tuc phat': 'play',
    'ngung nhac': 'stop',
    'dung nhac lai': 'stop',
    'tam dung nhac lai': 'pause',
    'ngung phat': 'stop',
    'dung phat': 'stop',
    'tat bai nay': 'stop',
    'tam ngung nhac': 'pause',
    'bai tiep': 'next',
    'bai ke': 'next',
    'bai ke tiep': 'next',
    'bai khac': 'next',
    'doi bai': 'next',
    'doi bai khac': 'next',
    'qua bai': 'next',
    'qua bai khac': 'next',
    'sang bai khac': 'next',
    'next bai': 'next',
    'chuyen bai khac': 'next',
    'chuyen bai tiep theo': 'next',
    'quay lai bai truoc': 'previous',
    'lui bai': 'previous',
    'tron bai': 'random',
    'phat tron bai': 'random',
    'xao bai': 'random',
    'nghe ngau nhien': 'random',
    'dang phat bai gi': 'now',
    'dang mo bai gi': 'now',
    'bai nay la bai gi': 'now',
    'bai gi dang phat': 'now',
  };
  final action = commands[query];
  if (action != null) return (action, '');
  final title = RegExp(r'^(?:mo|phat|bat|nghe) bai (.+)$')
      .firstMatch(query)
      ?.group(1);
  if (title == null) return null;
  if (!preserveTitle) return ('title', title);
  // Match the folded prefix but send the user's original track name.
  final raw = text.trim().replaceFirst(RegExp(r'[.!?]+$'), '').trim();
  final tokens = RegExp(r'\S+').allMatches(raw).toList();
  final count = title.split(' ').length;
  if (tokens.length < count) return null;
  return ('title', raw.substring(tokens[tokens.length - count].start));
}

Future<String?> musicPlaybackContext() async {
  final port = IsolateNameServer.lookupPortByName(_musicPort);
  if (port == null) return null;
  final reply = ReceivePort();
  try {
    port.send(['status', '', reply.sendPort]);
    return await reply.first.timeout(const Duration(milliseconds: 500)) as String;
  } on TimeoutException {
    return null;
  } finally {
    reply.close();
  }
}

Future<AiResponse?> replyToMusic(String text) async {
  final command = parseMusicCommand(text);
  if (command == null) return null;
  return dispatchMusicCommand(command.$1, command.$2);
}

Future<AiResponse> dispatchMusicCommand(String action, String value) async {
  Future<AiResponse> alone() async => action == 'download'
      ? AiResponse(
          text: await DeskTransfers.instance.music(value),
          modelUsed: 'Z',
        )
      : const AiResponse(
          text: 'Bạn mở Petserve trên điện thoại để Z điều khiển nhạc nhé.',
          errorCode: 'NO_PLAYER',
          isError: true,
        );
  final target = IsolateNameServer.lookupPortByName(_musicPort);
  if (target == null) return alone();
  final reply = ReceivePort();
  try {
    final answer = reply.first;
    target.send([action, value, reply.sendPort]);
    var result = await answer.timeout(
      const Duration(seconds: 2),
      onTimeout: () => null,
    );
    if (result == null) {
      // Chưa thấy trả lời: cổng đã chết thì lệnh chưa chạy, nên làm lại được.
      if (!await _answers(target)) {
        final latest = IsolateNameServer.lookupPortByName(_musicPort);
        if (latest != null && latest != target) {
          return await dispatchMusicCommand(action, value);
        }
        IsolateNameServer.removePortNameMapping(_musicPort);
        return await alone();
      }
      result = await answer.timeout(const Duration(seconds: 10));
    }
    return AiResponse(text: result as String, modelUsed: 'Z');
  } on TimeoutException {
    return AiResponse(
      text: action == 'download'
          ? 'Z đã chuyển link nhưng chưa thấy phản hồi. Bạn xem ở Máy tính, mục Chuyển tệp nhé.'
          : 'Trình phát chưa phản hồi. Bạn kiểm tra mục Nhạc trên máy nhé.',
      isError: true,
    );
  } finally {
    reply.close();
  }
}

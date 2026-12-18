import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class VoiceInput {
  static const channel = MethodChannel('petserve/voice');
  static const languages = {
    'việt': 'vi-VN',
    'anh': 'en-US',
    'nhật': 'ja-JP',
    'hàn': 'ko-KR',
    'trung': 'zh-CN',
    'pháp': 'fr-FR',
    'đức': 'de-DE',
    'tây ban nha': 'es-ES',
  };

  static Future<String> language() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getString('voice.language') ?? 'vi-VN';
  }

  static Future<String> microphoneLanguage({required bool interpreting}) async {
    if (!interpreting) return 'vi-VN';
    final selected = await language();
    return languages.containsValue(selected) ? selected : 'vi-VN';
  }

  static Future<void> release(String method) async {
    try {
      await channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // Closing a desktop chat or a detached overlay has no Android audio owner.
    } on PlatformException {
      /* Engine already detached. */
    }
  }

  static TextEditingValue insert(TextEditingValue draft, String transcript) {
    final range = draft.selection.isValid
        ? draft.selection
        : TextSelection.collapsed(offset: draft.text.length);
    final start = range.start, end = range.end;
    final left = draft.text.substring(0, start),
        right = draft.text.substring(end);
    final prefix = left.isNotEmpty && !RegExp(r'[\s(\[{]$').hasMatch(left)
        ? ' '
        : '';
    final suffix =
        right.isNotEmpty && !RegExp(r'^[\s.,;:!?\])}]').hasMatch(right)
        ? ' '
        : '';
    final inserted = '$prefix${transcript.trim()}';
    return TextEditingValue(
      text: '$left$inserted$suffix$right',
      selection: TextSelection.collapsed(offset: left.length + inserted.length),
    );
  }
}

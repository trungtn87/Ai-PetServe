/// Bỏ dấu tiếng Việt và đưa về chữ thường, để tìm "lich hen" ra "Lịch hẹn".
String foldVietnamese(String input) {
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_map[char] ?? char);
  }
  return buffer.toString();
}

final Map<String, String> _map = () {
  const groups = <String, String>{
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  final map = <String, String>{};
  groups.forEach((base, chars) {
    for (final rune in chars.runes) {
      map[String.fromCharCode(rune)] = base;
    }
  });
  // Dấu tổ hợp rời (khi bàn phím gõ kiểu NFD).
  for (final mark in ['̀', '́', '̃', '̉', '̣', '̂', '̆', '̛']) {
    map[mark] = '';
  }
  return map;
}();

/// Ghép dấu rời (kiểu NFD) thành chữ liền, để "nhớ" gõ hay dán kiểu nào cũng
/// là một chữ.
String composeVietnamese(String input) {
  if (!input.contains(_marks)) return input;
  final out = <String>[];
  for (final rune in input.runes) {
    final char = String.fromCharCode(rune);
    final joined = out.isEmpty ? null : _joined['${out.last}$char'];
    if (joined == null) {
      out.add(char);
    } else {
      out.last = joined;
    }
  }
  return out.join();
}

final _marks = RegExp('[\u0300-\u036f]');

/// Mỗi chữ có dấu, viết theo chữ gốc và dấu cuối cùng được thêm vào.
final Map<String, String> _joined = () {
  const marks = ['\u0300', '\u0301', '\u0303', '\u0309', '\u0323'];
  const tones = {
    'a': 'àáãảạ', 'ă': 'ằắẵẳặ', 'â': 'ầấẫẩậ',
    'e': 'èéẽẻẹ', 'ê': 'ềếễểệ', 'i': 'ìíĩỉị',
    'o': 'òóõỏọ', 'ô': 'ồốỗổộ', 'ơ': 'ờớỡởợ',
    'u': 'ùúũủụ', 'ư': 'ừứữửự', 'y': 'ỳýỹỷỵ',
  };
  final map = <String, String>{
    'a\u0306': 'ă', 'a\u0302': 'â', 'e\u0302': 'ê',
    'o\u0302': 'ô', 'o\u031b': 'ơ', 'u\u031b': 'ư',
    // Chuẩn Unicode xếp dấu nặng trước dấu mũ và dấu trăng.
    'ạ\u0306': 'ặ', 'ạ\u0302': 'ậ', 'ẹ\u0302': 'ệ', 'ọ\u0302': 'ộ',
  };
  tones.forEach((base, letters) {
    for (var i = 0; i < marks.length; i++) {
      map['$base${marks[i]}'] = letters[i];
    }
  });
  map.addAll({
    for (final e in map.entries) e.key.toUpperCase(): e.value.toUpperCase(),
  });
  return map;
}();

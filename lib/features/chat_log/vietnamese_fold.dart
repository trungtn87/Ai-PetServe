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

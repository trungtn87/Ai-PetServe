import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../chat_log/secret_redactor.dart';
import 'scope.dart';

// Điều Z nhớ, dùng chung với Z Desk. Bản TypeScript ở desktop/src/memory/
// phải ghép ra kết quả giống hệt.

enum MemorySide {
  desk('PC'),
  phone('điện thoại');

  const MemorySide(this.label);
  final String label;
}

enum MemoryKind {
  me('Về bạn'),
  how('Cách làm'),
  project('Dự án'),
  now('Đang làm');

  const MemoryKind(this.label);
  final String label;
}

enum MemoryState { on, off, gone }

class SharedMemoryIssue implements Exception {
  const SharedMemoryIssue(this.message);
  final String message;
  @override
  String toString() => message;
}

const maxMemoryText = 300;
const maxMemories = 300;
const maxMemoryAlt = 3;
const maxAlwaysChars = 1000;
const maxMemoryFileBytes = 512 * 1024;
const nowKeep = Duration(days: 14);
const goneTextKeep = Duration(days: 7);
const goneIdKeep = Duration(days: 180);

class MemoryItem {
  const MemoryItem({
    required this.id,
    required this.gen,
    required this.p,
    required this.d,
    required this.at,
    required this.by,
    required this.from,
    required this.kind,
    required this.text,
    this.pin = false,
    this.state = MemoryState.on,
    this.until,
    this.alt = const [],
  });

  factory MemoryItem.fromJson(Object? json) {
    const bad = SharedMemoryIssue('Bộ nhớ có mục sai dạng.');
    if (json is! Map) throw bad;
    bool count(Object? v) => v is int && v >= 0;
    final id = json['id'], text = json['text'], alt = json['alt'];
    final by = MemorySide.values.asNameMap()[json['by']];
    final from = MemorySide.values.asNameMap()[json['from']];
    final kind = MemoryKind.values.asNameMap()[json['kind']];
    final state = MemoryState.values.asNameMap()[json['state']];
    if (id is! String ||
        !RegExp(r'^[A-Za-z0-9_-]{6,40}$').hasMatch(id) ||
        !['gen', 'p', 'd', 'at'].every((k) => count(json[k])) ||
        by == null ||
        from == null ||
        kind == null ||
        state == null ||
        text is! String ||
        text.length > maxMemoryText ||
        json['pin'] is! bool ||
        json['until'] != null && !count(json['until']) ||
        alt is! List ||
        alt.length > maxMemoryAlt ||
        alt.any((a) => a is! String || a.length > maxMemoryText) ||
        text.isEmpty && state != MemoryState.gone) {
      throw bad;
    }
    return MemoryItem(
      id: id,
      gen: json['gen'] as int,
      p: json['p'] as int,
      d: json['d'] as int,
      at: json['at'] as int,
      by: by,
      from: from,
      kind: kind,
      text: text,
      pin: json['pin'] as bool,
      state: state,
      until: json['until'] as int?,
      alt: List.unmodifiable(alt.cast<String>()),
    );
  }

  final String id;

  /// Tăng 1 mỗi lần lấy lại mục đã quên.
  final int gen;

  /// Số lần sửa trên điện thoại ([p]) và trên PC ([d]). So từng số để biết
  /// hai máy có cùng sửa khi chưa kịp khớp không.
  final int p, d;
  final int at;

  /// Máy sửa lần cuối và máy ghi lần đầu.
  final MemorySide by, from;
  final MemoryKind kind;
  final String text;
  final bool pin;
  final MemoryState state;

  /// Chỉ dùng cho "Đang làm": hết hạn thì không gửi AI nữa.
  final int? until;

  /// Chữ của bản thua khi hai máy cùng sửa. Có thì hiện "Có 2 bản".
  final List<String> alt;

  String get version => '$gen.$p.$d';
  bool get live => state != MemoryState.gone;
  bool get always => pin || kind == MemoryKind.me;
  bool activeAt(int now) =>
      state == MemoryState.on && (until == null || until! > now);
  bool expiredAt(int now) => state == MemoryState.on && !activeAt(now);

  /// Cùng thứ tự khóa với TypeScript.
  Map<String, Object?> toJson() => {
    'id': id,
    'gen': gen,
    'p': p,
    'd': d,
    'at': at,
    'by': by.name,
    'from': from.name,
    'kind': kind.name,
    'text': text,
    'pin': pin,
    'state': state.name,
    'until': until,
    'alt': alt,
  };

  MemoryItem copyWith({
    int? gen,
    int? p,
    int? d,
    int? at,
    MemorySide? by,
    MemoryKind? kind,
    String? text,
    bool? pin,
    MemoryState? state,
    int? Function()? until,
    List<String>? alt,
  }) => MemoryItem(
    id: id,
    gen: gen ?? this.gen,
    p: p ?? this.p,
    d: d ?? this.d,
    at: at ?? this.at,
    by: by ?? this.by,
    from: from,
    kind: kind ?? this.kind,
    text: text ?? this.text,
    pin: pin ?? this.pin,
    state: state ?? this.state,
    until: until == null ? this.until : until(),
    alt: alt ?? this.alt,
  );
}

List<MemoryItem> parseMemoryItems(Object? json) {
  if (json is! List) throw const SharedMemoryIssue('Bộ nhớ sai dạng.');
  final items = json.map(MemoryItem.fromJson).toList();
  if ({for (final i in items) i.id}.length != items.length) {
    throw const SharedMemoryIssue('Bộ nhớ có mục trùng mã.');
  }
  return items;
}

/// Ghép hai bản của cùng một mục. Đổi chỗ hai bên vẫn ra một kết quả.
MemoryItem mergeMemory(MemoryItem a, MemoryItem b) {
  if (a.gen != b.gen) return a.gen > b.gen ? a : b;
  if (a.p == b.p && a.d == b.d) {
    if (a.text == b.text) return a.alt.length <= b.alt.length ? a : b;
    // Một bên đã xóa chữ của mục quên từ lâu.
    if (a.text.isEmpty || b.text.isEmpty) return a.text.isEmpty ? a : b;
    return _join(a, b, a.p, a.d);
  }
  if (a.p >= b.p && a.d >= b.d) return a;
  if (b.p >= a.p && b.d >= a.d) return b;
  // Hai máy cùng sửa khi chưa kịp khớp.
  final p = max(a.p, b.p), d = max(a.d, b.d);
  if (!a.live || !b.live) {
    final gone = a.live == b.live
        ? (_later(a, b) ? a : b)
        : a.live
        ? b
        : a;
    return gone.copyWith(p: p, d: d);
  }
  return _join(a, b, p, d);
}

MemoryItem _join(MemoryItem a, MemoryItem b, int p, int d) {
  final (win, lose) = _later(a, b) ? (a, b) : (b, a);
  final alt = <String>{lose.text, ...win.alt, ...lose.alt}..remove(win.text);
  return win.copyWith(p: p, d: d, alt: alt.take(maxMemoryAlt).toList());
}

bool _later(MemoryItem a, MemoryItem b) => a.at != b.at
    ? a.at > b.at
    : a.by != b.by
    ? a.by == MemorySide.phone
    : a.text.compareTo(b.text) >= 0;

bool memoryAbsent(int at, int now) =>
    at > 0 && now - at > goneIdKeep.inMilliseconds;

/// [mySync] và [theirSync]: lần gần nhất mỗi bên đọc được bản của bên kia,
/// 0 nếu chưa lần nào. `review` là mục riêng của máy này sau hơn 180 ngày vắng.
({List<MemoryItem> items, List<MemoryItem> review}) mergeMemories({
  required List<MemoryItem> mine,
  required List<MemoryItem> theirs,
  required int now,
  required int mySync,
  required int theirSync,
}) {
  final other = {for (final i in theirs) i.id: i};
  final items = <MemoryItem>[], review = <MemoryItem>[];
  final away = memoryAbsent(mySync, now);
  for (final item in mine) {
    final match = other.remove(item.id);
    if (match != null) {
      items.add(mergeMemory(item, match));
    } else if (!away) {
      items.add(item);
    } else if (item.live) {
      review.add(item);
    }
  }
  if (away || !memoryAbsent(theirSync, now)) items.addAll(other.values);
  return (items: tidyMemories(items, now), review: review);
}

/// Xóa chữ của mục đã quên quá 7 ngày, bỏ hẳn sau 180 ngày.
List<MemoryItem> tidyMemories(List<MemoryItem> items, int now) => [
  for (final i in items)
    if (i.live || now - i.at <= goneIdKeep.inMilliseconds)
      if (!i.live &&
          now - i.at > goneTextKeep.inMilliseconds &&
          (i.text.isNotEmpty || i.alt.isNotEmpty))
        i.copyWith(text: '', alt: const [])
      else
        i,
]..sort((a, b) => a.id.compareTo(b.id));

/// Dấu vân tay của cả kho: hai máy giống nhau thì không cần gửi gì thêm.
String memoryDigest(List<MemoryItem> items) {
  final lines = [for (final i in items) '${i.id}:${i.version}']..sort();
  return sha256.convert(utf8.encode(lines.join('\n'))).toString().substring(0, 32);
}

int alwaysChars(List<MemoryItem> items, int now) => items
    .where((i) => i.activeAt(now) && i.always)
    .fold(0, (n, i) => n + i.text.length + 3);

String newMemoryId() {
  final random = Random.secure();
  return base64Url.encode(List.generate(9, (_) => random.nextInt(256)));
}

String cleanMemoryText(String input) {
  final text = input.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty) {
    throw const SharedMemoryIssue('Viết điều cần nhớ trước.');
  }
  if (text.length > maxMemoryText) {
    throw const SharedMemoryIssue(
      'Mỗi điều tối đa $maxMemoryText ký tự. Tách ra thành nhiều điều ngắn.',
    );
  }
  if (SecretRedactor.redact(text) != text) {
    throw const SharedMemoryIssue(
      'Câu này có mật khẩu, mã hoặc khóa nên Z không lưu.',
    );
  }
  final reason = memoryRefusal(text);
  if (reason != null) throw SharedMemoryIssue(reason);
  return text;
}

typedef MemoryEdit = ({List<MemoryItem> items, MemoryItem item});

/// Việc người dùng làm trên điện thoại. Mỗi hàm trả về kho mới và mục vừa đổi.
class MemoryEdits {
  const MemoryEdits(this.items, this.now);
  final List<MemoryItem> items;
  final int now;

  MemoryEdit add(String input, MemoryKind kind) {
    final text = cleanMemoryText(input);
    for (final i in items) {
      if (i.state == MemoryState.on &&
          i.text.toLowerCase() == text.toLowerCase()) {
        return (items: items, item: i);
      }
    }
    if (items.where((i) => i.live).length >= maxMemories) throw _full;
    final item = MemoryItem(
      id: newMemoryId(),
      gen: 0,
      p: 1,
      d: 0,
      at: now,
      by: MemorySide.phone,
      from: MemorySide.phone,
      kind: kind,
      text: text,
      until: kind == MemoryKind.now ? _deadline : null,
    );
    return (items: tidyMemories([...items, item], now), item: item);
  }

  MemoryEdit edit(String id, {String? text, MemoryKind? kind}) =>
      _change(id, (old) {
        final k = kind ?? old.kind;
        return old.copyWith(
          kind: k,
          text: text == null ? null : cleanMemoryText(text),
          alt: text == null ? null : const [],
          until: () => k != MemoryKind.now
              ? null
              : old.kind == MemoryKind.now && old.until != null
              ? old.until
              : _deadline,
        );
      });

  MemoryEdit pin(String id, bool value) =>
      _change(id, (old) => old.copyWith(pin: value));

  MemoryEdit enable(String id, bool value) => _change(
    id,
    (old) => old.copyWith(state: value ? MemoryState.on : MemoryState.off),
  );

  /// Chọn một trong hai bản: [index] âm là giữ bản đang dùng.
  MemoryEdit pick(String id, int index) => _change(id, (old) {
    if (index >= old.alt.length) {
      throw const SharedMemoryIssue('Hai bản đã đổi. Mở lại để chọn.');
    }
    return old.copyWith(
      text: index < 0 ? old.text : old.alt[index],
      alt: const [],
    );
  });

  MemoryEdit extend(String id) =>
      _change(id, (old) => old.copyWith(until: () => _deadline));

  MemoryEdit forget(String id) => _change(
    id,
    (old) => old.copyWith(state: MemoryState.gone, pin: false),
  );

  MemoryEdit restore(String id) {
    final old = _find(id);
    if (old.live || old.text.isEmpty) {
      throw const SharedMemoryIssue('Đã quá 7 ngày nên không lấy lại được.');
    }
    if (items.where((i) => i.live).length >= maxMemories) throw _full;
    return _save(
      old.copyWith(
        gen: old.gen + 1,
        state: MemoryState.on,
        until: () => old.kind == MemoryKind.now ? _deadline : null,
      ),
      old,
    );
  }

  static const _full = SharedMemoryIssue(
    'Đã đủ $maxMemories điều. Quên bớt điều cũ rồi thêm.',
  );

  int get _deadline => now + nowKeep.inMilliseconds;

  MemoryItem _find(String id) =>
      items.where((i) => i.id == id).firstOrNull ??
      (throw const SharedMemoryIssue(
        'Điều này không còn nữa. Mở lại danh sách.',
      ));

  MemoryEdit _change(String id, MemoryItem Function(MemoryItem) run) {
    final old = _find(id);
    if (!old.live) {
      throw const SharedMemoryIssue(
        'Điều này đã được quên. Lấy lại trước khi sửa.',
      );
    }
    final next = _save(run(old), old);
    final growing =
        next.item.always &&
        (!old.always || next.item.text.length > old.text.length);
    if (growing && next.item.pin && alwaysChars(next.items, now) > maxAlwaysChars) {
      throw const SharedMemoryIssue(
        'Điều ghim và điều về bạn đã quá $maxAlwaysChars ký tự. Bỏ ghim bớt trước.',
      );
    }
    return next;
  }

  MemoryEdit _save(MemoryItem next, MemoryItem old) {
    final item = next.copyWith(
      p: old.p + 1,
      by: MemorySide.phone,
      at: max(now, old.at + 1),
    );
    return (
      items: tidyMemories([
        for (final i in items) i.id == item.id ? item : i,
      ], now),
      item: item,
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Các mục có thể đặt trong menu khi giữ Z.
enum PetMenuItem {
  chat('chat', 'Chat', Icons.chat_bubble_outline),
  voice('voice', 'Nói', Icons.mic_none),
  command('command', 'Ra lệnh', Icons.graphic_eq),
  desk('desk', 'Máy tính', Icons.computer),
  money('money', 'MoneyFlow', Icons.account_balance_wallet_outlined),

  /// Một hàng điều khiển nhạc: bài trước, phát hoặc dừng, bài sau, ngẫu nhiên.
  /// Chỉ hiện khi đang mở nhạc (đang phát hoặc tạm dừng).
  music('music', 'Nhạc', Icons.music_note_outlined),
  openApp('app', 'Mở app', Icons.open_in_new),

  /// Mở màn Sức khỏe để bắt đầu hoặc kết thúc một chuyến đạp.
  ride('ride', 'Đạp xe', Icons.directions_bike),
  zDef('zdef', 'Z def', Icons.yard_outlined);

  const PetMenuItem(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconData icon;

  /// Tên đầy đủ hiện trong trang cài đặt.
  String get settingsLabel => switch (this) {
    PetMenuItem.music => 'Nhạc (hiện khi đang mở nhạc)',
    PetMenuItem.openApp => 'Mở app PetServe Z',
    _ => label,
  };

  /// Bản 1.4.0+4023 lưu bốn nút nhạc riêng; nay gộp vào mục Nhạc.
  static const Set<String> _oldMusicIds = {
    'previous',
    'play',
    'next',
    'random',
  };

  static PetMenuItem? byId(String id) {
    if (_oldMusicIds.contains(id)) return PetMenuItem.music;
    for (final item in values) {
      if (item.id == id) return item;
    }
    return null;
  }
}

/// Thứ tự các mục và mục nào đang bật. Chỉ lưu trên điện thoại.
class PetMenuSetup {
  const PetMenuSetup(this.order, this.shown);

  /// Đủ các mục theo thứ tự người dùng xếp.
  final List<PetMenuItem> order;
  final Set<PetMenuItem> shown;

  static const int minShown = 1;

  static const List<PetMenuItem> defaultShown = [
    PetMenuItem.chat,
    PetMenuItem.voice,
    PetMenuItem.command,
    PetMenuItem.desk,
    PetMenuItem.money,
    PetMenuItem.zDef,
    PetMenuItem.music,
  ];

  static final PetMenuSetup standard = PetMenuSetup(const [
    ...defaultShown,
    PetMenuItem.openApp,
    PetMenuItem.ride,
  ], defaultShown.toSet());

  /// Các mục hiện trong menu, theo thứ tự đã xếp.
  List<PetMenuItem> get items => [
    for (final item in order)
      if (shown.contains(item)) item,
  ];

  bool get isStandard =>
      _sameOrder(order, standard.order) &&
      shown.length == standard.shown.length &&
      shown.containsAll(standard.shown);

  /// Bật hoặc tắt một mục. Trả về null nếu tắt mục cuối cùng.
  PetMenuSetup? toggle(PetMenuItem item, bool on) {
    final next = {...shown};
    if (on) {
      next.add(item);
    } else {
      next.remove(item);
    }
    if (next.length < minShown) return null;
    return PetMenuSetup(order, next);
  }

  PetMenuSetup move(int from, int to) {
    final next = [...order];
    final item = next.removeAt(from);
    next.insert(to.clamp(0, next.length), item);
    return PetMenuSetup(next, shown);
  }

  /// Dạng lưu: "chat,voice,-app" (dấu trừ là mục đang tắt).
  String encode() => order
      .map((item) => shown.contains(item) ? item.id : '-${item.id}')
      .join(',');

  static PetMenuSetup decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return standard;
    final order = <PetMenuItem>[];
    final shown = <PetMenuItem>{};
    for (final part in raw.split(',')) {
      final off = part.startsWith('-');
      final item = PetMenuItem.byId(off ? part.substring(1) : part);
      if (item == null) continue;
      if (!order.contains(item)) order.add(item);
      // Mục Nhạc bật khi bản cũ bật ít nhất một nút nhạc.
      if (!off) shown.add(item);
    }
    // Insert the new shortcut without changing the order or visibility of
    // existing choices. An explicitly hidden shortcut stays hidden.
    if (!order.contains(PetMenuItem.command)) {
      if (shown.isEmpty) return standard;
      final voice = order.indexOf(PetMenuItem.voice);
      order.insert(voice < 0 ? order.length : voice + 1, PetMenuItem.command);
      shown.add(PetMenuItem.command);
    }
    for (final item in PetMenuItem.values) {
      if (order.contains(item)) continue;
      order.add(item);
      if (item == PetMenuItem.money || item == PetMenuItem.zDef) {
        shown.add(item);
      }
    }
    if (shown.isEmpty) return standard;
    return PetMenuSetup(order, shown);
  }

  static bool _sameOrder(List<PetMenuItem> a, List<PetMenuItem> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Mục nào thật sự hiện khi giữ Z: Nhạc chỉ hiện khi đang mở nhạc, trừ khi
/// đó là mục duy nhất được chọn (để menu không trống).
List<PetMenuItem> visibleMenuItems(List<PetMenuItem> chosen, bool musicOpen) {
  if (musicOpen) return chosen;
  final rest = [
    for (final item in chosen)
      if (item != PetMenuItem.music) item,
  ];
  return rest.isEmpty ? chosen : rest;
}

/// Nhạc được coi là đang mở khi có bài đang phát hoặc đang tạm dừng.
bool isMusicOpen(String? status) =>
    status == 'đang phát' || status == 'đang tạm dừng';

/// Lưu cấu hình menu giữ Z trong SharedPreferences của máy.
class PetMenuStore {
  const PetMenuStore();

  static const String key = 'pet_menu_items';

  /// Z chạy ở engine riêng nên cần [reload] để thấy thay đổi từ Cài đặt.
  Future<PetMenuSetup> load({bool reload = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (reload) await prefs.reload();
    return PetMenuSetup.decode(prefs.getString(key));
  }

  Future<(List<PetMenuItem>, bool)> readMenu() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return (
      PetMenuSetup.decode(prefs.getString(key)).items,
      prefs.getBool('daily_menu') ?? false,
    );
  }

  Future<void> save(PetMenuSetup setup) async {
    final prefs = await SharedPreferences.getInstance();
    if (setup.isStandard) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, setup.encode());
    }
  }
}

/// Independent shortcuts do not migrate or rewrite the ordered items.
class DailyPreferences {
  const DailyPreferences({
    this.show = false,
    this.count = false,
    this.evening = true,
  });
  final bool show, count, evening;

  static Future<DailyPreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return DailyPreferences(
      show: prefs.getBool('daily_menu') ?? false,
      count: prefs.getBool('daily_money_count') ?? false,
      evening: prefs.getBool('daily_evening') ?? true,
    );
  }

  Future<DailyPreferences> save({
    bool? show,
    bool? count,
    bool? evening,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    for (final entry in {
      'daily_menu': show,
      'daily_money_count': count,
      'daily_evening': evening,
    }.entries) {
      if (entry.value != null &&
          !await prefs.setBool(entry.key, entry.value!)) {
        throw StateError('Chưa lưu được tùy chọn.');
      }
    }
    return load();
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Các nút có thể đặt trong menu khi giữ Z.
enum PetMenuItem {
  chat('chat', 'Chat', Icons.chat_bubble_outline),
  voice('voice', 'Nói', Icons.mic_none),
  desk('desk', 'Máy tính', Icons.computer),
  previous('previous', 'Bài trước', Icons.skip_previous),
  play('play', 'Phát/Dừng', Icons.play_arrow),
  next('next', 'Bài sau', Icons.skip_next),
  random('random', 'Ngẫu nhiên', Icons.shuffle),
  openApp('app', 'Mở app', Icons.open_in_new);

  const PetMenuItem(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconData icon;

  /// Tên đầy đủ hiện trong trang cài đặt.
  String get settingsLabel => switch (this) {
    PetMenuItem.random => 'Phát ngẫu nhiên',
    PetMenuItem.openApp => 'Mở app PetServe Z',
    _ => label,
  };

  static PetMenuItem? byId(String id) {
    for (final item in values) {
      if (item.id == id) return item;
    }
    return null;
  }
}

/// Thứ tự các nút và nút nào đang bật. Chỉ lưu trên điện thoại.
class PetMenuSetup {
  const PetMenuSetup(this.order, this.shown);

  /// Đủ tám nút theo thứ tự người dùng xếp.
  final List<PetMenuItem> order;
  final Set<PetMenuItem> shown;

  static const int maxShown = 6;
  static const int minShown = 1;

  static const List<PetMenuItem> defaultShown = [
    PetMenuItem.chat,
    PetMenuItem.voice,
    PetMenuItem.desk,
    PetMenuItem.previous,
    PetMenuItem.play,
    PetMenuItem.next,
  ];

  static final PetMenuSetup standard = PetMenuSetup(const [
    ...defaultShown,
    PetMenuItem.random,
    PetMenuItem.openApp,
  ], defaultShown.toSet());

  /// Các nút hiện trong menu, theo thứ tự đã xếp.
  List<PetMenuItem> get items => [
    for (final item in order)
      if (shown.contains(item)) item,
  ];

  bool get isStandard =>
      _sameOrder(order, standard.order) &&
      shown.length == standard.shown.length &&
      shown.containsAll(standard.shown);

  /// Bật hoặc tắt một nút. Trả về null nếu vượt giới hạn 1 đến 6 nút.
  PetMenuSetup? toggle(PetMenuItem item, bool on) {
    final next = {...shown};
    if (on) {
      next.add(item);
    } else {
      next.remove(item);
    }
    if (next.length > maxShown || next.length < minShown) return null;
    return PetMenuSetup(order, next);
  }

  PetMenuSetup move(int from, int to) {
    final next = [...order];
    final item = next.removeAt(from);
    next.insert(to.clamp(0, next.length), item);
    return PetMenuSetup(next, shown);
  }

  /// Dạng lưu: "chat,voice,-random" (dấu trừ là nút đang tắt).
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
      if (item == null || order.contains(item)) continue;
      order.add(item);
      if (!off) shown.add(item);
    }
    // Nút mới ở bản sau thêm vào cuối, tắt sẵn.
    for (final item in PetMenuItem.values) {
      if (!order.contains(item)) order.add(item);
    }
    if (shown.isEmpty) return standard;
    if (shown.length > maxShown) {
      final kept = [
        for (final item in order)
          if (shown.contains(item)) item,
      ].take(maxShown).toSet();
      return PetMenuSetup(order, kept);
    }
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

  Future<void> save(PetMenuSetup setup) async {
    final prefs = await SharedPreferences.getInstance();
    if (setup.isStandard) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, setup.encode());
    }
  }
}

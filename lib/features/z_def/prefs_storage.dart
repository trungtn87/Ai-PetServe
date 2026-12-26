import 'package:shared_preferences/shared_preferences.dart';
import 'package:z_def/z_def.dart';

class PrefsZDefStorage implements ZDefStorage {
  const PrefsZDefStorage();
  static const key = 'z_def.save.v10';
  static const phase20bKey = 'z_def.save.v9';
  static const phase20aKey = 'z_def.save.v8';
  static const phase18Key = 'z_def.save.v7';
  static const phase17Key = 'z_def.save.v6';
  static const phase16Key = 'z_def.save.v5';
  static const phase10Key = 'z_def.save.v4';
  static const phase9Key = 'z_def.save.v3';
  static const previousKey = 'z_def.save.v2';
  static const legacyKey = 'z_def.save.v1';

  @override
  Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    final value =
        prefs.get(key) ??
        prefs.get(phase20bKey) ??
        prefs.get(phase20aKey) ??
        prefs.get(phase18Key) ??
        prefs.get(phase17Key) ??
        prefs.get(phase16Key) ??
        prefs.get(phase10Key) ??
        prefs.get(phase9Key) ??
        prefs.get(previousKey) ??
        prefs.get(legacyKey);
    return value is String? ? value : '';
  }

  @override
  Future<void> write(String data) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(key, data)) {
      throw StateError('Không lưu được tiến trình');
    }
  }

  @override
  Future<void> deleteSave() async {
    final prefs = await SharedPreferences.getInstance();
    // Xóa v1 trước để nếu bị gián đoạn, lần mở sau không nạp lại bản cũ.
    if (!await prefs.remove(legacyKey) ||
        !await prefs.remove(previousKey) ||
        !await prefs.remove(phase9Key) ||
        !await prefs.remove(phase10Key) ||
        !await prefs.remove(phase16Key) ||
        !await prefs.remove(phase17Key) ||
        !await prefs.remove(phase18Key) ||
        !await prefs.remove(phase20aKey) ||
        !await prefs.remove(phase20bKey) ||
        !await prefs.remove(key)) {
      throw StateError('Không xóa được tiến trình Z def');
    }
  }
}

import 'package:shared_preferences/shared_preferences.dart';
import 'package:z_def/z_def.dart';

class PrefsZDefStorage implements ZDefStorage {
  const PrefsZDefStorage();

  static const key = 'z_def.best.v1';

  @override
  Future<int?> read() async =>
      (await SharedPreferences.getInstance()).getInt(key);

  @override
  Future<void> saveBest(int hp) async {
    final prefs = await SharedPreferences.getInstance();
    if (hp > (prefs.getInt(key) ?? 0) && !await prefs.setInt(key, hp)) {
      throw StateError('Không lưu được kỷ lục');
    }
  }
}

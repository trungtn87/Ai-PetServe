import 'package:giu_cong/giu_cong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lưu kết quả Giữ Cổng trên máy bằng SharedPreferences. Không lên Drive,
/// không gửi AI.
class PrefsGiuCongStorage implements GiuCongStorage {
  const PrefsGiuCongStorage();

  static const key = 'giu_cong.records.v1';

  @override
  Future<String?> read() async => (await SharedPreferences.getInstance()).getString(key);

  @override
  Future<void> write(String value) async =>
      (await SharedPreferences.getInstance()).setString(key, value);
}

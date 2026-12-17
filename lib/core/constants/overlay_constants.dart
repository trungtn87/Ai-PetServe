/// Constants used for configuring the floating Pet overlay window.
///
/// Note on `flutter_overlay_window` 1.0.2 unit asymmetry:
/// - `showOverlay(width, height)` passes values directly as raw physical pixels
///   into `WindowManager.LayoutParams` (`OverlayService.onStartCommand`).
/// - `resizeOverlay(width, height)` converts values via `dpToPx()` (logical dp).
abstract final class OverlayConstants {
  /// Compact window in logical dp: Pet only (no wasted touch-blocking area).
  static const int defaultWidth = 96;
  static const int defaultHeight = 96;

  /// Avatar render size in logical dp (centered inside 96x96 with margin for 1.04x breath & bounce).
  static const double petSize = 84.0;

  /// Expanded window in logical dp while a local speech bubble is visible.
  static const int bubbleWidth = 190;
  static const int bubbleHeight = 170;

  /// Expanded window in logical dp while the MiniChatPanel is open.
  static const int miniChatWidth = 332;
  static const int miniChatHeight = 430;

  /// Khung menu nhanh (dp) khi giữ Z: hai hàng nút (4 đến 6 nút).
  static const int petMenuWidth = 264;
  static const int petMenuHeight = 240;

  /// Khung menu khi chỉ có một hàng nút (1 đến 3 nút).
  static const int petMenuOneRowHeight = 168;

  /// Cửa sổ khi mở menu gồm cả khung menu lẫn chỗ của Z (cao bằng cửa sổ Z),
  /// để menu bật ra sát cạnh Z thay vì đè lên chỗ Z.
  static int petMenuWindowHeight(int buttons) =>
      (buttons <= 3 ? petMenuOneRowHeight : petMenuHeight) + defaultHeight;

  /// Menu nhanh tự đóng sau khoảng thời gian không chạm này.
  static const Duration petMenuIdle = Duration(seconds: 12);

  /// Top margin in logical dp when auto-positioning MiniChatPanel above the keyboard.
  static const double miniChatTopMargin = 80.0;
  static const double miniChatCompactTopMargin = 48.0;

  /// Debug frame disabled for 100% transparent overlay background.
  static const bool debugFrame = false;

  static const String notificationTitle = 'PetServe';
  static const String notificationContent = 'Trợ lý Pet đang hoạt động';
}

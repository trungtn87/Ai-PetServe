# PetServe Z

Ứng dụng trợ lý AI cá nhân viết bằng Flutter, tích hợp thú cưng nổi trên màn hình Android, chat với Gemini, bộ nhớ hội thoại SQLite, Google Drive Hub và báo thức nhiệm vụ tiếng Anh.

## Chức năng

- Thú cưng overlay, biểu cảm động và khung chat nhanh.
- Chat Gemini với model dự phòng; cấu hình khóa API ngay trong ứng dụng.
- Lưu hội thoại cục bộ; giao task và lưu bộ nhớ chung qua Google Apps Script.
- Báo thức Android Native: lịch chính xác, thông báo toàn màn hình, chuông và rung.
- Nhiệm vụ tiếng Anh với 60 từ đóng gói, chấm Gemini và phương án ngoại tuyến.
- Tóm tắt đầu ngày với tiến độ học và task ưu tiên từ cache/Drive Hub.

## Chạy dự án

Cài Flutter tương thích Dart `^3.13.5`, Android SDK và JDK 17 trở lên theo yêu cầu của Flutter/Gradle đang dùng.

```sh
flutter pub get
flutter run
```

Chức năng overlay và báo thức native dành cho Android. Cấp các quyền mà ứng dụng hiển thị trước khi sử dụng; khả năng mở màn hình từ nền và phát chuông trong DND phụ thuộc cài đặt Android/ROM.

Trong phần cài đặt của ứng dụng, nhập khóa Gemini của bạn. Nếu dùng Drive Hub, triển khai [apps_script/Code.gs](apps_script/Code.gs), rồi nhập Webhook URL và Secret Token. Không đưa khóa thật, keystore, dữ liệu cục bộ hoặc file build vào Git.

## Kiểm tra và build

```sh
flutter analyze
flutter test
node --test apps_script/*.test.cjs
flutter test integration_test/alarm_android_test.dart -d <android-device-id>
flutter build apk --release
```

Kiểm thử tích hợp báo thức cần Android đã cấp quyền exact alarm. APK được tạo trong `build/app/outputs/flutter-apk/`.

Trên Windows, nếu Flutter báo thiếu quyền tạo symlink, bật Developer Mode. Dự án đã tắt incremental Kotlin để hỗ trợ trường hợp Pub cache và mã nguồn nằm trên hai ổ đĩa khác nhau.

## Tài liệu

- [Kiến trúc dự án](docs/ARCHITECTURE.md)
- [Ghi chú triển khai](docs/IMPLEMENTATION-2026-12-11.md)
- [Z Alarm: hoạt động, cấu hình và nghiệm thu](docs/z_alarm.md)
- [Hệ thống giao diện](design-system/petserve-z/MASTER.md)

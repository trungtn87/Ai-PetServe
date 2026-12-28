# PetServe Z

Ứng dụng trợ lý AI cá nhân viết bằng Flutter, tích hợp thú cưng nổi trên màn hình Android, chat với Gemini, bộ nhớ hội thoại SQLite, Google Drive Hub và báo thức nhiệm vụ tiếng Anh.

## Kế hoạch phát triển cá nhân

[**Lộ trình và checklist V1.1–V2.0**](docs/ROADMAP.md) · [Thiết kế hệ thống](docs/owner/SYSTEM.md) · [Trải nghiệm và cử chỉ](docs/owner/UX.md)

PetServe Z phục vụ một Owner. Ưu tiên ổn định báo thức và dữ liệu, sau đó là gọi Z bằng giọng nói. Các tính năng trong lộ trình là kế hoạch. Danh sách dưới đây mô tả phiên bản hiện có.

AI tham gia dự án cần đọc [AGENTS.md](AGENTS.md) và [phiếu chốt](docs/owner/DECISIONS.md). Hỏi đủ trước khi code, chờ Owner duyệt một lần cho cả giai đoạn và chỉ hỏi lại khi thay đổi phạm vi.

## Chức năng

- [MoneyFlow](docs/MONEYFLOW.md) quản lý tài chính trong cùng APK. Mở từ bảng điều khiển hoặc nhập `/moneyflow chi 45k` trong chat.

- Thú cưng overlay, biểu cảm động và khung chat nhanh.
- Chat Gemini với model dự phòng; cấu hình khóa API ngay trong ứng dụng.
- Lưu hội thoại cục bộ; giao task và lưu bộ nhớ chung qua Google Apps Script.
- Trong chat chính hoặc chat nổi, chạm mic để nói, xem lại bản chép, sửa và bấm Gửi. Z ưu tiên nhận ngay trên máy, mặc định tiếng Việt. Khi thiếu bộ nhận ngoại tuyến hoặc ngôn ngữ đã chọn, Z tự chuyển sang dịch vụ giọng nói mặc định của Android ngay trong cùng lượt bấm mic. Dịch vụ này có thể gửi âm thanh qua mạng. Chọn Hủy để giữ nguyên bản nháp.
- Có thể gõ hoặc nói “Z, làm phiên dịch Việt–Anh”, gửi các câu cần dịch rồi nói “dừng phiên dịch”. “Dịch câu này sang tiếng Nhật…” dịch một lượt. Bản chép đã gửi đi qua cấu hình Gemini của chat.
- “Nghe tiếng Anh” đổi ngôn ngữ mic. “Đọc lại”, “đọc lại bằng tiếng Anh”, “đọc chậm hơn” và “dừng đọc” điều khiển giọng đọc ngoại tuyến. Trong phiên dịch, thêm “Z,” trước lệnh điều khiển mic hoặc đọc. “Bật giữ pet để nói” cho phép giữ rồi nhả pet để mở mic. “Tắt giữ pet để nói” khôi phục nhấn giữ mở chat.
- Đếm ngược trong chat chính hoặc chat nổi trên Android. Gõ “Z, đếm ngược 15 phút”, “Còn bao lâu?” hoặc “Hủy bộ đếm”. Z giữ một bộ đếm tại một thời điểm và báo hết giờ bằng thông báo Android dù đã đóng chat.
- Báo thức Android Native: lịch chính xác, thông báo toàn màn hình, chuông và rung.
- Nhiệm vụ tiếng Anh bật hoặc tắt riêng từng lịch, với 1.060 từ đóng gói, chấm Gemini và phương án ngoại tuyến.
- Tóm tắt đầu ngày với tiến độ học và task ưu tiên từ cache/Drive Hub.

## Chạy dự án

Cài Flutter `3.50.1` với Dart `3.14.0`, Android SDK và JDK 17 trở lên theo yêu cầu của Flutter/Gradle đang dùng.

```sh
flutter pub get
flutter run
```

Chức năng overlay và báo thức native dành cho Android. Cấp các quyền mà ứng dụng hiển thị trước khi sử dụng; khả năng mở màn hình từ nền và phát chuông trong DND phụ thuộc cài đặt Android/ROM.

Trong phần cài đặt của ứng dụng, nhập khóa Gemini của bạn. Để lưu quy tắc, nhật ký chat, việc và ghi nhớ lên Google Drive, làm theo [docs/owner/G1-GOOGLE.md](docs/owner/G1-GOOGLE.md) rồi bấm Đăng nhập Google trong thẻ Google Drive. [apps_script/Code.gs](apps_script/Code.gs) chỉ còn dùng để chép dữ liệu cũ một lần. Không đưa khóa thật, keystore, dữ liệu cục bộ hoặc file build vào Git.

## Kiểm tra và build

```sh
flutter analyze
flutter test test packages/moneyflow/test
node --test apps_script/*.test.cjs
flutter test integration_test/alarm_android_test.dart -d <android-device-id>
flutter build apk --release
```

Kiểm thử tích hợp báo thức cần Android đã cấp quyền báo thức chính xác và quyền thông báo. APK được tạo trong `build/app/outputs/flutter-apk/`.

Trên Windows, nếu Flutter báo thiếu quyền tạo symlink, bật Developer Mode. Dự án đã tắt incremental Kotlin để hỗ trợ trường hợp Pub cache và mã nguồn nằm trên hai ổ đĩa khác nhau.

## Tài liệu

- [Kiến trúc dự án](docs/ARCHITECTURE.md)
- [Ghi chú triển khai](docs/IMPLEMENTATION-2026-12-11.md)
- [Z Alarm: hoạt động, cấu hình và nghiệm thu](docs/z_alarm.md)
- [Hệ thống giao diện](design-system/petserve-z/MASTER.md)

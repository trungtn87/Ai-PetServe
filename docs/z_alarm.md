# Z Alarm V1

Mở biểu tượng báo thức trên thanh trên cùng của PetServe. Tạo/sửa giờ, nhãn và ngày lặp; bật/tắt hoặc xóa lịch tại đây. Có thể nhắn Z: “Đặt báo thức 7 giờ sáng các ngày trong tuần”, “Liệt kê báo thức”, rồi yêu cầu bật/tắt hoặc xóa theo mã. Chat trong app và chat overlay cùng dùng bridge Android.

## Hoạt động

- Android `AlarmManager.setAlarmClock()` lưu lịch bằng SharedPreferences, khôi phục sau reboot, đổi giờ/múi giờ, cập nhật app hoặc cấp lại quyền báo thức chính xác. Báo thức một lần tự tắt lịch sau khi kích hoạt; lịch lặp được đăng ký cho lần kế tiếp. Các phiên trùng nhau được xếp hàng.
- `AlarmForegroundService` giữ wake lock, phát chuông bằng `USAGE_ALARM`, rung, thông báo toàn màn hình và giữ mức âm lượng tối thiểu. Có âm thanh WAV đóng gói dự phòng khi URI nhạc chuông không đọc được. Service quản lý deadline bằng `elapsedRealtime`, độc lập với timer giao diện Flutter.
- Bấm “LÀM NHIỆM VỤ VỚI Z” để tạm im 60 giây. Câu mẫu hiện ngay bên cạnh từ vựng. Khi bắt đầu nhập câu, từ hoặc phép tính, đồng hồ giữ nguyên thời gian còn lại. Xóa hết nội dung hoặc rời ứng dụng sẽ đếm tiếp. Nếu chuông reo lại, mở nhiệm vụ trong cùng phiên để tiếp tục bản nháp. Chấm bài tạm dừng thời gian làm bài tối đa 5 giây. Trượt khi còn dưới 20 giây được cộng 30 giây.
- Lỗi mạng/API, thiếu khóa hoặc hết 5 giây chuyển sang nhiệm vụ ngoại tuyến: gõ từ tiếng Anh từ nghĩa tiếng Việt và giải đủ hai phép tính. Từ và phép tính không đổi khi mở lại phiên. Nhiệm vụ ngoại tuyến cũng phải hoàn thành trong thời gian tạm im còn lại.
- Nhấn giữ chấm mờ góc trên phải màn hình chuông trong 5 giây để mở cửa thoát. Gõ đúng chuỗi xác nhận 48 ký tự; chuông tiếp tục phát trong lúc xác nhận. Tắt khẩn cấp không cộng tiến độ học.
- Kho 60 từ đóng gói trong `assets/data/vocab_bank.json`. SQLite `z_alarm.db` lưu tiến độ, khóa từ theo UUID phiên và chống ghi hoàn thành hai lần. Database chat hiện tại không bị thay đổi schema.
- Chấm bằng model Flash-Lite mặc định của dự án (`AiConfig.defaultFallbackModel`), temperature 0.1, JSON schema và timeout 5 giây. Dùng khóa Gemini đã cấu hình trong ứng dụng. Câu ví dụ sao chép, câu ngắn và lời xin tắt chuông bằng tiếng Việt được từ chối ngay trên máy. Kết quả AI đến sau deadline native không được tắt chuông.

## Quyền Android

Kiểm tra các hàng trạng thái trong màn hình báo thức: báo thức chính xác, thông báo, pin, toàn màn hình và cho phép báo thức trong DND. Bấm “Cài đặt” tại quyền còn thiếu. Kiểm tra thêm quyền tự khởi động trong phần cài đặt theo hãng máy.

Android kiểm soát DND và việc mở Activity từ nền. `USAGE_ALARM` hoạt động trong chế độ im lặng nhưng không tự vượt qua DND đang chặn cả báo thức; người dùng cần cho phép báo thức trong DND. Tự đưa màn hình trở lại sau 5 giây được thử qua PendingIntent/thông báo; hệ điều hành hoặc ROM có thể yêu cầu chạm thông báo. Không có bảo đảm vượt qua thao tác Force stop, tắt máy, thu hồi quyền hoặc chặn tự khởi động của ROM. Sau reboot, một phiên đang dở được khôi phục qua một exact alarm mới, tránh khởi chạy mediaPlayback service trực tiếp từ BOOT_COMPLETED trên Android mới.

## Task buổi sáng và Apps Script

Đã thêm action có xác thực `get_tasks` vào `apps_script/Code.gs`. Để đồng bộ từ Hub đang chạy, cập nhật mã Apps Script và triển khai phiên bản Web App mới theo hướng dẫn sẵn có trong file; giữ nguyên ID Sheet và Secret Token thật trên server. Chưa thực hiện thay đổi nào lên dịch vụ đang chạy từ phiên triển khai này.

Nguồn là sheet `AI_Task_Queue` hiện có. Chọn tối đa 5 task chưa DONE/COMPLETED/CANCELLED của hôm nay. Hỗ trợ hai cột tùy chọn `Due Date` (ngày đến hạn) và `Priority` (số nhỏ ưu tiên cao). Khi thiếu `Due Date`, dùng ngày trong `Timestamp`; khi thiếu `Priority`, mặc định 3. Đặt múi giờ Apps Script trùng với điện thoại, ví dụ `Asia/Ho_Chi_Minh`.

Briefing đọc cache SQLite trước rồi đồng bộ nền. Task vừa giao thành công từ chat app/overlay cũng được lưu cục bộ để vẫn đọc được khi mất mạng. Lỗi đồng bộ giữ lại cache và hiển thị trạng thái rõ ràng; không dựng task mẫu.

## Kiểm tra

```powershell
flutter analyze --no-pub
flutter test --no-pub
node --test apps_script/*.test.cjs
flutter test integration_test/alarm_android_test.dart --no-pub -d <device-id>
flutter build apk --release --no-pub
```

Kiểm thử Dart bao gồm khóa từ/SQLite, nhánh ôn tập 30%, từ cũ nhất khi hết từ mới, lịch lặp, JSON chấm bài, lỗi API, từ chối kết quả đến muộn, nhiệm vụ ngoại tuyến, cửa thoát, task cache, chat không cần Drive và ảnh giao diện trên màn hình nhỏ/chữ lớn. Golden fonts được nạp từ asset thật và giờ hiển thị trong test được cố định.

Kiểm thử tích hợp chạy trên Android API 34 kiểm tra lịch native thực sự kích hoạt service, deadline tạm im, timeout chấm 5 giây, từ chối kết quả AI đến muộn, giữ UUID phiên, xếp hàng báo thức và xác nhận khẩn cấp. Có thêm luồng đầy đủ trong app: tự mở màn hình chuông → làm bài → thiếu khóa Gemini chuyển ngoại tuyến → gõ từ và hai đáp án → briefing → về app. Quyền exact alarm phải được cấp trước khi chạy. Test dùng các mã `z_integration_*` và tự dọn lịch sau khi chạy.

Cần nghiệm thu thêm trên điện thoại thật của người dùng: khóa màn hình + im lặng/DND, giảm âm lượng, bấm Home/vuốt app, Doze, reboot, đổi múi giờ, quyền bị thu hồi và các bản Android/ROM khác. Kiểm thử dùng HTTP giả lập; chưa gọi Gemini hoặc Drive bằng thông tin xác thực thật.

Windows hiện đặt Pub cache trên ổ C và dự án trên ổ D: đã tắt incremental Kotlin và dùng compiler in-process trong `android/gradle.properties` để tránh lỗi chuyển đường dẫn tương đối khác ổ. Nếu `flutter pub get` báo thiếu symlink cho Windows desktop, bật Windows Developer Mode hoặc chạy trong môi trường có quyền tạo symlink; các lệnh `--no-pub` dùng dependency đã resolve.

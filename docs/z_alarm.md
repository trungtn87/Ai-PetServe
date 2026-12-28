# Z Alarm V1

Mở biểu tượng báo thức trên thanh trên cùng của PetServe. Tạo/sửa giờ, nhãn và ngày lặp; bật/tắt hoặc xóa lịch tại đây. Có thể nhắn Z: “Đặt báo thức 7 giờ sáng các ngày trong tuần”, “Liệt kê báo thức”, rồi yêu cầu bật/tắt hoặc xóa theo mã. Chat trong app và chat overlay cùng dùng bridge Android.

## Đếm ngược

Mở **Báo thức → Đếm ngược**. Cuộn ba cột hoặc chạm một số phút, chọn **Số lượt**, rồi bấm **Bắt đầu**. Chạm vào thời gian nghỉ để nhập số giây khác. Có thể tạm dừng, chạy tiếp, cộng một phút và hủy từ thông báo. Chat trong app và chat nổi điều khiển cùng một bộ đếm trên máy.

- “Hẹn 20p lặp lại 6 lần liên tục” chạy tổng cộng 2 giờ. “Đếm ngược 5p nghỉ 30s làm 3 lượt” chạy 16 phút. Không có nghỉ sau lượt cuối.
- Đến mốc giữa, **Dừng chuông** chỉ tắt tiếng. Đoạn mới vẫn chạy. **Hủy hết** bỏ cả chuỗi. Sau lượt cuối, **Thêm 1 phút** đặt một bộ đếm một lượt.
- Chuông cuối tự tắt sau 5 phút. Báo thức luôn được ưu tiên. Khi đang gọi điện, máy chỉ rung và hiện thông báo. Sau khởi động lại, bộ đếm đã kết thúc lúc tắt máy chỉ hiện thông báo.
- Trong **Việc**, bật **Reo chuông** khi thêm hoặc sửa, hay chọn **Bật chuông** trong menu của việc. Trong chat, thêm “có chuông” vào cuối câu nhắc. Bấm **Xong**, **Hoãn 15 phút** hoặc **Chỉ tắt chuông**. Nếu chỉ tắt tiếng hoặc hết 5 phút, việc vẫn chưa xong và còn thông báo thường. Tên và ghi chú hiện trên màn reo kể cả khi khóa máy.
- Muốn quay lại cách nhắc cũ, chọn **Tắt chuông việc này**. Không hạ phiên bản hay xóa dữ liệu sau khi nâng cơ sở dữ liệu việc lên v4. Các nhắc trước ngày, nhắc đã lỡ và MoneyFlow giữ cách báo cũ.

**Chờ thử máy** · [Đếm ngược khi khóa máy, im lặng, phát nhạc và vuốt tắt app](owner/dem-nguoc/cau-lenh.md#8-tài-liệu-và-bàn-giao) · [Chuyển lượt](owner/dem-nguoc/lap-lai.md) · [Hoãn và nhắc lại](owner/dem-nguoc/nhac-viec.md#5-bài-thử-trên-điện-thoại).

## Chọn nhiệm vụ cho từng lịch

Sau khi chọn giờ, bật hoặc tắt **Nhiệm vụ tiếng Anh** rồi bấm **Lưu báo thức**. Để đổi lựa chọn, chạm vào giờ của lịch đã có. Công tắc ở danh sách chính vẫn dùng để bật hoặc tắt cả lịch.

- **Bật** là mặc định cho lịch mới và các lịch cũ chưa có lựa chọn. Mỗi lần reo có một nhiệm vụ như trước.
- **Tắt** thì lịch hiện **Chỉ đổ chuông**. Bấm **TẮT BÁO THỨC** một lần để dừng chuông. Z bỏ qua từ vựng, phép tính, chấm bài và bản tin. Tiến độ học giữ nguyên. Nếu còn báo thức trong hàng đợi, Z chuyển sang phiên kế tiếp.
- Lịch lặp giữ lựa chọn cho những lần sau. Sửa lịch không đổi chế độ của phiên đã reo hoặc đã xếp hàng. Đổi riêng công tắc nhiệm vụ giữ nguyên giờ, ngày và trạng thái bật của lịch.
- Trong chat chính hoặc chat nổi, có thể yêu cầu “Đặt báo thức 13 giờ 30, chỉ đổ chuông”. Khi tạo lịch, công cụ `manage_alarm` nhận `englishMission: false` cho yêu cầu này.

## Hoạt động

- Android `AlarmManager.setAlarmClock()` lưu lịch bằng SharedPreferences, khôi phục sau reboot, đổi giờ/múi giờ, cập nhật app hoặc cấp lại quyền báo thức chính xác. Báo thức một lần tự tắt lịch sau khi kích hoạt; lịch lặp được đăng ký cho lần kế tiếp. Các phiên trùng nhau được xếp hàng.
- `AlarmForegroundService` giữ wake lock, phát chuông bằng `USAGE_ALARM`, rung, thông báo toàn màn hình và giữ mức âm lượng tối thiểu. Có âm thanh WAV đóng gói dự phòng khi URI nhạc chuông không đọc được. Service quản lý deadline bằng `elapsedRealtime`, độc lập với timer giao diện Flutter.

### Khi bật nhiệm vụ

- Bấm “LÀM NHIỆM VỤ VỚI Z” để tạm im 60 giây. Câu mẫu hiện ngay bên cạnh từ vựng. Khi bắt đầu nhập câu, từ hoặc phép tính, đồng hồ giữ nguyên thời gian còn lại. Xóa hết nội dung hoặc rời ứng dụng sẽ đếm tiếp. Nếu chuông reo lại, mở nhiệm vụ trong cùng phiên để tiếp tục bản nháp. Chấm bài tạm dừng thời gian làm bài tối đa 5 giây. Trượt khi còn dưới 20 giây được cộng 30 giây.
- Lỗi mạng/API, thiếu khóa hoặc hết 5 giây chuyển sang nhiệm vụ ngoại tuyến: gõ từ tiếng Anh từ nghĩa tiếng Việt và giải đủ hai phép tính. Từ và phép tính không đổi khi mở lại phiên. Nhiệm vụ ngoại tuyến cũng phải hoàn thành trong thời gian tạm im còn lại.
- Nhấn giữ chấm mờ góc trên phải màn hình chuông trong 5 giây để mở cửa thoát. Gõ đúng chuỗi xác nhận 48 ký tự; chuông tiếp tục phát trong lúc xác nhận. Tắt khẩn cấp không cộng tiến độ học.
- Kho [1.060 từ](../assets/data/vocab_bank.json) giữ nguyên 60 mục ban đầu và thêm `v_0061` đến `v_1060`. Từ mới có nghĩa tiếng Việt, loại từ, phiên âm IPA tiếng Anh Mỹ và câu mẫu. Phiên âm được tạo bằng eSpeak NG và có chỉnh sửa. SQLite `z_alarm.db` lưu tiến độ, khóa từ theo UUID phiên và chống ghi hoàn thành hai lần. Database chat hiện tại không bị thay đổi schema.
- Chấm bằng model Flash-Lite mặc định của dự án (`AiConfig.defaultFallbackModel`), temperature 0.1, JSON schema và timeout 5 giây. Dùng khóa Gemini đã cấu hình trong ứng dụng. Câu ví dụ sao chép, câu ngắn và lời xin tắt chuông bằng tiếng Việt được từ chối ngay trên máy. Kết quả AI đến sau deadline native không được tắt chuông.

## Quyền Android

Kiểm tra các hàng trạng thái trong màn hình báo thức: báo thức chính xác, thông báo, pin, toàn màn hình và cho phép báo thức trong DND. Bấm “Cài đặt” tại quyền còn thiếu. Kiểm tra thêm quyền tự khởi động trong phần cài đặt theo hãng máy.

Android kiểm soát DND và việc mở Activity từ nền. `USAGE_ALARM` hoạt động trong chế độ im lặng nhưng không tự vượt qua DND đang chặn cả báo thức; người dùng cần cho phép báo thức trong DND. Tự đưa màn hình trở lại sau 5 giây được thử qua PendingIntent/thông báo; hệ điều hành hoặc ROM có thể yêu cầu chạm thông báo. Không có bảo đảm vượt qua thao tác Force stop, tắt máy, thu hồi quyền hoặc chặn tự khởi động của ROM. Sau reboot, một phiên đang dở được khôi phục qua một exact alarm mới, tránh khởi chạy mediaPlayback service trực tiếp từ BOOT_COMPLETED trên Android mới.

## Task buổi sáng và Apps Script

Đã thêm action có xác thực `get_tasks` vào `apps_script/Code.gs`. Để đồng bộ từ Hub đang chạy, cập nhật mã Apps Script và triển khai phiên bản Web App mới theo hướng dẫn sẵn có trong file; giữ nguyên ID Sheet và Secret Token thật trên server. Chưa thực hiện thay đổi nào lên dịch vụ đang chạy từ phiên triển khai này.

Nguồn là sheet `AI_Task_Queue` hiện có. Chọn tối đa 5 task chưa DONE/COMPLETED/CANCELLED của hôm nay. Hỗ trợ hai cột tùy chọn `Due Date` (ngày đến hạn) và `Priority` (số nhỏ ưu tiên cao). Khi thiếu `Due Date`, dùng ngày trong `Timestamp`; khi thiếu `Priority`, mặc định 3. Đặt múi giờ Apps Script trùng với điện thoại, ví dụ `Asia/Ho_Chi_Minh`.

Briefing đọc cache SQLite trước rồi đồng bộ nền. Task vừa giao thành công từ chat app/overlay cũng được lưu cục bộ để vẫn đọc được khi mất mạng. Lỗi đồng bộ giữ lại cache và hiển thị trạng thái rõ ràng; không dựng task mẫu.

## Kiểm tra

### Tùy chọn nhiệm vụ và kho từ

- [x] Đã đối chiếu đủ 1.060 từ và mã riêng biệt. 60 mục gốc giữ nguyên cả nội dung lẫn thứ tự. Mỗi câu mẫu có từ mục tiêu.
- [x] Flutter đã qua 28 bài kiểm thử báo thức, gồm tạo và sửa, tắt một chạm, chuyển sang phiên kế tiếp và giữ tiến độ. Đã kiểm tra giao diện bật và tắt trên khung 390 × 844.
- [x] Đã chạy 19 bài Robolectric cho bộ lập lịch, dịch vụ chuông và cầu nối trên JVM riêng với các phần phụ thuộc ngoài báo thức được mô phỏng.
- [ ] Trên Android, thử một lịch lặp có nhiệm vụ và một lịch một lần chỉ đổ chuông. Khởi động lại, kiểm tra chế độ của cả hai, thử lúc khóa màn hình và kiểm tra rằng tắt chuông trực tiếp không cộng lượt học.

### Lệnh kiểm tra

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

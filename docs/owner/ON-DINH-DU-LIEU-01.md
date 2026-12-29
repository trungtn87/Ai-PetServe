# Đợt 01 · Bảo toàn nhật ký, nháp chat và sao lưu tài chính

**Kế hoạch 1.2 · 28/12/2026 · Nền 2.42.0+4084, `a3c16bd`**

Đã triển khai T1–T3 trên nhánh cục bộ `fix/phase-01-data-stability`. Đã thử với dữ liệu giả. Chờ kiểm tra trên Android và Owner nghiệm thu. Số 1.2 là phiên bản kế hoạch. APK vẫn giữ số phiên bản cũ. Đợt 02 chưa triển khai.

## Khi sử dụng

- **T1 · Lịch sử chat.** Trước khi gộp, Z kiểm tra các tệp cùng phiên, kể cả tệp đã có nhãn. Lỗi nội dung hoặc trùng mã nhưng khác dữ liệu sẽ giữ bản gốc và các bản phụ. Lịch sử chat hiện lý do và số dòng khi xác định được. Phiên hợp lệ vẫn lên Drive. Nếu không đọc được kho khóa để che nội dung, tin mới tiếp tục chờ trên máy. Lệnh xóa đã xác nhận vẫn được xử lý đúng tài khoản khi còn đọc được kết nối.
- **T2 · Chat trong app và Z nổi.** Z giữ nội dung đến khi SQLite xác nhận lưu. Có thể gõ tiếp khi Z đang lưu. Nếu đã gõ nội dung khác, Z giữ phần nhập mới. Nháp bị tách khỏi phiên cũ có nút sao chép hoặc bỏ. Lỗi sau khi lưu tin được báo riêng, tránh gửi lại cùng thao tác. Câu hỏi sức khỏe phát hiện đổi phiên ở bước kiểm tra trước khi lưu vẫn cần người dùng bấm gửi lại.
- **T3 · MoneyFlow.** Khi Google Drive giới hạn tần suất bằng mã 429, Android được yêu cầu chờ ít nhất 1, 2 và 4 phút cho tối đa ba lần thử lại của cùng bản sổ. Thời gian chờ dài hơn trong `Retry-After` được ưu tiên. Lệnh **Kiểm tra dữ liệu tài chính** hiện lần xác nhận thành công trên máy và lỗi gần nhất. Nếu hết lượt, kiểm tra tài khoản và dùng **Sao lưu tài chính đi** khi muốn thử thủ công.

Giữ nguyên các nhà cung cấp và cách gọi AI, quy tắc của ghi chú riêng, chuyển lệnh MoneyFlow và PC, quyền Android, nơi lưu trên Drive, giới hạn 15 MiB, 7 bản ngày, 12 bản tháng và bản dự phòng trước khôi phục. Không thêm dịch vụ, khóa, thư viện hay nơi gửi dữ liệu.

## Kết quả kỹ thuật bằng dữ liệu giả

| Mã | Tình huống | Kết quả quan sát |
|---|---|---|
| 01A | Dòng JSON lỗi giữa hai tin tốt, byte UTF-8 lỗi, trùng mã khác nội dung, sai phiên, thiếu trường | Giữ tệp gốc và bản phụ. Không đưa nội dung lỗi vào thông báo. Sau khi thay bằng tệp giả hợp lệ, có đúng 52 mã khác nhau cho 2 tin cũ và 50 tin mới. |
| 01B | 50 tin đầu thuộc phiên lỗi, tin kế tiếp thuộc phiên tốt | Phiên tốt đã gửi. Đúng 50 tin vẫn chờ. Lượt xử lý kết thúc. |
| 01C | Kho khóa lỗi rồi phục hồi, có cả lệnh xóa | Không gửi thêm tin khi lỗi. Lệnh xóa được xử lý. Lần thử sau che chuỗi giả và gửi đúng một lần. |
| 01D | Xóa khi tạo thư mục, đang tải hoặc đang POST. Đổi tài khoản trước khi tải hoặc giữa lần làm mới xác thực | Không làm sống lại phiên đã xóa. Phiên đã gắn tài khoản và lệnh xóa vẫn chờ đến khi đúng tài khoản. |
| 01E | Lưu thất bại, gõ B khi đang lưu A, đổi phiên, đóng và mở lại khung chat | Giữ nguyên chữ kể cả khoảng trắng khi lỗi. Không xóa B. Nháp khác phiên tách riêng, sao chép hoặc bỏ được. Thu gọn khi lưu thành công không gây gửi trùng. |
| 01F | Đã lưu tin người dùng rồi bộ trả lời báo lỗi hoặc ném ngoại lệ | Chỉ một tin người dùng. Báo đã lưu khi lỗi. Không tự gọi lại hoặc gửi lệnh lần hai. |
| 01G | 429 rồi thành công, 429 liên tục, máy chủ yêu cầu chờ lâu hơn, mất phản hồi sau khi ghi | Đọc lại bản đã khớp mà không ghi thêm. Không gọi sớm sau khi mở lại SQLite. Dừng sau lần thử lại thứ ba, giữ mốc thành công trước đó và cho lưu thủ công. |
| 01H | Tắt tự lưu trong lúc chờ hoặc khi đang đọc Drive, đổi tài khoản, 403, xung đột | Không ghi đè sổ khác. Không đánh dấu bản lỗi là thành công. Sổ máy vẫn giữ đúng số dư. |
| 01I | Dùng mã cũ tạo hai tệp SQLite thật với dữ liệu mẫu, mở bằng mã mới rồi mở lại | Đối chiếu 4 giao dịch, số dư từng tài khoản, lịch sử sự kiện, 3 mã tin, cờ riêng tư, 1 tin chờ và 1 lệnh xóa chờ. Tổng số dư mẫu vẫn là 3.310.000 đồng. |

### Bằng chứng và cách chạy lại

- Lượt cuối có **1.040 bài Flutter đạt** trong app và MoneyFlow. Cả **17 bài Apps Script** dùng dữ liệu giả và **1 bài Robolectric** đều đạt. Đã dựng gói Flutter debug cho Linux. Thiếu Android SDK để dựng APK debug. Chưa cài ứng dụng, thử trên điện thoại hay gọi Drive và AI thật.
- [Drive giả](../../test/google_drive_test.dart), [kho khóa và lịch sử](../../test/drive_memory_test.dart), [nháp tại hai giao diện](../../test/mini_chat_regressions_test.dart), [sao lưu sổ](../../test/money_drive_test.dart) và [JobScheduler](../../android/app/src/test/kotlin/com/trungtn87/petserve/MoneyBackupJobTest.kt).
- Khoảng 16 phút từ khi tạo nhánh đến khi hoàn tất lượt hồi quy cuối. Riêng lượt này mất 2 phút 02 giây. Chưa tính thử điện thoại và phát hành.
- Flutter 3.50.1, Dart 3.14.0. Phân tích tĩnh không phát hiện vấn đề. Kiểm tra toàn bộ app và gói MoneyFlow có đặt `Z_ACTION_PREVIEW` đến một tệp PNG, `MONEYFLOW_CAPTURE_DIR` đến thư mục ảnh và `MONEYFLOW_CAPTURE_FONT` đến một phông chữ thử.
- Ca 01I được chạy riêng giữa hai cây mã nguồn. Tạo sổ và lịch sử giả bằng bản cũ, đóng cả hai cơ sở dữ liệu, đọc lại trên bản mới và so sánh với bản ghi đối chiếu. Chạy thêm một lần sau khi đóng. Đây là thử tương thích dữ liệu trên Linux, chưa cài đè APK.
- Kotlin của tác vụ và bài kiểm tra được biên dịch độc lập. Robolectric 4.16.1, API 34 chạy với tài nguyên và manifest ứng dụng đã xử lý bằng AAPT2. Kiểm tra dịch vụ riêng tư, điều kiện mạng, lưu lịch qua khởi động, độ trễ và hủy lịch. Chưa kiểm tra tương tác giữa hai môi trường Flutter và Android trên điện thoại.

```sh
flutter analyze --no-pub
flutter test --no-pub -r expanded --concurrency=3 test packages/moneyflow/test
node --test apps_script/*.test.cjs
git diff --check
```

## Giới hạn và bước thử máy

- Nháp chỉ nằm trong RAM của từng giao diện. Android dừng hẳn tiến trình có thể làm mất nháp chưa lưu. Không ghi nháp vào lịch sử, Drive hay clipboard tự động.
- SQLite chat vẫn dùng phiên bản 5, thêm bảng cục bộ `chat_log_target` để gắn phiên với dấu nhận diện tài khoản. Phiên cũ chưa có thông tin đích được gắn với kết nối đọc được khi mở kho hoặc khi đồng bộ lần đầu. Không thể suy ra tài khoản lịch sử nếu bản cũ chưa lưu. Khi nâng cấp nên dùng đúng tài khoản Drive cũ. Z không tự sửa tệp JSONL hỏng.
- Trạng thái MoneyFlow chỉ lưu thời điểm, mã lỗi và số lần thử. Hàng chờ riêng dùng dấu nhận diện tài khoản và bản sổ, số lượt và mốc chờ. Thời gian Android thực sự chạy có thể muộn hơn khi tiết kiệm pin hoặc không có mạng.
- [ ] Dựng APK debug khi có Android SDK. Trên thiết bị thử đã được phép, mở app và cửa sổ nổi, thử thu gọn trong lúc lưu, đổi phiên, bàn phím và cỡ chữ lớn.
- [ ] Dùng dữ liệu giả và dịch vụ mô phỏng để kiểm tra lệnh hẹn lại từ Flutter đến JobScheduler, tắt tự lưu, khóa màn hình, khởi động lại, kiểm tra trạng thái khi không có mạng. Không dùng sổ, khóa hoặc Drive thật.
- [ ] Owner đánh giá trải nghiệm và quyết định nhận hoặc yêu cầu chỉnh. Chưa chuyển Đợt 02.

## Cách quay lại an toàn

Khi có dấu hiệu ghi sai, dừng riêng đường đồng bộ gặp lỗi, giữ bản gốc, sổ máy và các hàng chờ. Trước khi phát hành có thể bỏ bản thử và quay về mã nền trên nhánh sạch. Nếu đã có dữ liệu mới, giữ nguyên các tệp SQLite và các mục trạng thái. Không hạ phiên bản cơ sở dữ liệu, không gỡ ứng dụng, không lấy Drive đè lên sổ. Trước khi cho ghi lại, kiểm tra trên bản sao giả. Không cho bản cũ bỏ qua dòng hỏng rồi ghi lại tệp đang lỗi.

# MoneyFlow trong PetServe Z 1.3.2

## Mở và chuyển dữ liệu

Chọn **MoneyFlow** bên dưới nút chat nhanh trên Android. Đây là màn hình riêng của cùng APK. Nút quay lại đưa bạn về PetServe.

Sổ mở trực tiếp và có thể chụp màn hình. Dữ liệu nằm trong vùng riêng của ứng dụng dưới dạng SQLite thường. Bản sao lưu JSON cũng đọc được trực tiếp. Chỉ lưu tệp ở nơi bạn kiểm soát.

Khi cập nhật từ PetServe Z 1.3.0 cùng chữ ký, lần mở đầu tiên chuyển sổ cũ sang tệp mới và kiểm tra tính toàn vẹn trước khi dùng. Tệp cũ được giữ nguyên. Nếu thiếu khóa cũ hoặc chuyển không thành công, ứng dụng báo lỗi và không tạo sổ trống thay thế. Bản cũ sẽ không thấy giao dịch ghi sau khi chuyển.

PetServe không tự lấy sổ từ MoneyFlow độc lập. Giữ ứng dụng cũ và bản sao lưu gốc. Z chỉ liệt kê các bản do PetServe tạo trên Drive. Phiên bản này không còn giao diện nhập tệp thủ công.

## Sao lưu và khôi phục qua Z

Kết nối Google Drive trong PetServe và mở MoneyFlow. Tự động sao lưu mặc định bật. Sau thay đổi, Android chờ ít nhất 30 giây, có thể trì hoãn khi tiết kiệm pin và thử lại khi có mạng. Z bỏ qua dữ liệu không đổi. Sổ trống trên máy mới không tự ghi đè bản trên Drive. Khi hai máy có lịch sử khác nhau, Z có thể dừng sao lưu để bạn chọn bản cần giữ. Đây là sao lưu theo phiên bản, không đồng bộ hai chiều.

| Nói hoặc nhập với Z | Kết quả |
|---|---|
| Sao lưu tài chính đi | Lưu ngay và đọc lại để kiểm tra. |
| Lần cuối sao lưu khi nào? | Xem lần lưu gần nhất và so sánh sổ với Drive. |
| Kiểm tra dữ liệu tài chính | Kiểm tra bản hiện tại và trạng thái tự động. |
| Bật tự động sao lưu / Tắt tự động sao lưu | Đổi chế độ sao lưu. |
| Khôi phục tài chính | Chọn bản, xem trước số dư rồi xác nhận thay toàn bộ dữ liệu sổ. |
| Lấy lại dữ liệu hôm qua | Tìm bản ngày hôm qua theo giờ Việt Nam nếu có. |

Trên máy mới, kết nối cùng tài khoản Google rồi yêu cầu Z khôi phục. Z lưu sổ hiện có vào một bản dự phòng trước khi thay dữ liệu. Nếu bạn hủy hoặc không thể lưu bản dự phòng, sổ không thay đổi. Lần khôi phục sau có thể thay thế bản dự phòng trước đó.

Nếu bản JSON của sổ trên máy vượt 15 MB, Z báo giới hạn khi hỏi trạng thái và vẫn cho khôi phục bản nhỏ hơn từ Drive. Trước khi thay sổ, Z lưu và kiểm tra `before-restore.sqlite` trong vùng riêng của ứng dụng trên máy. Tệp này chứa toàn bộ cơ sở dữ liệu MoneyFlow, chỉ có trên máy và không hiện trong danh sách bản Drive. Z giữ nguyên `before-restore.json` trên Drive. Gỡ ứng dụng hoặc xóa dữ liệu ứng dụng sẽ làm mất bản cục bộ.

Nếu thư mục **PetServe Z** đã vào thùng rác, hãy khôi phục thư mục rồi yêu cầu sao lưu lại. Với lỗi mạng và 5xx, tác vụ nền tiếp tục dùng lịch thử lại của Android. Khi thiếu đăng nhập, thiếu quyền hoặc có xung đột, hãy kiểm tra tài khoản và sổ trên Drive trước khi thử lại.

Trong [Đợt 01](owner/ON-DINH-DU-LIEU-01.md), nếu Drive giới hạn tần suất (429), Z hẹn tối đa 3 lần thử lại tự động cho cùng bản sổ. Khoảng chờ tối thiểu lần lượt là 1, 2 và 4 phút. Khi Drive yêu cầu chờ lâu hơn, Z dùng mốc muộn hơn. Android có thể tiếp tục trì hoãn khi mất mạng hoặc tiết kiệm pin.

Dùng **Kiểm tra dữ liệu tài chính** để xem thời điểm xác nhận thành công trên máy này, lỗi gần nhất và trạng thái lần thử lại. Mốc xác nhận có thể khác giờ sửa tệp trên Drive. Khi chưa lấy được dữ liệu Drive, Z vẫn hiện thông tin đã ghi tại máy. Hết lượt thì kiểm tra tài khoản và dùng **Sao lưu tài chính đi** nếu muốn thử thủ công.

Trong `PetServe Z/MoneyFlow/`, Z quản lý `current.json`, `metadata.json` và thư mục `backups/` gồm tối đa 7 bản ngày, 12 bản tháng có thay đổi và một bản `before-restore.json`. Tệp JSON tối đa 15 MB, không có lớp mã hóa riêng. Chỉ lịch sử thay đổi sổ được sao lưu, không gồm khóa hoặc cài đặt ứng dụng. Luồng sao lưu không gửi sổ vào chat hoặc Gemini.

## Dùng với Z

Trong chat chính hoặc cửa sổ nổi, dùng bàn phím hoặc nút mic, kiểm tra văn bản rồi bấm gửi. Đặt **/moneyflow** đầu câu để giữ lệnh trong luồng tài chính kể cả khi Z chưa hiểu. Câu tự nhiên chỉ được tách khỏi chat khi khớp mẫu. Với câu khác, PetServe áp dụng luồng chat thông thường. Nhận dạng giọng nói phụ thuộc dịch vụ Android đang chọn.

| Câu thử với dữ liệu giả | Kết quả |
|---|---|
| /moneyflow ăn phở 45k | Bản nháp chi 45.000 ₫. Chọn nguồn, ngày và danh mục rồi lưu. |
| /moneyflow nhận lương 20 triệu | Bản nháp thu 20.000.000 ₫. |
| /moneyflow cho Nam vay 2 triệu | Bản nháp cho vay. Chọn đúng tài khoản phải thu. |
| /moneyflow còn bao nhiêu tiền trong ví | Mở Nguồn tiền. |
| /moneyflow phân tích tháng này | Xem tổng thu, chi và chênh lệch từ sổ. |
| /moneyflow nhắc trả thẻ ngày 20 | Xác nhận một lời nhắc lúc 9 giờ Việt Nam vào ngày 20 sắp tới. Lịch thủ công mới thay lịch thủ công cũ. |

Chưa bấm lưu thì giao dịch mới chưa vào sổ. Với khoản định kỳ đã bật tự động, ứng dụng xử lý kỳ đến hạn khi mở sổ hoặc làm mới. Trong **Cài đặt → Kế hoạch và phân tích** có ngân sách, mục tiêu tiết kiệm, tài sản và lịch tài chính. Thông báo dùng chung công tắc nhắc hạn. Cảnh báo ngân sách xuất hiện khi làm mới ở mức 80% và 100%. Tắt nhắc hạn để ngừng thông báo tài chính.

Chỉ nút **Gợi ý từ Gemini** tại trang phân tích mới gửi xu hướng tổng quát sau khi bạn xác nhận từng lần. Nội dung tài chính gửi đi là một trong ba câu “Chi cao hơn thu”, “Chi bằng thu”, “Chi thấp hơn thu”. Không gửi tên, số tiền, thời điểm, số tài khoản hoặc ghi chú từ sổ. Việc gọi Gemini có thể tính phí. Khóa API dùng cấu hình PetServe.

## Nhắc Lịch tài chính và xem hạn trong Việc

Trong **Cài đặt → Nhắc hạn công nợ**, bật **Nhắc trước hạn và cảnh báo ngân sách** và cho phép thông báo trên Android. Công tắc mặc định tắt. Trong **Cài đặt → Kế hoạch và phân tích → Lịch tài chính**, mỗi lịch đang hoạt động có bốn lựa chọn **Nhắc trước**.

| Lựa chọn | Kỳ mẫu ngày 20 |
|---|---|
| Không nhắc | Không hẹn thông báo |
| Đúng ngày | Ngày 20 |
| Trước 1 ngày và đúng ngày | Ngày 19 và 20 |
| Trước 3 ngày và đúng ngày | Ngày 17 và 20 |

**Chu kỳ Ngày** chỉ nhắc một lần vào đúng ngày, kể cả khi chọn nhắc trước 1 hoặc 3 ngày. **Không nhắc** vẫn tắt nhắc cho mục đó. Khi đổi sang chu kỳ khác, lựa chọn nhắc trước đã lưu lại có hiệu lực.

Mục mới mặc định nhắc trước 1 ngày và đúng ngày. Với mục cũ chưa có lựa chọn mới, MoneyFlow dựa vào số ngày nhắc trước đã lưu. Số 0 tương ứng với đúng ngày, 1–2 tương ứng với trước 1 ngày và đúng ngày, từ 3 trở lên tương ứng với trước 3 ngày và đúng ngày.

Giờ hẹn là **09:00 giờ Việt Nam** trên kênh **Nhắc lịch tài chính**. Nếu máy không cho hẹn chính xác, Android nhắc gần giờ. Tắt **Hiện chi tiết trong thông báo** để ẩn tên và ngày của kỳ trên thông báo. Tắt công tắc nhắc chung để hủy các lần hẹn MoneyFlow và ngừng cảnh báo ngân sách. Tắt nhắc không thay đổi tùy chọn tự ghi giao dịch.

Android giữ tác vụ quét khoảng mỗi 24 giờ qua khởi động lại. Giờ chạy tác vụ tùy hệ thống. MoneyFlow tính trước các kỳ trong 61 ngày và giữ 50 lần hẹn gần nhất chung với công nợ và ngày thủ công. Tác vụ không cần mạng, không chạy `generateDue` và không ghi giao dịch. Các mốc nhắc lãi 1/3/7 ngày, đáo hạn 7/15/30 ngày, nhắc quá hạn và lệnh `/moneyflow nhắc trả thẻ ngày 20` vẫn dùng luồng cũ.

Trong **Việc**, **Hôm nay** hiện hạn hôm nay theo giờ Việt Nam, **Sắp tới** hiện hạn từ ngày mai đến hết ngày thứ 7. Câu “Hôm nay còn việc gì?” hiện cả hai nhóm hạn trên thẻ trong app và Z nổi. Mỗi kỳ chỉ có một dòng **MoneyFlow**, kể cả khi tắt nhắc hoặc chọn **Không nhắc**. Chạm dòng để mở **Công nợ**, **Lịch tài chính** hoặc mục **Nhắc hạn công nợ** cho ngày thủ công. Dòng **Nhắc MoneyFlow đang tắt** có nút **Cài đặt** mở sẵn mục này. Nếu thấy **Chưa đọc được MoneyFlow**, hãy tải lại danh sách.

Z chỉ đọc sổ trên máy, không chép hạn vào `z_tasks.db`, không hẹn thêm và không đưa các dòng này vào nhật ký chat đồng bộ hay gửi cho AI. [Checklist thử máy](owner/V1.4.md#nhắc-moneyflow-và-xem-hạn-trong-việc).

## Kỹ thuật và kiểm tra

Mã di động tích hợp từ trungtn87/moneyflow tại b93e7a2 nằm trong `packages/moneyflow`. Bản tích hợp đã bỏ OTP, kết nối Worker và Neon. Repo gốc và tài nguyên dịch vụ cũ được giữ nguyên. Z dùng quyền Google Drive `drive.file` của PetServe. Cần cùng dự án OAuth và cấu hình SHA-1 của chứng chỉ ký Android phù hợp.

```sh
flutter pub get --enforce-lockfile
flutter analyze
flutter test test/money_drive_test.dart test/money_command_test.dart test/google_drive_test.dart test/mini_chat_regressions_test.dart packages/moneyflow/test
flutter build apk --debug --target-platform android-arm64
```

Kiểm thử dùng Drive giả và sổ giả. Chưa thử tài khoản Google thật hoặc điện thoại thật. Trước khi phát hành, thử đăng nhập, chuyển nền, mất mạng, khởi động lại, lệnh giọng nói và khôi phục trên thiết bị khác bằng dữ liệu thử. Đối chiếu số dư và công nợ. Không gỡ bản đang chứa dữ liệu để cài bản debug.

Bản 1.3.2+4017 đạt phân tích Flutter và 79 bài kiểm thử liên quan qua hai lượt chạy. APK debug ARM64 cùng chứng chỉ bản debug 1.3.1+4016. Manifest có dịch vụ sao lưu nền, không có widget tài chính hoặc quyền sinh trắc học.

### Sao lưu Drive và sổ lớn

- [x] Đợt 01 · 01G–01H. Đã thử bằng Drive giả và đồng hồ giả, gồm khởi động lại, 429 liên tiếp, giới hạn thời gian của máy chủ, tắt tự lưu, đổi tài khoản, 403, xung đột và mất phản hồi sau ghi.
- [ ] Kiểm tra giao tiếp giữa Flutter và dịch vụ Android trên thiết bị thử, gồm bật/tắt trong khi chờ và khởi động lại. Xem [checklist Đợt 01](owner/ON-DINH-DU-LIEU-01.md).

- [x] Với Drive giả, thư mục gốc trong thùng rác chặn mọi thao tác ghi. Kiểm tra tín hiệu thử lại gửi cho Android khi gặp lỗi mạng, 5xx, thiếu đăng nhập, xung đột và sai định dạng. Lần sao lưu đầu chỉ tải lại `current.json` để xác minh.
- [x] Với sổ SQLite mẫu vượt 15 MB, kiểm tra trạng thái, chặn ghi lên Drive, giữ sổ khi lưu dự phòng thất bại và khôi phục bản nhỏ khi lưu thành công. Mở lại bản cục bộ và đối chiếu số dư cùng dữ liệu lớn. `flutter test test/money_drive_test.dart` đạt 15/15.
- [ ] Trên Android với dữ liệu thử, kiểm tra tác vụ nền khi mất mạng và khi chưa đăng nhập. Thử xem trước, hủy và khôi phục sổ lớn rồi đối chiếu số dư.

### Ghi sổ trong lúc sao lưu

- [x] Mở hai kết nối cùng tệp để ghi và sao lưu. Mở bốn kết nối cùng nâng cấp sổ mẫu, kiểm tra bản dự phòng vẫn đọc được ở phiên bản cũ. Nhóm `plain_store_test.dart` đạt 80/80 lượt qua 20 vòng trên Windows.
- [x] Với Drive giả, kiểm tra trạng thái, liệt kê và xem trước khi có khóa ghi. Chỉ tác vụ giữ đúng khóa mới được gia hạn hoặc nhả khóa. Sau 60 giây kể từ lần gia hạn cuối, tác vụ khác có thể sao lưu.
- [ ] Trên Android với sổ mẫu, ghi từ Z khi MoneyFlow đang mở và sao lưu nền đang chạy. Dừng tác vụ nền, hỏi trạng thái ngay rồi yêu cầu sao lưu sau một phút. Đối chiếu số dư và kiểm tra mỗi giao dịch chỉ xuất hiện một lần.

### Giữ dấu âm khi sửa giao dịch

- [x] Với sổ thử có số dư ban đầu bằng 0, điều chỉnh số dư hoặc định giá tài sản giảm 500.000 ₫. Chỉ sửa ghi chú hoặc ngày rồi lưu, số dư vẫn là −500.000 ₫. Đổi số tiền thành −750.000 ₫ cũng lưu đúng. Hộp thoại từ chối số 0 và khoản thu âm. `flutter analyze` không báo lỗi và `flutter test packages/moneyflow/test` đạt 67/67 bài với chế độ chụp màn hình đã bật.
- [ ] Thử trên điện thoại với sổ mẫu. Mở từng giao dịch giảm, kiểm tra dấu âm, sửa ghi chú rồi lưu và đối chiếu số dư.

### Sửa ngày bắt đầu tính lãi

- [x] Tạo khoản vay mẫu 500 triệu đồng ngày 01/12/2026, lãi 6%/năm theo kỳ tháng. Giữ nguyên gốc, đổi **Bắt đầu tính lãi** sang 01/11/2026 và kỳ đầu sang 01/12/2026. Lãi kỳ đầu là 2.500.000 ₫ cả sau khi khôi phục sổ. Công thức tính lãi giữ nguyên.
- [x] Kiểm tra thông báo và giữ nguyên sổ khi ngày mới nằm sau lần trả nợ hoặc khi phải dời một giao dịch giải ngân thực tế. Khoản gia hạn giữ ngày bắt đầu là ngày đáo hạn cũ. Khi lập lại dư nợ đầu kỳ, ưu tiên ngày vừa chọn. `flutter analyze` không báo lỗi, `edit_loan_test.dart` và `debt_test.dart` đạt 28/28 ca.
- [ ] Trên điện thoại, thử lại với sổ mẫu, mở lại khoản vay và đối chiếu ngày đầu kỳ, dư nợ và lãi kỳ đầu.

### Sửa hoặc hủy giao dịch công nợ

- [x] Vay 10 triệu đồng rồi trả đủ. Hủy giao dịch vay hoặc sửa số tiền đã trả lên 15 triệu đồng đều gây `StateError`. Dư nợ vẫn bằng 0, tiền mặt, lịch sử và dữ liệu sao lưu không đổi. Đã kiểm tra cả chiều cho vay và thu hồi.
- [x] Với số dư cũ đã âm, chỉ cho phép giữ nguyên hoặc tăng số dư. `flutter analyze` không báo lỗi, `debt_test.dart` và `finance_test.dart` đạt 25/25 ca.
- [ ] Thử hai thao tác trên điện thoại với sổ mẫu, kiểm tra thông báo và mở lại sổ để đối chiếu dư nợ.

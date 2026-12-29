# Đợt 04 · Bộ nhớ của Z

**29/12/2026 · [Kế hoạch 1.3](KE-HOACH-1.3.md) · Nền ban đầu 2.42.0+4084, tích hợp trên 2.43.0+4085**

Nhánh `feat/z-memory-1-3` đã kiểm tra với dữ liệu giả, sau đó tích hợp theo yêu cầu của Owner. Chưa thử máy thật hay Drive thật. Chờ Owner nghiệm thu, dừng trước 05.

## Dùng hằng ngày và đổi máy

1. **Cài đặt → Bộ nhớ Drive → Bộ nhớ của Z.** Z lưu ngay tại kho gốc của từng tính năng. Khi đã kết nối Google Drive, app chính kiểm tra lúc mở, lúc quay lại và mỗi 3 phút trong lúc sử dụng. Thay đổi từ Z nổi khi app chính đóng sẽ được kiểm tra khi mở lại. Mất mạng không cản việc lưu trên máy.
2. **Đồng bộ ngay** kiểm tra năm nhóm mới. Khi máy không có thay đổi và lần trước đã khớp, lượt tự động bỏ qua ghi. Bật công tắc ghi chú riêng và đặt mật khẩu nếu muốn lưu nhóm này. Có thể tạm dừng cả năm nhóm.
3. **Trước khi đổi máy**, mở lại app cũ khi có mạng, kiểm tra thời điểm từng nhóm và chờ xử lý hết mục đang chờ. Kiểm tra riêng Z def, Sức khỏe, MoneyFlow, nhật ký chat và ghi nhớ hiện có. Các kho này giữ lịch lưu, lệnh xóa và cách khôi phục riêng.
4. Trên máy mới, đăng nhập đúng tài khoản và mở **Xem bản lưu** bên cạnh từng nhóm. Xem số mục và thời gian, chọn **Bản mới nhất** hoặc **Bản liền trước**, đọc cảnh báo rồi chọn **Chép về**. Chọn **Hủy** để giữ nguyên. Kiểm tra lịch và quyền trước khi bật lại báo thức. Giữ máy cũ cho tới khi đã đối chiếu xong.

## Dữ liệu và cách bảo vệ

| Phần | Lưu và khôi phục | Bằng chứng kỹ thuật |
|---|---|---|
| 04A · Z def | So tiến trình máy, bản hiện tại và lần xác nhận gần nhất trước khi ghi cả ngày, tháng và hiện tại. Giữ 7 ngày, 12 tháng và bản an toàn trước khi thay. | Máy mới chơi trước, máy cũ có mốc cũ, mất phản hồi, trùng tên, mất tệp hiện tại còn lịch sử và đặt lại game. Khi xung đột, cả ba bản Drive giữ nguyên. |
| 04B · Sức khỏe | Có thể chép chuyến khi thiếu GPX rồi bổ sung đúng đường đi trong lần sau. Chỉ thêm khi khớp thông số chuyến đã kết thúc và máy chưa có điểm nào. | Lặp lại không thêm điểm trùng. Bỏ qua chuyến khác và lệnh xóa đang chờ. Lỗi giữa giao dịch hoàn tác điểm đã ghi và giữ tổng quãng đường. |
| 04C · Báo thức | Giờ, nhãn, ngày lặp, trạng thái và lựa chọn nhiệm vụ. Chỉ nhập vào kho trống, luôn tắt lịch vừa lấy. | Chặn trùng mã, giữ lựa chọn nhiệm vụ, không chép phiên đang reo hoặc thay lịch cũ. |
| 04C · Việc và lịch nhắc | Tiêu đề, nội dung, hạn, trạng thái, lịch âm hoặc dương, múi giờ và các lượt nhắc. Đăng ký lại sau xác nhận. | Thử lịch âm, lỗi giữa giao dịch, dữ liệu cũ chờ chuyển và cảnh báo thiếu quyền. Bỏ trạng thái chuông đang chạy, dùng chế độ khôi phục của Android. |
| 04D · Từ vựng | Mã từ, số lượt, lần học gần nhất, câu đã học và câu sửa nếu có. | Chép sang cơ sở dữ liệu trống, không cộng lượt khi chép lại. Trùng mã hủy cả giao dịch. |
| 04E · Cài đặt | Giao diện, menu pet, hiển thị Hôm nay, ngôn ngữ, tốc độ giọng đọc và mục tiêu bước chân. | Kiểm tra từng khóa. Từ chối giá trị xung đột hoặc khóa ngoài danh sách. Mở lại Z sau khi chép. |
| 04F · Ghi chú riêng | Mặc định chỉ trên máy. Khi bật, mã hóa trước khi gửi. Dùng lại mật khẩu để mở trên máy mới. | Kiểm tra nội dung HTTP giả, sai mật khẩu, sửa bản mã, tắt và mở lại. Không thấy nội dung rõ hay mật khẩu trong dữ liệu gửi. |
| 04G · Màn chung | Hiện trạng thái từng nhóm, thời điểm xác nhận, thông báo lỗi và đường vào các kho cũ. | Thử mất mạng, đổi tài khoản, lỗi sau ghi, khởi động lại, dữ liệu thay đổi sau khi xem, hủy và xác nhận ở 360 × 720, chữ 130%, sáng và tối. |

## Chi phí và giới hạn

- **Không gọi API AI trong phần mới.** Dùng SQLite, kho khóa và kết nối Drive hiện có với quyền `drive.file`. Chi phí phát sinh có thể gồm lưu lượng mạng và dung lượng Drive. Chưa đo pin hoặc chi phí trên tài khoản thật.
- Năm tệp `z-<nhóm>.v1.json` trong `PetServe Z/memory`, mỗi tệp tối đa 16 MiB gồm cả bản trước. Thay đổi một mục có thể cần gửi lại cả nhóm. Không gửi bản trống đè bản cũ. Vì vậy, xóa hết trên máy hoặc tắt sao lưu **không xóa bản đã lưu trên Drive**. Bản liền trước cũng có thể còn nội dung đã xóa.
- Nhãn báo thức, chi tiết công việc, câu học và cài đặt trên Drive không có lớp mã hóa riêng của Z. Ghi chú riêng dùng AES-256-GCM và khóa dẫn xuất bằng PBKDF2-HMAC-SHA256 với 600.000 vòng, salt ngẫu nhiên. Chỉ lưu khóa dẫn xuất trong kho bảo mật trên máy. Quên mật khẩu có thể mất quyền đọc bản sao. Tắt riêng nhóm ghi chú sẽ bỏ khóa trên máy, giữ nguyên sổ và bản mã.
- Năm nhóm mới không lấy khóa API, token, bản nháp, mẫu giọng, quyền mic, thông tin ghép nối, lệnh đang chạy, chat sức khỏe hoặc phiên chuông. Ghi chú tại máy vẫn nằm trong vùng riêng của ứng dụng như trước.
- Khi đổi tài khoản hoặc thư mục, thiếu tệp đã xác nhận, gặp tên trùng hay bản hỏng, Z dừng phần bị ảnh hưởng. Có dấu kiểm tra nội dung, đọc lại sau khi ghi và kiểm tra cả hai đầu trước khi chép. Máy có dữ liệu khác sẽ không tự gộp. Thiết kế dành cho đổi máy lần lượt, chưa bảo đảm hai máy ghi cùng lúc.

## Kết quả kiểm tra trước khi tích hợp

| Hạng mục | Kết quả |
|---|---|
| Flutter và MoneyFlow | 1.183/1.183 đạt trong 1 phút 44 giây ở lần chạy cuối. Trong đó có 33 bài về bộ nhớ, Drive game và chép sức khỏe. Hai bài giao diện được chạy lại sau khi dùng phông của app và cuộn tới nút. |
| Kotlin và Android mô phỏng | 15/15 qua Robolectric API 34 trên JVM, gồm 9 bài dịch vụ báo thức, 3 bài lịch và công việc, 3 bài sức khỏe. Dùng lớp thay thế cho các thành phần ngoài phạm vi. Chưa kiểm tra đầy đủ bản đóng gói Android. |
| Z def và Z mini | 3/3 bài chọn theo nội dung bản lưu và Drive trong gói game. 7/7 bài Z mini. |
| Apps Script | 17/17 bài dùng dữ liệu giả. Không triển khai dịch vụ. |
| Z Desk | Theo giờ Việt Nam đạt 139 bài, 3 bài PowerShell chỉ chạy trên Windows được bỏ qua. Lần chạy UTC có 1 lỗi ở bài cổng thông báo trong giờ yên lặng. Bản sửa riêng của main ở `92079b0` chưa thuộc nhánh này. |
| Phân tích và đóng gói | `flutter analyze` không có vấn đề. Dựng được Flutter bundle debug cho Linux. `flutter build apk --debug --no-pub` dừng vì thiếu Android SDK. Chưa cài hoặc phát hành APK. |

Các bài chính nằm trong [bộ nhớ](../../test/z_memory_test.dart), [Drive game](../../test/z_def_drive_test.dart), [GPX](../../test/health_restore_test.dart), [lịch và việc Android](../../android/app/src/test/kotlin/com/trungtn87/petserve/tasks/TaskArchiveTest.kt) và [giao dịch GPS](../../android/app/src/test/kotlin/com/trungtn87/petserve/health/HealthRestoreTest.kt).

## Trạng thái và cách quay lại

- [x] Triển khai 04A–04G và kiểm tra trên kho thử. Không thay lược đồ các kho gốc hoặc thêm quyền Android.
- [x] Đợt 01 và 02 trên cùng nhánh. Đợt 03 tiếp tục hoãn hai tính năng dịch và rút gọn ít dùng.
- [x] Đối chiếu phần đếm bước, Z Desk, giọng nói V4 và chat nổi. Kiểm tra lại điều kiện không tự gọi AI và thử khôi phục sức khỏe trên bản tích hợp.
- [ ] Khi được phép thử thiết bị, dùng dữ liệu mẫu để kiểm tra nâng cấp tại chỗ, mất mạng, khóa máy, khởi động lại, đổi máy tuần tự, quyền báo thức chính xác và quyền thông báo.
- [ ] Owner xác nhận trải nghiệm. Chưa chuyển sang 05 hoặc 06.

## Tích hợp cùng main ngày 29/12/2026

Đã xử lý cả sáu xung đột giữa `74fc9c0` và `4241294`. Giữ hướng dẫn và quyết định của hai nhánh. Giữ nhãn phiên bản 2.43.0+4085.

- **Sức khỏe.** Lịch sử bước theo ngày vẫn ở Google Sheets. Đọc tệp bước cũ không sửa tệp. Khôi phục giấc ngủ và chuyến đạp vẫn báo số đường GPS bổ sung, xung đột và lệnh xóa đang chờ.
- **Giọng nói.** Giữ V4 nói liền, ngắt lời, đọc lịch và dời một việc sau xác nhận. Lệnh giọng nói không chuyển sang AI trên PC. Z giữ dữ liệu tại chỗ khi chưa nhận diện được yêu cầu.
- **Z Desk 0.6.** Bấm Máy tính trong Chat → Trợ lý Z Desk · Báo cáo. Sổ việc AI có công cụ vẫn tạm dừng. Mở báo cáo và xem trước không gửi nội dung cho AI. Chỉ gọi khi bấm gợi ý hoặc chủ động giao, sửa, giao lại báo cáo. Kiểm tra nháp Chat và báo cáo độc lập, không gửi lại sau khởi động, giữ mã yêu cầu khi thử lại.
- **Kiểm tra tích hợp.** Flutter và MoneyFlow đạt 1.226/1.226 bài. Phân tích Flutter không có lỗi hay cảnh báo. Đã dựng Flutter bundle debug trên Linux. Apps Script đạt 17/17. Z Desk đạt 153 bài theo UTC, bỏ qua 3 bài PowerShell dành cho Windows. Kotlin và Android đạt 25/25 bài chọn lọc trên JVM, dùng Robolectric API 34 với các thành phần ngoài phạm vi được mô phỏng. Gồm 6 bài giọng nói, 6 bài sức khỏe, 12 bài báo thức và việc, 1 bài MoneyFlow. Chưa có Android SDK cục bộ để dựng APK hoặc thử thiết bị. Chưa thử trên Drive thật.

**Nếu cần dừng**, tắt **Tự lưu các nhóm bên dưới**, giữ máy cũ, kiểm tra lại đúng tài khoản và thư mục. Công tắc này không dừng các kho có sẵn. Không xóa tệp trên Drive hay gỡ app để giải quyết xung đột. Nếu phải hoàn tác mã, dùng bản cập nhật tương thích với dữ liệu và chữ ký hiện tại, giữ các kho trên máy và bản Drive để đối chiếu.

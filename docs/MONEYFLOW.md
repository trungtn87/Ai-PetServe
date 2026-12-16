# MoneyFlow trong PetServe Z 1.3.1

## Mở và chuyển dữ liệu

Chọn **MoneyFlow** bên dưới nút chat nhanh trên Android. Đây là màn hình riêng của cùng APK. Nút quay lại đưa bạn về PetServe.

Sổ mở trực tiếp và có thể chụp màn hình. Dữ liệu nằm trong vùng riêng của ứng dụng dưới dạng SQLite thường. Bản sao lưu JSON cũng đọc được trực tiếp. Chỉ lưu tệp ở nơi bạn kiểm soát.

Khi cập nhật từ PetServe Z 1.3.0 cùng chữ ký, lần mở đầu tiên chuyển sổ cũ sang tệp mới và kiểm tra tính toàn vẹn trước khi dùng. Tệp cũ được giữ nguyên. Nếu thiếu khóa cũ hoặc chuyển không thành công, ứng dụng báo lỗi và không tạo sổ trống thay thế. Bản cũ sẽ không thấy giao dịch ghi sau khi chuyển.

PetServe có vùng lưu trữ riêng. Ứng dụng không tự lấy sổ, PIN hay khóa từ bản MoneyFlow độc lập. Giữ ứng dụng cũ và bản sao lưu gốc. Nếu đã có tệp sao lưu, chọn **Cài đặt → Sao lưu và khôi phục → Khôi phục từ file**, chọn tệp, nhập mật khẩu nếu có và kiểm tra số thay đổi trước khi xác nhận. Đối chiếu từng số dư, công nợ và tổng thu chi trước khi dùng sổ mới. Nếu bản cũ không có nút xuất và chưa có tệp, giữ nguyên ứng dụng cũ. Không gỡ hoặc xóa dữ liệu.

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

## Kỹ thuật và kiểm tra

Nguồn ứng dụng di động từ trungtn87/moneyflow ở b93e7a2 nằm tại `packages/moneyflow`. Worker, Neon và các migration vẫn do repo gốc quản lý. Mặc định không kết nối máy chủ. Chỉ cấu hình biến GitHub Actions `MONEYFLOW_API_URL` hoặc `--dart-define=MONEYFLOW_API_URL=...` khi có endpoint HTTPS đã duyệt. Không đưa dữ liệu thật vào QA. Kiểm thử Flutter chạy từ thư mục gốc của PetServe.

```sh
flutter pub get --enforce-lockfile
flutter analyze
flutter test test packages/moneyflow/test
flutter build apk --debug --target-platform android-arm64
```

Trên máy thử, kiểm tra mở lạnh, mở từ overlay, chuyển nền, từ chối quyền, khôi phục sai mật khẩu, tắt mạng, khởi động lại và báo thức Z. APK debug ký khác bản cài chính. Dùng máy thử riêng, không gỡ PetServe đang chứa dữ liệu. Để quay lại trước khi phát hành, dùng nhánh cũ. Nếu đã ghi thêm dữ liệu tài chính, sao lưu JSON và kiểm tra tệp trước khi đổi bản.

## Trạng thái kiểm tra 1.3.1

- Phân tích Flutter đạt. 64 bài kiểm thử MoneyFlow, lệnh tài chính và chat nhanh đạt với dữ liệu giả, gồm mở trực tiếp khi máy còn cấu hình PIN cũ, khôi phục sổ cũ, thiếu khóa chuyển đổi và đọc sổ mới không cần khóa.
- Đã xác minh APK debug ARM64 1.3.1+4016 cùng chứng chỉ bản debug 1.3.0+4015. Manifest không còn widget tài chính và quyền sinh trắc học hay vân tay.
- Chưa cài thử trên điện thoại thật. Cần đối chiếu số dư và kiểm tra chuyển nền, chụp màn hình, thông báo sau cập nhật. Chưa phát hành.

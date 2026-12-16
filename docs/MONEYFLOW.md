# MoneyFlow trong PetServe Z 1.3.0

## Mở và chuyển dữ liệu

Chọn **MoneyFlow** bên dưới nút chat nhanh trên Android. Đây là màn hình riêng của cùng APK. Nút quay lại đưa bạn về PetServe. Trong Cài đặt MoneyFlow, thiết lập PIN và tùy chọn sinh trắc học. Widget có nút Thu và Chi, mặc định ẩn số dư. Android chặn chụp màn hình tài chính.

PetServe có vùng lưu trữ riêng. Ứng dụng không tự lấy sổ, PIN hay khóa từ bản MoneyFlow độc lập. Giữ ứng dụng cũ và bản sao lưu gốc. Nếu đã có tệp sao lưu, chọn **Cài đặt → Sao lưu và khôi phục → Khôi phục từ file**, chọn tệp, nhập mật khẩu nếu có và kiểm tra số thay đổi trước khi xác nhận. Đối chiếu từng số dư, công nợ và tổng thu chi trước khi dùng sổ mới. Nếu bản cũ không có nút xuất và chưa có tệp, giữ nguyên ứng dụng cũ. Không gỡ hoặc xóa dữ liệu.

## Dùng với Z

Trong chat chính hoặc cửa sổ nổi, dùng bàn phím hoặc nút mic, kiểm tra văn bản rồi bấm gửi. Đặt **/moneyflow** đầu câu để giữ lệnh trong luồng tài chính kể cả khi Z chưa hiểu. Câu tự nhiên chỉ được tách khỏi chat khi khớp mẫu. Với câu khác, PetServe áp dụng luồng chat thông thường. Nhận dạng giọng nói phụ thuộc dịch vụ Android đang chọn.

| Câu thử với dữ liệu giả | Kết quả sau khi mở khóa |
|---|---|
| /moneyflow ăn phở 45k | Bản nháp chi 45.000 ₫. Chọn nguồn, ngày và danh mục rồi lưu. |
| /moneyflow nhận lương 20 triệu | Bản nháp thu 20.000.000 ₫. |
| /moneyflow cho Nam vay 2 triệu | Bản nháp cho vay. Chọn đúng tài khoản phải thu. |
| /moneyflow còn bao nhiêu tiền trong ví | Mở Nguồn tiền. |
| /moneyflow phân tích tháng này | Xem tổng thu, chi và chênh lệch từ sổ. |
| /moneyflow nhắc trả thẻ ngày 20 | Xác nhận một lời nhắc lúc 9 giờ Việt Nam vào ngày 20 sắp tới. Lịch thủ công mới thay lịch thủ công cũ. |

Chưa bấm lưu thì giao dịch mới chưa vào sổ. Với khoản định kỳ đã bật tự động, ứng dụng xử lý kỳ đến hạn khi mở khóa hoặc làm mới. Trong **Cài đặt → Kế hoạch và phân tích** có ngân sách, mục tiêu tiết kiệm, tài sản và lịch tài chính. Thông báo dùng chung công tắc nhắc hạn. Cảnh báo ngân sách xuất hiện khi làm mới ở mức 80% và 100%. Tắt nhắc hạn để ngừng thông báo tài chính.

Chỉ nút **Gợi ý từ Gemini** tại trang phân tích mới gửi xu hướng tổng quát sau khi bạn xác nhận từng lần. Nội dung tài chính gửi đi là một trong ba câu “Chi cao hơn thu”, “Chi bằng thu”, “Chi thấp hơn thu”. Không gửi tên, số tiền, thời điểm, số tài khoản hoặc ghi chú từ sổ. Việc gọi Gemini có thể tính phí. Khóa API dùng cấu hình PetServe.

## Kỹ thuật và kiểm tra

Nguồn ứng dụng di động từ trungtn87/moneyflow ở b93e7a2 nằm tại `packages/moneyflow`. Worker, Neon và các migration vẫn do repo gốc quản lý. Mặc định không kết nối máy chủ. Chỉ cấu hình biến GitHub Actions `MONEYFLOW_API_URL` hoặc `--dart-define=MONEYFLOW_API_URL=...` khi có endpoint HTTPS đã duyệt. Không đưa dữ liệu thật vào QA. Kiểm thử Flutter chạy từ thư mục gốc của PetServe.

```sh
flutter pub get --enforce-lockfile
flutter analyze
flutter test test packages/moneyflow/test
flutter build apk --debug --target-platform android-arm64
```

Trên máy thử, kiểm tra mở lạnh, mở từ overlay và widget khi khóa PIN, chuyển nền, từ chối quyền, khôi phục sai mật khẩu, tắt mạng, khởi động lại và báo thức Z. APK debug ký khác bản cài chính. Dùng máy thử riêng, không gỡ PetServe đang chứa dữ liệu. Để quay lại trước khi phát hành, dùng nhánh cũ. Nếu đã ghi thêm dữ liệu tài chính, sao lưu mã hóa và kiểm tra tệp trước khi đổi bản.

## Trạng thái kiểm tra

- [x] Giai đoạn 1 đã ghép ứng dụng và kiểm tra sổ, báo cáo, mã hóa, khôi phục bằng dữ liệu giả. Đã dựng 11 màn hình thử.
- [x] Giai đoạn 2 đã thử gửi lệnh qua giao diện chat, kiểm tra không lưu lịch sử, không gọi AI và không ghi sổ khi chưa xác nhận. Bài thử với cầu nối Android mô phỏng chặn lệnh lúc có PIN.
- [x] Giai đoạn 3 đã kiểm tra mẫu câu, chọn ngày cuối tháng, hủy hoặc cho phép gửi xu hướng và tính ngân sách. Lệnh dùng chung bản chép từ mic và văn bản gõ.
- [ ] Giai đoạn 4 đã qua phân tích tĩnh, kiểm tra lockfile và hai tệp thử Apps Script. Flutter đạt 250/252. Hai bài so ảnh danh sách và màn hình chuông báo thức cũng trượt trên cf392c5 với Flutter 3.50.1. SHA-256 từng ảnh dựng lại giống hệt giữa hai bản. Giữ nguyên ảnh chuẩn.
- [ ] Chờ kiểm tra thiết bị cho widget, mic, PIN, sinh trắc học, thông báo, nền và báo thức. Chưa thử dữ liệu thật, OTP, máy chủ đồng bộ hoặc Gemini thật. Chưa có nghiệm thu của Owner.
- [x] Đã build APK debug ARM64 1.3.0+4015. Xác minh chữ ký APK v2, mã gói com.trungtn87.petserve, MoneyActivity, MoneyFlowWidget, tài nguyên và libsqlcipher.so. Bản ký bằng chứng chỉ cũ của Owner cần chạy workflow trên main có khóa ký tương ứng.

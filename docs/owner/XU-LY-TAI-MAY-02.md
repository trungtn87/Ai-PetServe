# Đợt 02 · Z xử lý lệnh trên máy

**Kế hoạch 1.2 · 28/12/2026 · Nền 2.42.0+4084, `a3c16bd` và [Đợt 01](ON-DINH-DU-LIEU-01.md)**

Đã triển khai 02A–02D trên nhánh cục bộ `feat/phase-02-local`. Chờ thử Android, Windows và Owner nghiệm thu. Đợt 03 tiếp tục hoãn. Chưa triển khai Đợt 04.

**Cập nhật 2.53.0.** Chat, giọng nói và câu hỏi sức khỏe gọi AI trở lại theo [chia việc ba ngả](BA-NGA.md). Lệnh tại máy, MoneyFlow, báo thức và việc có công cụ trên PC giữ như dưới đây.

## Khi sử dụng

- **02A · Chat và Z nổi.** “Đếm ngược 2 phút” khởi động bộ đếm. “Nhắc mua giấy” cần chọn giờ. “Đặt báo thức” mở biểu mẫu để chọn giờ và ngày lặp. Z chỉ ghi lịch khi người dùng xác nhận. Ghi chú riêng được tách trước khi ghi chat.
- **Khi câu có nhiều phần**, Z cho chọn bước đã hiểu. Với “Đếm ngược 10 phút và phân tích chuyên sâu bài viết”, bộ đếm chờ xác nhận và phần phân tích không được chọn. Khi chỉ yêu cầu dịch, rút gọn, phân tích sâu hoặc gửi câu lạ, nội dung ở lại ô nhập để sửa. Nháp chỉ ở bộ nhớ tạm và có thể mất khi Android dừng hẳn ứng dụng. Muốn phân tích sâu, người dùng tự mở ứng dụng AI trên điện thoại và chọn nội dung cần đưa vào đó.
- **02B · Sức khỏe và MoneyFlow.** Z trả số tổng, trung bình, mức độ đầy đủ và hướng dẫn khi thiếu quyền. Câu hỏi và câu trả lời sức khỏe vẫn là tin riêng. MoneyFlow giữ báo cáo và gợi ý theo quy tắc, bỏ nút xin ý kiến Gemini. Giữ công thức tính, số dư và cơ chế sao lưu.
- **02C · Báo thức và cấu hình.** Nhấn làm nhiệm vụ để gõ từ tiếng Anh và giải hai phép tính ngay. Bỏ chấm câu tự do. Lịch chỉ đổ chuông, thời gian tạm im, thoát khẩn cấp và lịch sử học vẫn dùng được. Thử khóa, tải danh sách model và phiên dịch trực tuyến đều tạm tắt. Khóa và cấu hình cũ vẫn còn.
- **02D · Z Desk.** Xem được việc cũ và có thể chủ động dừng việc chưa xong. Z Desk từ chối việc AI mới, không chạy lại việc cũ hoặc duyệt tiếp bước đang chờ. Giữ ghép nối, chuyển tệp, điều khiển trực tiếp và xác nhận lệnh nguồn.

## Chi phí và giới hạn dữ liệu

**0 yêu cầu AI trong 80 lượt thử.** Không thêm dịch vụ trả phí, quyền Android, nơi nhận dữ liệu hoặc thay đổi cấu trúc kho lưu. Hai giao diện dùng chung bộ xử lý. Cấu hình dự phòng không thể kích hoạt lại Gemini hoặc Claude. Mã kết nối cũ còn trong dự án để bảo toàn cấu hình và kiểm thử riêng bằng máy chủ giả.

Các luồng đã chuyển sang xử lý tại máy dự kiến không phát sinh phí API AI tạo sinh. Chưa có hóa đơn để ước tính khoản tiết kiệm hằng tháng. Sao lưu Drive được phép, dịch vụ giọng nói của hệ thống, thao tác PC trực tiếp và ứng dụng AI do người dùng mở riêng vẫn có thể dùng mạng. Sao lưu số sức khỏe và đường đi là chức năng riêng, giữ nguyên như trước. Đợt này kiểm tra việc loại tin riêng khỏi **nhật ký chat**.

Bản điện thoại mới chặn yêu cầu AI phát từ điện thoại. PC đang chạy Z Desk cũ có thể tự chạy luồng riêng. Cần dùng đúng bản Z Desk đã sửa để áp dụng giới hạn ở cả hai đầu. Không tự cập nhật máy.

## Kết quả kỹ thuật bằng dữ liệu giả

| Mã | Cách kiểm tra | Kết quả quan sát |
|---|---|---|
| 02.1 | 20 tình huống × app và Z nổi × có và thiếu khóa. Theo dõi yêu cầu HTTP giả, lượt lấy khóa và đường giao việc PC. | 80/80 đạt. Không gọi Gemini, Claude hoặc giao việc AI cho PC. Không mở ứng dụng ngoài trong 80 ca. |
| 02.2 | 8 lệnh rõ, 4 thiếu dữ kiện, 3 về sức khỏe hoặc sổ, 3 ngoài phạm vi và 2 hỗn hợp. Mỗi dòng có kỳ vọng trước khi chạy. | Chỉ lệnh khởi động bộ đếm trực tiếp ghi vào cầu nối Android. Lệnh báo cáo mở MoneyFlow. Không tự ghi tiền, đổi lịch, xóa hay chuyển tệp. Thử thêm mở biểu mẫu từ cả hai giao diện và chỉ dẫn lẫn trong văn bản. |
| 02.3 | Mở lại màn hình với khóa giả, Claude dự phòng đang bật, đưa app ra nền rồi quay lại, khôi phục phiên dịch cũ. | Không thử khóa hay lấy danh sách model. Cấu hình còn nguyên. Phiên dịch cũ không chặn lệnh tại máy. Đây là kiểm tra vòng đời bằng widget. |
| 02.4 | Kiểm tra Flutter với cầu nối giả và dịch vụ Kotlin bằng Robolectric. Thử bài đúng, sai, hết giờ, phiên cũ tạm im hoặc đang chấm, gửi lặp, thoát khẩn cấp và chuông thường. | Không cần khóa. Hết thời gian thì reo lại. Phiên cũ chuyển sang bài ngoại tuyến, giữ thời gian còn lại. Không tự tắt hoặc cộng điểm trùng trong các ca đã thử. Chưa kiểm tra xuyên suốt trên điện thoại. |
| 02.5 | Khởi động dịch vụ Z Desk với 4 việc giả ở các trạng thái khác nhau. Thử trước và sau khi đánh dấu MCP riêng tư, thử cả yêu cầu có chữ ký. | Tệp lịch sử giữ nguyên từng byte khi mở lại. Từ chối gửi việc và phê duyệt. Hai bộ đếm gọi model bằng 0. Các kiểm tra ghép nối, chuyển tệp và lệnh trực tiếp trên Linux đạt. |
| 02.6 | Cho widget ghi vào SQLite thật, bắt nội dung từng yêu cầu gửi đến bộ nhận nhật ký giả. Có 1 tin công khai, 2 tin sức khỏe riêng, 1 yêu cầu phân tích bị từ chối và 1 nháp. | SQLite có 3 tin. Chỉ 1 dòng công khai được tải lên, hàng chờ về 0. Không thấy câu hỏi, số bước giả, trả lời sức khỏe, yêu cầu phân tích hay nháp trong nội dung gửi. |

Bộ câu và kết quả mong đợi nằm ở [kiểm thử chat](../../test/offline_commands/chat_test.dart). Kiểm tra [bản ghi tải lên](../../test/drive_memory_test.dart), [cấu hình](../../test/claude_fallback_test.dart), [báo thức](../../test/alarm_test.dart), [việc cũ trên PC](../../desktop/test/agent.test.ts) và [lệnh từ điện thoại](../../desktop/test/agent-wire.test.ts) dùng dữ liệu giả.

## Kiểm tra và cách chạy lại

- Flutter trên Linux đạt **1.130 bài**, gồm 80 lượt ở trên. Phân tích tĩnh sạch. Gói Flutter debug cho Linux dựng thành công.
- Z Desk biên dịch TypeScript, 139 bài đạt trên Linux. 3 bài dành cho Windows chưa chạy, gồm xử lý luồng nhập PowerShell, cú pháp trình khay hệ thống và ẩn mật khẩu khi xuất. Apps Script đạt 17/17.
- Dịch vụ báo thức đạt 9/9 bài Robolectric mô phỏng Android 14. Chạy riêng trên JVM, dùng mã dịch vụ, bộ lập lịch và bộ nhận sự kiện của dự án, thay các thành phần giao diện và cầu nối bằng bản giả. Flutter và Kotlin đã thử riêng.
- Bộ kiểm thử sổ vẫn có cảnh báo Drift khi mở nhiều kho dữ liệu mẫu như ở Đợt 01. Kotlin cảnh báo một số API thông báo và rung cũ. Không thay đổi công thức hoặc thư viện trong đợt này.
- Đã so ảnh trước và sau màn hình chuông trên Linux. Đổi hướng dẫn sang gõ từ và giải hai phép tính. Ảnh chuẩn ngoài Linux vẫn có câu cũ, cần đối chiếu trên Windows trước khi cập nhật ảnh đó.
- Lệnh `flutter build apk --debug --no-pub` dừng vì thiếu Android SDK. Đã sửa [bài tích hợp Android](../../integration_test/alarm_android_test.dart) theo luồng ngoại tuyến, chưa chạy trên thiết bị. Chưa cài đặt hay phát hành.

Với bộ phụ thuộc đã có, chạy từ thư mục gốc dự án. Các biến đường dẫn ảnh và phông chữ dùng cho bộ kiểm thử giao diện trên Linux.

```sh
flutter analyze --no-pub
flutter test --no-pub test/offline_commands/chat_test.dart --name '02.1/2'
export Z_ACTION_PREVIEW=/tmp/petserve-action.png
export MONEYFLOW_CAPTURE_DIR=/tmp/petserve-moneyflow
export MONEYFLOW_CAPTURE_FONT=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf
mkdir -p "$MONEYFLOW_CAPTURE_DIR"
flutter test --no-pub --concurrency=3 test packages/moneyflow/test
flutter build bundle --debug --no-pub --target-platform linux-x64
node --test apps_script/*.test.cjs
(cd desktop && npm test)
```

## Còn chờ kiểm tra trước khi dùng hằng ngày

- [ ] Trên thiết bị Android thử riêng, kiểm tra bản debug, mở lạnh, quay lại từ nền, thu gọn Z nổi và khởi động lại với cấu hình cũ. Thử câu lạ, câu thiếu giờ và câu hỗn hợp. So nháp, lịch và sổ trước và sau.
- [ ] Chạy bài tích hợp Android trên thiết bị được phép. Thử ngoại tuyến với hai lịch mẫu gần nhau, một lịch có nhiệm vụ và một lịch chỉ reo. Khóa màn hình, chờ hết giờ tạm im, nhập sai rồi đúng, kiểm tra lịch sử học, thoát khẩn cấp và chuông kế tiếp. Tránh dùng máy đang giữ báo thức quan trọng.
- [ ] Trên Windows, kiểm tra ba bài PowerShell, ảnh chuẩn, việc chờ và chuyển tệp mẫu giữa hai bản đã nâng cấp. Đối chiếu bước xác nhận nguồn rồi hủy.
- [ ] Owner thử và ghi nhận trải nghiệm. Chưa chuyển sang Đợt 04.

## Cách xử lý khi gặp lỗi

Nếu một lệnh nhận sai, vô hiệu hóa riêng nhánh đó và mở biểu mẫu thủ công. Giữ chặn gọi AI ở cả hai đầu. Nếu báo thức chưa an toàn, giữ bản thử ngoài máy dùng hằng ngày. Không xóa dữ liệu, khóa, lịch sử, việc chờ hoặc cài đè bản cũ để xử lý. So lại số dư, lịch, tin riêng, hàng chờ và lịch sử học trên dữ liệu mẫu trước khi đưa bản sửa vào dùng.

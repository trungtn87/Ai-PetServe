# PetServe Z · Bàn giao bản ghép bốn nhóm

**Tích hợp vào main trên nền 2.38.0+4079.** Bản ghép ban đầu ở nhánh cục bộ `integration/petserve-parallel`, commit `0d63b74`, dùng nền 2.31.0+4072. Owner đã duyệt gộp vào main. Bản mới giữ nguyên Z def, tùy chọn nhiệm vụ tiếng Anh theo lịch và kho 1.060 từ của `17dad3a`. Chờ thử trên điện thoại. Chưa cài máy hay phát hành.

## Dùng thử trong năm phút

| Luồng | Thao tác | Kết quả cần thấy |
|---|---|---|
| Lệnh ngoại tuyến | Tắt mạng, chạm đúp Z, gửi lần lượt “Đếm ngược 1 phút”, “Còn bao lâu?”, “Hủy bộ đếm” | Thẻ cục bộ báo thời gian còn lại rồi xác nhận hủy. Thử cả khi bật Máy tính. |
| Xem ngày | Trang chủ → Tổng quan → Hôm nay hoặc Việc → biểu tượng lịch | Hai đường mở cùng bảng. Chat “Hôm nay còn việc gì?” giữ đủ việc quá giờ và trong ngày cùng hạn MoneyFlow đến ngày thứ bảy. |
| Z nổi | Cài đặt → Menu giữ Z → bật Hôm nay. Giữ Z rồi chạm Hôm nay | Tối đa ba việc ưu tiên. Số hạn MoneyFlow cần bật riêng. Bảng gọn không có nút vào sổ riêng hoặc phân tích. |
| Sổ riêng | Gửi “Ghi chú riêng vé xe ở ngăn kéo”, quay lại khi chưa lưu rồi tìm “Tìm ghi chú ve xe”. Lặp lại và bấm lưu | Lần đầu không có kết quả. Lần sau tìm được cả khi bỏ dấu. Thử lại với “ghi chu rieng” trong Z nổi khi Máy tính đang bật. |
| Đọc chữ từ ảnh | Chia sẻ ảnh hóa đơn giả vào Z, chọn vùng chữ, xem lại và hủy. Làm lại, sửa chữ và lưu | Hủy không tạo ghi chú. Chỉ lưu phần chữ đã xác nhận. Kiểm tra đường chia sẻ tới Z Desk vẫn đòi xác nhận. |
| Phân tích | Hôm nay → Phân tích → Hiện số tiền. So với cùng sổ trong Báo cáo MoneyFlow rồi chuyển sang Sức khỏe | Tiền ẩn ban đầu, ẩn lại khi app xuống nền. Chỉ đọc dữ liệu đã có khi yêu cầu. |

Trong Hôm nay, chọn **Trí nhớ** để mở sổ ghi chú. “Ghi nhớ” vẫn theo luồng Drive cũ. Trước khi thử, lưu ý APK debug dùng chữ ký thử và cùng mã ứng dụng với bản cá nhân. Dùng máy thử riêng. Nếu Android từ chối do chữ ký hay phiên bản, giữ nguyên ứng dụng đang có dữ liệu.

## Phạm vi đã ghép

| Nhóm và phiếu độc lập | Nguồn | Điểm nối đã kiểm tra |
|---|---|---|
| [1 · Lệnh offline](offline_commands.md) | Bản vá 01, nhóm báo `6f61e78` | Chat và Mini Chat nhận lệnh cục bộ. Câu hỏi Hôm nay dùng dữ liệu của nhóm 2, không cắt theo giới hạn ba việc của Z nổi. |
| [2 · Hôm nay và bản tin](daily_dashboard.md) | Bản vá 02, nhóm báo `3c7c668` | Giữ tám ô chức năng. Thêm lối vào ở Tổng quan. Việc, chat, bảng, bản tin dùng chung cách phân nhóm theo giờ nhắc thực tế. |
| [3 · Ghi chú và OCR](personal_memory.md) | `726c05c` | Một đầu nhận chia sẻ tại ứng dụng chính. Chat nhận cả tiền tố không dấu. Z nổi chuyển bản nháp qua bộ nhớ giữa hai engine, đợi xác nhận rồi mới xóa ô nhập. Kiểm tra mở khóa và chuông trước khi mở. |
| [4 · Phân tích cá nhân](personal_insights.md) | `8b48c73` | Mở trong app từ bảng đầy đủ. Dự báo cần ít nhất bảy ngày trọn vẹn đủ điều kiện. Khoản cao vượt ba lần trung vị của tối thiểu năm khoản cùng danh mục trong 90 ngày trước. |

Các phiếu độc lập ghi tình trạng từng nhóm tại lúc bàn giao. Kết quả dưới đây dành cho bản ghép. Các tệp Markdown người dùng gửi riêng trùng với hai phiếu bên trong bản vá 01 và 02.

- Câu lệnh riêng được xử lý trước thẻ hành động, lịch sử, AI, Drive và PC. Khi khóa hoặc có chuông, nội dung nằm lại ở ô nhập. Nếu SQLite chưa mở được, cho phép thử lại và rời màn hình an toàn.
- Ghi chú nằm trong SQLite riêng của ứng dụng, không tự sao lưu. OCR dùng Tesseract4Android 4.9.0 và dữ liệu tiếng Việt tessdata_fast 4.1.0. Không thêm quyền Android. Không đổi cấu hình ký, phiên bản hay định dạng kho cũ.
- Mục đã xong tính theo ngày nhắc thực tế ở nơi tạo việc vì chưa có thời điểm bấm Xong cho từng lượt. Thẻ chat và bảng phân biệt lỗi đọc sổ với không có hạn. Khi nhiều việc trùng tên, các lượt khác nhau vẫn được giữ.
- Kết quả phân tích phụ thuộc độ đầy đủ của sổ và dữ liệu sức khỏe. Ảnh mờ có thể nhận sai số, cần xem lại trước khi lưu.

## Kiểm tra khi ghép vào main 2.38.0+4079

Trên nền `17dad3a`, các tệp mã nguồn đã giao khớp với `0d63b74`. Giữ nguyên các thay đổi về báo thức và Z def trên main. Chỉ hai tài liệu chung cần ghép nội dung. Kiểm tra bằng dữ liệu giả, chưa thử máy thật.

| Bộ kiểm tra | Kết quả |
|---|---|
| Phân tích tĩnh Flutter, kiểm tra khoảng trắng Git | Đạt |
| Flutter ứng dụng, có chụp giao diện | 607/607 |
| Android JVM, gồm báo thức | 175/175, trong đó 138 ca của app và 37 ca plugin dùng kết quả Gradle còn hiệu lực |
| MoneyFlow | 116/116 |
| Apps Script | 17/17 |
| Z mini | 7/7 |
| APK debug | Đạt. Đã kiểm tra phiên bản 2.38.0+4079, chữ ký debug, kho từ và OCR tiếng Việt trên cả ba kiến trúc. |

## Kiểm tra trên bản ghép ban đầu 2.31.0+4072

Môi trường Flutter 3.50.1, Dart 3.14.0, JDK 21. Dùng dữ liệu giả, cơ sở dữ liệu thử, kênh mô phỏng và Robolectric. Không dùng dịch vụ AI, Drive hoặc PC thật.

| Kiểm tra | Kết quả |
|---|---|
| `flutter analyze --no-pub` | Sạch |
| Flutter toàn ứng dụng, có bật các ca chụp màn hình | 603/603 |
| MoneyFlow | 116/116 |
| Android JVM | 173/173, gồm 136 app, 20 plugin Android, 17 cửa sổ nổi |
| Apps Script và Z mini | 17/17 và 7/7 |
| `flutter build apk --debug --no-pub` | Đạt. Android 8 trở lên, ARM64, ARM 32-bit và x86-64. Đã xác minh chữ ký debug, căn chỉnh ZIP 16 KB, tệp OCR tiếng Việt và thư viện Tesseract trên cả ba kiến trúc. |
| Kiểm tra bản vá | Áp sạch trên `ef6c4a6` và `2b0f55f`. Trên mốc đầu, cây tệp trùng bản ghép. Trên mốc sau, giữ Z def và phiên bản 2.34.0+4075. Chỉ build và chạy bộ kiểm thử trên mốc đầu. |

Các ca bổ sung kiểm tra nhấn gửi hai lần, chuyển bản nháp và nhận phản hồi qua cổng Dart, khóa máy, báo thức, mở từ Trang chủ, lỗi sổ, tìm không dấu, không gửi lệnh riêng ra ngoài, loại lượt đã xong, lọc trùng và vẫn giữ hơn ba việc cùng bốn hạn sổ mẫu. Cổng Dart chạy trong môi trường kiểm thử Flutter. Tesseract trên Linux dùng đúng tệp tiếng Việt đóng gói, đọc đúng “CỬA HÀNG MẪU”, ngày và tổng 125.000 đ trong ảnh rõ. Kiểm tra ảnh trên Android thật vẫn còn chờ.

Lượt chạy đầu phát hiện lỗi khi quay lại từ Trí nhớ nếu SQLite không khởi tạo được. Đã sửa để xóa trạng thái mở lỗi, cho thử lại và đóng màn hình an toàn. Đã build và chạy lại toàn bộ kiểm thử Flutter sau khi sửa. Một số ca dùng sổ giả có cảnh báo Drift khi khởi tạo nhiều đối tượng MoneyStore. Mỗi lần mở dùng bộ thực thi riêng. Không tắt cảnh báo hay loại ca thử.

### Chờ thử máy

- [ ] Mở lạnh từ Z nổi, chuyển giữa hai engine khi app xuống nền và khi máy khóa. Thử báo thức chen ngang lúc mở ghi chú và đang chọn vùng ảnh.
- [ ] Thử chuyển giao từ thư viện ảnh, thu hồi quyền đọc ảnh, OCR tiếng Việt trên máy, hủy không lưu và lưu sau sửa.
- [ ] Thử thiếu quyền nhắc, khởi động lại máy, bản tin sáng, tổng kết tối, hoãn và dời từng lượt bằng dữ liệu thử.
- [ ] Owner xác nhận thao tác và đối chiếu số tiền với cùng sổ, cùng ngày trên máy.

## Áp dụng và quay lại

Main đã chứa mã của cả bốn nhóm. Chỉ dùng bản vá cũ để tái tạo bản thử ban đầu trên nhánh sạch. Chọn nền `ef6c4a6ab09a8df799ad46ad528be68be0a5f205` để tái tạo bản thử. Có thể dùng `git apply --check PetServe-Z-integration.patch` trước `git apply --index PetServe-Z-integration.patch`. Nếu đã áp một trong bốn bản riêng, dùng nhánh mới từ nền sạch để tránh trùng mã. Không nhập PR nháp #126 hoặc #120.

Tắt Hôm nay trong Menu giữ Z để ẩn lối tắt. Để bỏ toàn bộ thay đổi trên nhánh riêng, hoàn nguyên commit tích hợp bằng `git revert` hoặc bỏ nhánh thử. Nếu vừa áp bản vá và chưa commit, kiểm tra bằng `git apply --reverse --check PetServe-Z-integration.patch` rồi mới đảo bản vá. Hoàn nguyên mã không xóa sổ riêng và không đảo thao tác đã xác nhận như Xong, Hoãn, dời việc hoặc lưu ghi chú.

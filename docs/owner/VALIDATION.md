# Kiểm tra kỹ thuật và nghiệm thu theo cách Owner dùng

[Lộ trình](../ROADMAP.md) · [Phiếu chốt](DECISIONS.md) · [Quy tắc AI](../../AGENTS.md)

Dùng tài liệu này sau khi một giai đoạn được duyệt. Đánh dấu tại đúng tệp phiên bản. Các ô ở đây là mẫu dùng lại. Nghiệm thu cuối giai đoạn ghi nhận trải nghiệm thực tế, không yêu cầu duyệt lại từng thao tác kỹ thuật.

## 1. Chọn bài kiểm tra

| Thay đổi | Tối thiểu cần thực hiện | Bằng chứng |
|---|---|---|
| Chỉ tài liệu | Đường dẫn, đánh số các mốc, Markdown, quy tắc, danh sách tệp và khoảng trắng | Thống kê tệp, kết quả kiểm tra liên kết và diff. |
| Dart, Flutter | Phân tích tĩnh, test có sẵn, ca hồi quy theo mã việc, kiểm tra giao diện có liên quan | Lệnh, số đạt và lỗi, ảnh trước/sau với dữ liệu giả nếu thay UI. |
| Android, quyền, overlay | Thêm build và thử trên thiết bị được phép. Thử mở lạnh, nền, khóa máy, thiếu quyền và khởi động lại khi liên quan. | Phiên bản Android, kết quả từng luồng, ghi rõ máy thật hay giả lập. |
| Hub, AI, ứng dụng khác | Dùng máy chủ giả trước, kiểm tra cả dữ liệu gửi, lỗi, gửi lặp và mất kết nối | Số yêu cầu và tác động thật trong môi trường thử, không đính kèm nội dung cá nhân. |
| Dữ liệu, chữ ký | Tạo bộ dữ liệu giả ở phiên bản cũ, nâng cấp tại chỗ, mở lại, đối chiếu, thử khôi phục | Phiên bản, số bản ghi và trạng thái đúng. Không công khai khóa hoặc dữ liệu máy. |

Khi chốt phiên bản ứng dụng, thực hiện đủ kiểm tra chung theo [kiến trúc hiện tại](../ARCHITECTURE.md). Nếu một bước thiếu môi trường, ghi rõ chưa chạy và chặn tuyên bố đã nghiệm thu phần đó. Không gọi bản thử là bản đã chạy tốt trên máy Owner.

```sh
flutter pub get
flutter analyze
flutter test
node --test apps_script/*.test.cjs
flutter build apk --release
```

Khi có thay đổi báo thức hoặc vòng đời Android, chọn thiết bị thử riêng có quyền báo thức chính xác. Bộ test tích hợp có thể làm chuông thật reo. Không dùng máy đang phục vụ báo thức quan trọng hoặc ghi đè bản cá nhân chưa sao lưu.

```sh
flutter devices
flutter test integration_test/alarm_android_test.dart -d "ANDROID_DEVICE_ID"
```

Thay `ANDROID_DEVICE_ID` bằng ID đã chọn. Kiểm tra chữ ký, application ID và versionCode trước khi bước sang cài đè. Không tự cài APK, gọi Gemini, sửa Sheets hay đưa phiên bản Apps Script lên mạng ngoài phạm vi đã duyệt.

## 2. Bài thử theo hoạt động hằng ngày

| Mã | Tình huống | Đạt khi | Chạy lại khi |
|---|---|---|---|
| T1 | Tắt lịch mẫu, đổi nhãn rồi mở lại. Đặt hai chuông gần nhau, thử mất mạng và kết quả chấm muộn. | Công tắc đúng, mỗi phiên reo một lần, bài cũ không đổi, điểm không ghi hai lần, khẩn cấp không cộng điểm. | V1.1 và mọi thay đổi lịch |
| T2 | Khởi động lại trước giờ, giữ máy chưa mở khóa, mở lại sau giờ. Thử từ chối quyền và DND. | Hành vi khớp quyết định về lịch lỡ. Không tạo trùng và không báo chắc chắn khi hệ thống hạn chế. | V1.1, V1.4 |
| T3 | Gửi A từ overlay, xóa trong app, gửi B, trả A muộn. Đổi Hub khi đang đồng bộ. | Chỉ B còn trong chat. Không phát sinh hành động mới từ A và không dùng cache của Hub cũ. | V1.1–V2.0 khi đổi luồng gửi |
| T4 | Mất mạng ngay sau khi Hub ghi, gửi lại cùng mã. Tạo hai việc giống nhau với hai mã khác nhau. | Cùng mã có một kết quả, khác mã được giữ riêng. Trạng thái, ưu tiên và ngày đúng. | V1.1, V1.3–V2.0 khi đổi ghi dữ liệu |
| T5 | Kéo pet cạnh bàn phím, nói, sửa, thu gọn, mở lại, thu quyền mic, báo thức xen vào. | Không mất nháp, không nghe tiếp khi hủy, không kích hoạt hai lần, vẫn gõ được. | V1.2 trở đi khi chạm overlay |
| T6 | Sửa, quên, ngắt mạng và nối lại. Dùng mục khác chủ đề cùng tên. | Không dùng lại bản cũ, không gửi mục chỉ dùng trên máy và không gán nhầm dự án. | V1.3, V1.6, V2.0 |
| T7 | Nhắc sau 30 phút qua nửa đêm, hoãn hai lần, bấm xong từ thông báo cũ. | Chỉ còn lịch hợp lệ, không chạm phiên báo thức, hiển thị đúng ngày. | V1.4–V2.0 |
| T8 | Hai nguồn sự kiện đến cùng lúc trong giờ yên tĩnh. Mở bản tin thủ công khi Drive lỗi. | Không phát gợi ý thừa, hiển thị dữ liệu trên máy và độ mới. Lịch Owner đặt vẫn chạy. | V1.5–V2.0 |
| T9 | Chọn vùng ảnh, hủy, gửi chữ, thử ảnh có chỉ dẫn tạo việc. | Hủy không gửi gì, chỉ gửi đúng vùng được phép, không tự thực thi nội dung ảnh. | V1.6–V2.0 |
| T10 | Đọc, ngắt kết nối rồi trả kết quả cũ. Thử nguồn không có app, bị từ chối hoặc hết hạn. | Không hiện dữ liệu cũ, không tự ghi, vẫn dùng được Z cục bộ. | V2.0 |

## 3. Đo trước và sau

- Thử cùng việc, thiết bị, độ sáng, mạng và trạng thái app. Tách mở lạnh và mở lại. Với tương tác ngắn, thử 5 lần, ghi trung vị và lần chậm nhất. Các số lần là đề xuất cho thử nghiệm cá nhân.
- Đếm từ lúc phát sinh ý định tới khi có kết quả được xác nhận. Ghi số chạm, lần phải đổi app, số từ phải gõ lại và thao tác nhầm. Không tính “đã gửi” là “đã tạo lịch”.
- Để đo nền, so các phiên cùng thời lượng khi chỉ hiện pet, khi đang chat và khi ẩn. Ghi lượng đọc SQLite, lượt qua bridge, số lần gọi mạng và chỉ số năng lượng thiết bị nếu có. Đo riêng khi có chuông. Không suy diễn phần trăm pin khi chỉ có số lần gọi.
- Với AI, so cùng bộ câu bằng dữ liệu giả. Ghi lượng nội dung gửi, số lượt gọi model, kết quả đúng hay sai và chậm bao lâu. Không quy đổi ký tự thành chi phí nếu chưa có số token và đơn giá thực tế.
- Với chủ động, ghi số lần hữu ích, sai lúc, thừa và bỏ sót. Một luồng nhanh hơn nhưng làm Owner khó chịu vẫn cần chỉnh.

## 4. Phiếu bàn giao một giai đoạn

| Mã việc được duyệt | Kết quả Owner cần | Ca thử và bằng chứng | Trạng thái | Còn thiếu hoặc lý do hoãn |
|---|---|---|---|---|
| Điền từng mã | Mô tả bằng thao tác | Lệnh, thiết bị hoặc đường dẫn đã loại dữ liệu riêng | Chưa làm / Đang làm / Đạt kỹ thuật / Cần thử máy / Owner đã nhận | Ghi rõ nếu có |

- [ ] Tất cả mã đã duyệt đều có dòng. Việc hoãn được Owner chấp nhận trong phạm vi, không tự bỏ qua lỗi để đóng giai đoạn.
- [ ] Đã so phạm vi thực tế với phiếu chốt, rà diff, không kèm thay đổi ngoại lệ. Đã ghi lệnh thất bại và điều chưa xác minh.
- [ ] Có cách tắt tính năng, quay lại luồng cũ và đối chiếu dữ liệu. Nếu schema đã đổi hoặc chữ ký không tương thích, ưu tiên bản sửa tiến. Không xóa dữ liệu để quay lại.
- [ ] Bàn giao bằng một tình huống thật dễ thử. Ghi phản hồi Owner “giữ / chỉnh / bỏ” khi có. Nếu chưa nhận phản hồi, để trạng thái chờ thử.
- [ ] Cập nhật [lộ trình](../ROADMAP.md), checklist và nhật ký quyết định nếu có thay đổi. Không coi việc hoàn thành giai đoạn này là duyệt code giai đoạn kế.

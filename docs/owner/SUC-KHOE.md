# Sức khỏe · Đạp xe, bước chân và giờ ngủ

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Trải nghiệm](UX.md)

Mở từ ô **Sức khỏe** ở Trang chủ, hoặc bật mục **Đạp xe** trong Cài đặt → Z nổi → Menu giữ Z (mặc định tắt).

## Đạp xe

- **Bắt đầu chuyến đạp** rồi **Kết thúc**, trong app hoặc trên thông báo. Khóa màn hình hay mở app khác vẫn ghi.
- Lần đầu Z xin quyền vị trí. Chọn **Trong khi dùng ứng dụng** và **Chính xác**. Z không xin vị trí Luôn cho phép.
- Trên máy Xiaomi, đặt pin của PetServe thành **Không hạn chế**, nếu không máy có thể tắt Z giữa chuyến.
- Z bỏ vị trí sai quá 30 m, điểm nhảy xa và dao động khi đứng yên. Mất GPS quá 30 giây thì bắt đầu đoạn mới, bản đồ vẽ nét đứt và **không cộng km đoạn đó**.
- Z bị tắt khi đang ghi: mở lại chọn **Ghi tiếp** hoặc **Kết thúc**. Tối đa mất khoảng 15 giây cuối.
- Chuyến dưới 200 m được hỏi lưu hay bỏ. Quên bấm Kết thúc thì Z tự dừng sau 12 giờ.
- Tốc độ trung bình tính cả lúc dừng.

## Bản đồ

- Nền đường phố lấy từ OpenStreetMap khi mở xem một chuyến. Không tải khi đang đạp, không tải trước cả vùng.
- Ảnh bản đồ giữ khoảng 50 MB. Bản đồ dọn ảnh cũ mỗi lần mở app, nên trong một lần xem có thể vượt một chút. Xóa bằng menu ba chấm → **Xóa ảnh bản đồ đã tải**.
- Không có mạng thì đường đi hiện trên nền trơn, km và thời gian vẫn đủ.
- Máy chủ bản đồ chỉ thấy vùng đang xem, địa chỉ mạng và tên app PetServeZ. Không nhận đường đi, km hay bước chân.

## Bước chân

- Đọc từ Health Connect mỗi lần mở màn: hôm nay, 7 ngày, 30 ngày. Nhiều app cùng đếm thì Health Connect tự gộp.
- Android 13 trở xuống cần cài app Health Connect. Từ Android 14 có sẵn trong máy.
- Chưa có số liệu thì ghi rõ, không hiện số 0.
- Mục tiêu bước đặt trong menu ba chấm, để trống là không dùng.

## Giờ ngủ (2.14.0)

- Mặc định tắt. Bấm **Bật** ở thẻ Giờ ngủ rồi cho quyền **Hoạt động thể chất**. Cần Android 10 trở lên và Google Play services.
- Google đoán giờ ngủ và giờ dậy từ ánh sáng và chuyển động, gửi cho Z sau khi thức dậy. **Đây là ước đoán.** Không có ngủ sâu, ngủ nông.
- Thẻ hiện đêm qua, 7 đêm và trung bình của những đêm có số liệu. Đêm thiếu ghi "Không có số liệu", không hiện số 0.
- Chạm thẻ để xem 30 đêm. Chạm một đêm để sửa, xóa hoặc thêm giờ. Đêm đã sửa hoặc xóa thì máy không ghi đè.
- Ngày ghi là ngày thức dậy. Giấc dài nhất trong ngày là giấc đêm, các giấc khác là giấc phụ và không tính vào trung bình.
- Menu ba chấm có **Tắt ghi giờ ngủ** (đêm cũ vẫn còn) và **Xóa hết giờ ngủ**.
- Z đăng ký lại với Google khi khởi động máy, cập nhật app và mở màn Sức khỏe. Trên máy Xiaomi nên cho Z tự khởi chạy và đặt pin **Không hạn chế**.

## Dữ liệu

| Dữ liệu | Ở đâu |
|---|---|
| Chuyến đạp và đường đi | `rides.db` trên máy. Xóa chuyến là xóa luôn đường đi |
| Bước chân | Đọc từ Health Connect, không chép bảng theo ngày |
| Mục tiêu bước | Cài đặt của app trên máy |
| Giờ ngủ | `sleep.db` trên máy. Đêm đã xóa được giữ ẩn 7 ngày để máy không ghi lại, rồi bỏ hẳn |

Dữ liệu sức khỏe không lên Drive hay nhật ký lỗi. Chỉ chia sẻ số tổng và trung bình khi bật và hỏi như dưới đây. Gỡ Z hoặc đổi máy là mất lịch sử đạp và giờ ngủ.

Quyền: `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `FOREGROUND_SERVICE_LOCATION`, `health.READ_STEPS`, `ACTIVITY_RECOGNITION`. Thư viện: `flutter_map`, `latlong2`, `connect-client`, `play-services-location`. Android tối thiểu tăng từ 7 lên 8.

## Hỏi Z trong Chat

Ở cuối màn **Sức khỏe**, bật **Hỏi về sức khỏe trong Chat**, đọc cảnh báo rồi chọn **Bật**. Mặc định tắt. Gõ hoặc nói “tuần này mình ngủ thế nào” trong Chat của app hoặc Z nổi. Có thể chạm **Sức khỏe:** rồi nhập phần cần hỏi. Hỏi nối như “còn tuần trước” trong 10 phút. Nếu Z nổi không đọc được bước chân, mở app Z và hỏi lại.

- Điện thoại tính sẵn số tổng, trung bình và mức độ đầy đủ cho 7 ngày, 7 ngày trước đó và 30 ngày. Bước hôm nay chưa hết ngày nên đứng riêng. Đêm qua tính theo ngày thức dậy. Giờ ngủ là ước đoán. Thiếu số thì Z nói rõ. Không có số ở phần nào thì trả lời ngay trên máy.
- Khi có số, Z gửi câu hỏi và số của phần được hỏi cho Gemini miễn phí. Google có thể cho người đọc và dùng nội dung để cải thiện sản phẩm. Nếu Gemini lỗi, C1 có thể chuyển đúng nội dung cho Claude khi đã bật dự phòng, có khóa và còn lượt. Khi Gemini đang nghỉ, có thể chỉ gửi Claude. Câu nối kèm tối đa 3 cặp tin riêng trong 10 phút. Không gửi bản đồ, vị trí, các mốc giờ, danh sách từng ngày, bộ nhớ chung hay tin thường. Không nhập thông tin cá nhân vào câu hỏi.
- Chạm **Đã gửi** để xem nguyên văn số đã gửi. Máy chủ trả lỗi vẫn có thể đã nhận dữ liệu. Không thu hồi được số đã gửi. Câu hỏi, trả lời và lỗi được đánh dấu **Chỉ trên máy**, tìm và xóa trong Lịch sử chat. Xóa phiên cũng xóa tin thường của phiên trên Drive nếu có.
- Tắt công tắc để trở lại Chat cũ. Tin riêng cũ vẫn chỉ trên máy. Khi tắt, câu mới đi theo Chat thường và có thể được đồng bộ như trước.

Ảnh thử 375 × 667 với số giả gồm [công tắc](health-chat/switch.png), [cảnh báo](health-chat/consent.png), [Đã gửi](health-chat/sent.png) và [nền tối, chữ lớn](health-chat/sent-dark.png). Đối chiếu hai yêu cầu trên máy chủ giả khi cả hai model Gemini trả 429 trong [Gemini](health-chat/gemini.json) và [Claude](health-chat/claude.json).

Đã kiểm tra trên Linux bằng Flutter 3.50.1, SQLite, Robolectric và máy chủ giả. `flutter analyze` không báo lỗi, 642 ca Flutter, 171 ca JVM Android và 2 ca Apps Script đạt. Bản debug có versionCode 4068. Kiểm tra chứng thư release dừng vì máy dựng thiếu khóa tương thích của Owner. Chưa cài máy, chưa gọi AI thật.

### Thử Chat trên điện thoại

- [ ] Thử Để sau, Quay lại, chạm ra ngoài, bật rồi mở lại app. Đối chiếu gợi ý ở cả hai nơi.
- [ ] Gõ và nói ở app và Z nổi. So số với màn Sức khỏe. Thử thiếu quyền từng phần và khi Health Connect chặn đọc nền.
- [ ] Chạm Đã gửi ở sáng, tối và chữ lớn. Thử câu nối và câu thường kế tiếp. Kiểm tra khóa trong lịch sử.
- [ ] Tắt, đổi tài khoản Google và đồng bộ lại. Kiểm tra bằng tin giả rằng Drive không có tin riêng. Xóa phiên hỗn hợp và phiên riêng.

## Để sau

Cân nặng, giấc ngủ từ Health Connect, nhịp tim, huyết áp, calo, nhắc vận động, tự nhận ra chuyến đạp, sao lưu Drive.

## Thử trên điện thoại

- [ ] Cài đè, mở Trang chủ và ô Sức khỏe.
- [ ] Cho quyền bước chân, so số hôm nay với Health Connect.
- [ ] Bắt đầu chuyến, cho quyền vị trí, chờ thông báo hiện km.
- [ ] Đạp một đoạn đã biết độ dài, khóa màn hình giữa chừng, mở app khác vài phút. So km và đường vẽ trên bản đồ.
- [ ] Bật chế độ máy bay, mở lại chuyến: vẫn thấy đường đi, km và thời gian.
- [ ] Đặt một báo thức reo khi đang ghi: chuông và nhiệm vụ như cũ, chuyến không mất.
- [ ] Vuốt Z khỏi ứng dụng gần đây khi đang ghi: thông báo còn, km vẫn tăng.
- [ ] Từ chối từng quyền: màn nói rõ thiếu gì, phần còn lại vẫn chạy.
- [ ] Bật mục Đạp xe trong Menu giữ Z, giữ Z rồi chạm: mở đúng màn Sức khỏe.

Giờ ngủ:

- [ ] Bấm Bật ở thẻ Giờ ngủ, cho quyền Hoạt động thể chất.
- [ ] Ngủ như thường 3 đêm, để điện thoại gần giường. Mỗi sáng so với giờ thật.
- [ ] Sửa giờ một đêm, hôm sau số đã sửa còn nguyên.
- [ ] Khởi động lại điện thoại một lần, đêm đó vẫn có số liệu.
- [ ] Báo thức sáng vẫn reo như cũ.

Thiếu từ 2 trên 3 đêm, hoặc lệch quá khoảng 1 giờ, thì chuyển sang nút bấm trước khi ngủ thay vì chỉnh phần đoán của Google.

Để quay lại Chat cũ, chỉ cần tắt công tắc. Nếu hoàn nguyên PR, dựng bản có số cao hơn, giữ khả năng mở `petserve.db` v5 và luôn bỏ qua dòng `private = 1` khi đồng bộ và khi lấy ngữ cảnh thường. `rides.db` và `sleep.db` còn trên máy, bản cũ bỏ qua các tệp này.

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
- Mở Z ít nhất một lần mỗi 30 ngày để đọc và giữ số bước. Không xin quyền đọc nền.
- Chọn **12 tháng** để xem cả ba biểu đồ trên máy, kể cả khi mất mạng. Chạm một cột để xem giá trị và số ngày có dữ liệu. Bước và giấc đêm tính trung bình, đạp xe cộng quãng đường theo ngày bắt đầu.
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
| Bước chân | Android giữ kết quả đọc từ Health Connect trong `health_days.db` |
| Mục tiêu bước | Cài đặt của app trên máy |
| Giờ ngủ | `sleep.db` trên máy. Đêm đã xóa được giữ ẩn 7 ngày để máy không ghi lại, rồi bỏ hẳn |

Dữ liệu sức khỏe không lên Drive hay nhật ký lỗi. Chỉ chia sẻ số tổng và trung bình khi hỏi trong Chat như dưới đây. Gỡ Z hoặc đổi máy là mất lịch sử đạp và giờ ngủ.

Quyền: `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `FOREGROUND_SERVICE_LOCATION`, `health.READ_STEPS`, `ACTIVITY_RECOGNITION`. Thư viện: `flutter_map`, `latlong2`, `connect-client`, `play-services-location`. Android tối thiểu tăng từ 7 lên 8.

## Hỏi Z trong Chat

Gõ hoặc nói “tuần này mình ngủ thế nào” trong Chat của app hoặc Z nổi. Z chỉ nhận câu hỏi rõ về số của mình. Muốn chắc chắn, hãy bắt đầu bằng `Sức khỏe:`. Trong app, chạm gợi ý này ở đầu hàng rồi nhập câu hỏi. Z nổi không có hàng gợi ý. Có thể hỏi nối “tuần trước thì sao” trong 10 phút. Nếu Z nổi không đọc được bước chân, mở app Z và hỏi lại.

- Điện thoại tính sẵn số tổng, trung bình và mức độ đầy đủ cho 7 ngày, 7 ngày trước đó và 30 ngày. Bước hôm nay chưa hết ngày nên đứng riêng. Đêm qua tính theo ngày thức dậy. Giờ ngủ là ước đoán. Thiếu số thì Z nói rõ. Không có số ở phần nào thì trả lời ngay trên máy.
- Khi có số, Z gửi câu hỏi và số của phần được hỏi cho Gemini miễn phí. Nếu Gemini lỗi, C1 có thể chuyển đúng nội dung cho Claude khi đã bật dự phòng, có khóa và còn lượt. Khi Gemini đang nghỉ, có thể chỉ gửi Claude. Câu nối kèm tối đa 3 cặp tin riêng trong 10 phút. Không gửi bản đồ, vị trí, các mốc giờ, danh sách từng ngày, bộ nhớ chung hay tin thường.
- Chạm **Đã gửi** để xem nguyên văn số đã gửi. Máy chủ trả lỗi vẫn có thể đã nhận dữ liệu. Không thu hồi được số đã gửi. Câu hỏi, trả lời và lỗi được đánh dấu **Chỉ trên máy**, tìm và xóa trong Lịch sử chat. Xóa phiên cũng xóa tin thường của phiên trên Drive nếu có.
- Câu chưa rõ ý xem số vẫn đi theo Chat thường hoặc MoneyFlow. Ví dụ “mình đi ngủ đây” là tin thường, “hôm nay mua gối ngủ 300k” mở MoneyFlow. Khi đổi phiên từ nơi khác, Z tải lại lịch sử và giữ chữ đang gõ để bạn gửi lại.

Ảnh trước khi sửa trên `f0c2238` gồm [Sức khỏe](health-chat/before-health.png), [Chat sáng](health-chat/before-sent.png) và [Chat tối](health-chat/before-dark.png). Ảnh sau khi sửa ở 375 × 667 với số giả gồm [dòng hướng dẫn](health-chat/health.png), [Đã gửi](health-chat/sent.png) và [nền tối, chữ lớn](health-chat/sent-dark.png). Đối chiếu hai yêu cầu trên máy chủ giả khi cả hai model Gemini trả 429 trong [Gemini](health-chat/gemini.json) và [Claude](health-chat/claude.json).

### Kiểm tra bằng số giả trên 2.32.0+4073

| Phần | Cách đối chiếu |
|---|---|
| Tin riêng | `drive_memory_test.dart` nâng v4 có hai tin lên v5. Tin đã đồng bộ giữ nguyên mã, chỉ còn một tin chờ. Thử một phiên riêng và phiên có 11 tin thường và 12 tin riêng, nối lại sau mất mạng, đổi tài khoản và xóa phiên. |
| Nhận câu và tính số | `health_question_test.dart` thử câu có dấu, không dấu, mốc 10 phút, ngày thiếu, đổi múi giờ, giấc phụ và mép 7 ngày. `health_moneyflow_test.dart` chạy lại các ca MoneyFlow cũ. |
| Gửi và hiển thị | `health_chat_test.dart` so mã SHA-256 của yêu cầu Chat thường “mình đi ngủ đây” với main, kiểm tra C1, nhật ký, giọng nói và 10 tin thường. Để tạo lại ảnh và JSON, đặt `HEALTH_PREVIEW` trỏ tới một thư mục trống có sẵn rồi chạy `flutter test test/health_chat_test.dart`. |
| Hai engine | `HealthChatRegistrationTest`, `SleepTest` và `StepDataTest` thử kênh chỉ đọc, quyền và trạng thái bị chặn. Vẫn cần thử Health Connect thật trên điện thoại. |

Giữ đủ 116 câu nhận diện cũ. Bộ thử bổ sung đạt nhóm A 38/38 câu thường, B 6/6 câu mở MoneyFlow, C 8/8 câu có dấu và 8/8 câu không dấu, D 8/8 câu nối. Ở Mini Chat, “mình đi ngủ đây” không đọc số, “hôm nay mua gối ngủ 300k” không gọi AI. Đã thử đổi phiên ở cả hai thời điểm, trước khi xử lý câu và khi kiểm tra sức khỏe.

Trên máy dựng với Flutter 3.50.1 và JDK 21, `flutter analyze` không báo lỗi, `flutter test` đạt 746/746, `node --test apps_script/*.test.cjs` đạt 2/2 tệp. Ba tác vụ `testDebugUnitTest` của app, flutter_overlay_window và petserve_android đạt lần lượt 139, 17 và 16 ca. Đã dựng APK debug và kiểm tra đúng 2.32.0+4073. Kết quả này đo trước khi gộp main. Bản merge 2.40.0+4081 chạy lại `flutter analyze` và toàn bộ test Flutter của app sau khi gộp, đều đạt.

### Thử Chat trên điện thoại

- [ ] Đọc hướng dẫn cuối màn Sức khỏe. Thử gợi ý đầu hàng trong app. Kiểm tra Z nổi vẫn không có hàng gợi ý.
- [ ] Gõ và nói ở app và Z nổi. So số với màn Sức khỏe. Thử thiếu quyền từng phần và khi Health Connect chặn đọc nền.
- [ ] Thử câu thường, khoản chi và câu hỏi sức khỏe. Làm mới Chat trong app khi Z nổi còn bản nháp, kiểm tra có thể gửi lại.
- [ ] Chạm Đã gửi ở sáng, tối và chữ lớn. Thử câu nối và câu thường kế tiếp. Kiểm tra khóa trong lịch sử.
- [ ] Đổi tài khoản Google và đồng bộ lại. Kiểm tra bằng tin giả rằng Drive không có tin riêng. Xóa phiên hỗn hợp và phiên riêng.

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

Để quay lại Chat cũ, hoàn nguyên PR và dựng bản có số cao hơn. Bản sau vẫn phải giữ khả năng mở `petserve.db` v5 và luôn bỏ qua dòng `private = 1` khi đồng bộ và khi lấy ngữ cảnh thường. `rides.db` và `sleep.db` còn trên máy, bản cũ bỏ qua các tệp này.

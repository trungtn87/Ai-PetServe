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

- **Android 13 trở xuống** · Chạm **Bật đếm bước** và cho quyền **Hoạt động thể chất**. Đã có quyền thì Z tự đăng ký khi mở app. Android 8 và 9 không hỏi quyền này. Giờ ngủ vẫn có công tắc riêng.
- Google Play services đếm trên máy từ lúc bật. Không cần đăng nhập để đếm. Google chỉ giữ tối đa 10 ngày khi còn đăng ký. Z đọc từ đầu ngày cách đây 9 ngày. **Nên mở Z có mạng mỗi ngày** vì đợi đủ 10 ngày có thể bỏ sót phần cuối của ngày đầu.
- **Từ Android 14** · Cho Z đọc bước trong Health Connect. Khi đổi máy, đăng nhập cùng tài khoản Google để xem các ngày đã đồng bộ.
- **Lịch sử bước chỉ ở Google Sheets** · Mở **Sức khỏe → Mở bảng → Theo ngày** để xem cột **Bước**. Sau khi đăng nhập, app chính chuyển số theo ngày của bản cũ lên bảng khi đồng bộ thành công. Z giữ nguyên tệp cũ. Không cần bấm **Chép về** cho bước chân.
- **Khi mất mạng, chưa đăng nhập hoặc chưa liên kết được bảng** · Màn Sức khỏe, Chat, Z nổi và Phân tích chỉ có số điện thoại còn cung cấp. Biểu đồ **12 tháng** có thể thiếu ngày. Giấc ngủ và chuyến đạp trên máy vẫn xem được.
- Mỗi ngày, Z lấy số cao nhất giữa điện thoại và bảng để tránh cộng trùng. Nếu hai máy đếm hai đoạn khác nhau trong ngày đổi máy, tổng có thể thiếu. Ngày chưa có số liệu để trống. Mục tiêu bước đặt trong menu ba chấm.

### Khi đăng ký lại

Z đọc trước khi đăng ký lại lúc khởi động máy, cập nhật app, được cấp lại quyền, mất đăng ký hoặc 24 giờ không có số mới. Google có thể chỉ trả số từ lần đăng ký gần nhất. Z không hủy đăng ký.

Trong cùng phiên, Z giữ tạm số theo giờ trong RAM, lấy số cao hơn khi đọc lại cùng giờ. Khi tiến trình kết thúc, phần chưa lên Sheets có thể mất nếu Google không trả lại. Một khoảng vắt qua nửa đêm khi đổi múi giờ có thể được tính sang ngày khác. Xem **Đã lưu lúc** trước khi đổi máy.

### Kiểm tra bằng số giả

`RecordingTest` dùng nguồn giả để thử đăng ký, mở lại phiên, chuyển ngày, cùng một lượt đi ở Việt Nam, Ấn Độ và Nepal, giới hạn 10 ngày, hai engine và chuyển sang Android 14. Để chụp lại thẻ ở 375 × 667, đặt `HEALTH_PREVIEW` trỏ tới thư mục trống có sẵn rồi chạy `flutter test test/health_test.dart`.

| Thẻ Bước chân | Sáng | Tối, chữ 160% |
|---|---|---|
| Trước thay đổi · a3c16bd | [Sáng](tu-dem-buoc/steps-denied.png) | [Tối](tu-dem-buoc/steps-denied-dark.png) |
| Chưa cấp quyền | [Sáng](tu-dem-buoc/steps-activity.png) | [Tối](tu-dem-buoc/steps-activity-dark.png) |
| Android không hỏi nữa | [Sáng](tu-dem-buoc/steps-blocked.png) | [Tối](tu-dem-buoc/steps-blocked-dark.png) |
| Cần cập nhật | [Sáng](tu-dem-buoc/steps-playServices.png) | [Tối](tu-dem-buoc/steps-playServices-dark.png) |
| Vừa bật | [Sáng](tu-dem-buoc/steps-counting.png) | [Tối](tu-dem-buoc/steps-counting-dark.png) |
| Ngày đầu có số | [Sáng](tu-dem-buoc/steps-ok.png) | [Tối](tu-dem-buoc/steps-ok-dark.png) |

[Màn 12 tháng khi chưa đọc được Google Sheets](tu-dem-buoc/steps-offline.png)

Thư viện 21.2.0 có đúng tên lớp và hằng đã chọn, nhưng không công bố mã lỗi riêng cho mất đăng ký. Z nhận biết thông báo chưa đăng ký trong lỗi của Google và có thêm mốc 24 giờ không có số mới. Cần thử trên điện thoại để biết hành vi thực của Google Play services sau khi khởi động lại.

### Thử đếm bước trên điện thoại

Chưa xác nhận độ chính xác trên điện thoại. Kiểm tra nguồn đếm trước, rồi mới đối chiếu với bảng.

- [ ] Cài đè, bấm **Bật đếm bước** nếu chưa có quyền. Tạm ngắt mạng để chỉ xem số điện thoại. Ghi số đầu, đi đúng 100 bước đếm tay, chờ số ổn định rồi mở lại. Lấy số cuối trừ số đầu. Thử ba lượt.
- [ ] Đứng yên và mở lại hai lần. Kiểm tra số đã ổn định có tự tăng không.
- [ ] Khóa máy, bỏ túi, đi 10 phút rồi xem.
- [ ] Khởi động lại máy, đi thêm, xem số có tiếp tục tăng không.
- [ ] Bật lại mạng và đăng nhập Google. Sau khi đồng bộ, so số trên thẻ, cột **Bước** và câu trả lời “hôm nay mình đi bao nhiêu bước” trong Chat và Z nổi.

**Quay lại** · Hoàn nguyên PR và dựng bản có số build cao hơn. Tệp cũ giữ nguyên phiên bản. Nếu từng cài bản nháp tạo kho v2, bản quay lại phải có `onDowngrade` giữ bảng `days`. Không xóa dữ liệu hay bảng trên Drive.

## Giờ ngủ (2.14.0)

- Mặc định tắt. Bấm **Bật** ở thẻ Giờ ngủ rồi cho quyền **Hoạt động thể chất**. Cần Android 10 trở lên và Google Play services.
- Google đoán giờ ngủ và giờ dậy từ ánh sáng và chuyển động, gửi cho Z sau khi thức dậy. **Đây là ước đoán.** Không có ngủ sâu, ngủ nông.
- Thẻ hiện đêm qua, 7 đêm và trung bình của những đêm có số liệu. Đêm thiếu ghi "Không có số liệu", không hiện số 0.
- Chạm thẻ để xem 30 đêm. Chạm một đêm để sửa, xóa hoặc thêm giờ. Đêm đã sửa hoặc xóa thì máy không ghi đè.
- Ngày ghi là ngày thức dậy. Giấc dài nhất trong ngày là giấc đêm, các giấc khác là giấc phụ và không tính vào trung bình.
- Từ 2.51.2, giấc máy đoán dài hơn 14 giờ coi là đoán sai. Giấc mới như vậy không được ghi, và các lần đoán gối nhau không gộp quá mức này. Giấc cũ quá dài vẫn hiện với dòng **Có vẻ đoán sai, chạm để sửa**, không tính vào trung bình, 12 tháng, Phân tích hay Chat, và ô Z đã ghi trên Drive được để trống. Giấc bạn tự sửa hoặc tự thêm dài bao nhiêu cũng giữ.
- Menu ba chấm có **Tắt ghi giờ ngủ** (đêm cũ vẫn còn) và **Xóa hết giờ ngủ**.
- Z đăng ký lại với Google khi khởi động máy, cập nhật app và mở màn Sức khỏe. Trên máy Xiaomi nên cho Z tự khởi chạy và đặt pin **Không hạn chế**.

## Dữ liệu

| Dữ liệu | Ở đâu |
|---|---|
| Chuyến đạp và đường đi | `rides.db` trên máy. Drive giữ thông số chuyến trong bảng và đường đi trong tệp GPX riêng |
| Bước chân | Chỉ Google Sheets giữ lịch sử theo ngày. Z không tạo hoặc ghi thêm vào `health_days.db` |
| Mục tiêu bước | Cài đặt của app trên máy. Khi bật tự lưu các nhóm mới, mục tiêu nằm trong bản cài đặt của Bộ nhớ của Z |
| Giờ ngủ | `sleep.db` trên máy. Drive giữ cả giấc phụ, nguồn và dấu thiếu đoạn. Đêm đã xóa được giữ ẩn 7 ngày để máy không ghi lại, rồi bỏ hẳn |

Quyền: `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `FOREGROUND_SERVICE_LOCATION`, `health.READ_STEPS`, `ACTIVITY_RECOGNITION`. Thư viện: `flutter_map`, `latlong2`, `connect-client`, `play-services-location`, `play-services-fitness:21.2.0` (Recording API trên máy). Android tối thiểu tăng từ 7 lên 8.

## Trên Drive

Từ 2.42.0+4084, đăng nhập Google trong Z là tự lưu. Chưa đăng nhập thì chạm **Trên Drive** cuối màn để tới phần đăng nhập. Không có yêu cầu về sức khỏe tới Drive khi đăng xuất. Tin Chat sức khỏe vẫn chỉ ở máy. Z không ghi số hay tọa độ vào nhật ký lỗi.

- App chính lưu khi mở hoặc trở lại sau 3 giờ, sau khi sửa, xóa hoặc kết thúc chuyến. Nếu kết thúc bằng thông báo lúc app đóng, mở lại để lưu. Z nổi chỉ đọc số bước. Không đồng bộ nền. Kiểm tra dòng **Đã lưu lúc** trước khi đổi máy.
- **Mở bảng** hoặc vào **PetServe Z → Sức khỏe → PetServe Z sức khỏe** trên máy tính. Hai trang **Theo ngày** và **Chuyến đạp** dùng ngày và giờ địa phương lúc thức dậy hoặc bắt đầu chuyến. Có thể thêm cột, đổi thứ tự và vẽ biểu đồ. Giữ nguyên tên các cột Z, cả cột ẩn. Ô trống là chưa có số. Từ chuyến đầu tiên, ngày có hoạt động nhưng không ghi chuyến có 0 km và 0 chuyến.
- Thư mục **Đường đi** giữ GPX 1.1 theo giờ bắt đầu. Mỗi đoạn có tín hiệu là một đoạn riêng, không thêm giờ từng điểm. Chuyến đang ghi hoặc đang chờ chọn lưu chưa lên Drive.
- Máy thiếu số không làm mất bản trên Drive. Mỗi lần lưu, Z chỉ ghi số bước nếu cao hơn số đã đọc trên bảng. Lần đầu trên máy mới vẫn giữ giờ ngủ và chuyến đạp đã có trên Drive. Nếu đổi tài khoản, trùng tên, đổi tên, thiếu cột hay mất bảng hoặc thư mục, khôi phục đúng mục, tên và tài khoản rồi **Thử lại**.

### Xóa và lấy lại

Xóa chuyến sẽ bỏ dòng chuyến, tính lại tổng ngày và đưa đúng tệp GPX của Z vào thùng rác. Xóa giờ ngủ sẽ cập nhật các giấc còn lại hoặc xóa phần ngủ trong ngày. **Xóa hết giờ ngủ** khi đã đăng nhập cho chọn **Chỉ trên máy** hoặc **Xóa cả hai**. Bản chỉ giữ trên Drive không tự hiện lại. Giấc mới do máy đoán hoặc gửi lại không thay đêm đã giữ trên Drive. Bạn vẫn có thể sửa hay xóa đêm đó trong Z. Khi mất mạng hoặc đăng xuất, Z giữ lệnh xóa trên máy để làm nốt khi kết nối đúng tài khoản cũ. Không gỡ app khi còn lệnh chưa gửi.

Để lấy lại giấc ngủ và chuyến đạp trên máy mới, đăng nhập cùng tài khoản rồi chọn **Lấy lại từ Drive**. Có thể bỏ qua gợi ý. Xem khoảng ngày, số ngày, chuyến, đường đi và dòng hỏng trước khi bấm **Chép về**. Bước chân đọc trực tiếp từ Sheets. Z bỏ qua giấc chồng giờ. Đường đi hỏng hoặc mất vẫn giữ được chuyến. Từ [Đợt 04](BO-NHO-THONG-NHAT-04.md), lần chép sau có thể bổ sung GPS nếu chuyến đã kết thúc, khớp thông số, chưa có điểm và không chờ xóa. Z giữ nguyên quãng đường, không nhân đôi chuyến hoặc nối vào đường dở. Dòng có lỗi hiện tên trang và số dòng. Nếu chỉ hỏng phần ngủ, Z vẫn lấy bước chân và ngược lại. Khi nhiều giấc trên Drive chồng giờ, Z chép giấc bạn đã sửa trước rồi ưu tiên giấc dài hơn. Nếu gián đoạn, chạy lại để chép phần thiếu.

### Kiểm tra với dữ liệu giả

- `health_drive_test.dart` dùng HTTP giả cho Drive và Sheets, thử cả khi mất từng phản hồi. `health_restore_test.dart` kiểm tra chép lại giấc ngủ và chuyến đạp, GPX hỏng và xem trước. Đặt `HEALTH_PREVIEW` trỏ tới thư mục trống có sẵn rồi chạy `flutter test test/health_restore_test.dart` để xuất ảnh, dữ liệu hai trang và GPX giả.
- `HealthDaysTest` đối chiếu từng byte tệp cũ trước và sau khi đọc. `HealthRestoreTest` kiểm tra kênh chép về không ghi bước, giấc chồng giờ, máy đoán lại và lỗi giữa lúc ghi điểm. Các test Android dùng Robolectric.

| Hộp thoại Chép về | Sáng | Tối, chữ 140% |
|---|---|---|
| Trước khi sửa | [Sáng](tu-dem-buoc/restore-before.png) | [Tối](tu-dem-buoc/restore-before-dark.png) |
| Sau khi sửa | [Sáng](tu-dem-buoc/restore.png) | [Tối](tu-dem-buoc/restore-dark.png) |

### Thử giờ ngủ 2.51.2 trên điện thoại

- [ ] Cài đè, mở Giờ ngủ. Đêm đoán quá dài có dòng nhắc, trung bình 7 đêm không còn tính đêm đó.
- [ ] Mở bảng trên Drive sau **Đã lưu lúc** mới. Các ô ngủ của đêm đó trống, cột Bước giữ nguyên.
- [ ] Sửa đêm đó trong Z, lưu lại và so với bảng. Ngủ thêm ba đêm, xem còn giấc nào quá dài không.

**Quay lại** · Hoàn nguyên PR và dựng bản có số build cao hơn. Kho `sleep.db` không đổi phiên bản. Ô đã để trống trên Drive có thể lấy lại trong lịch sử phiên bản của bảng.

### Thử Drive trên điện thoại

- [ ] Cài đè, mở Z khi chưa đăng nhập rồi đăng nhập, kiểm tra đúng bảng riêng và đường đi. Đối chiếu Chat trong app và Z nổi.
- [ ] Thử 12 tháng khi mất mạng, thu quyền Health Connect, chữ lớn và nền tối. Chạm tháng có số và tháng trống.
- [ ] Kết thúc từ thông báo khi app đóng, mở lại, đối chiếu giờ bắt đầu và các đoạn trên bản đồ.
- [ ] Xóa khi mất mạng, đăng xuất rồi đăng nhập lại. Thử cả hai lựa chọn xóa hết giờ ngủ với số giả.
- [ ] Dùng máy thử trống, kiểm tra trước và sau Chép về hai lần, mất mạng giữa lượt, tệp GPX hỏng, bảng chuyển vào thùng rác và đổi tài khoản.

## Hỏi Z trong Chat

Gõ hoặc nói “tuần này mình ngủ thế nào” trong Chat của app hoặc Z nổi. Z chỉ nhận câu hỏi rõ về số của mình. Muốn chắc chắn, hãy bắt đầu bằng `Sức khỏe:`. Trong app, chạm gợi ý này ở đầu hàng rồi nhập câu hỏi. Z nổi không có hàng gợi ý. Có thể hỏi nối “tuần trước thì sao” trong 10 phút. Nếu Z nổi không đọc được bước chân, mở app Z và hỏi lại.

- Điện thoại tính sẵn số tổng, trung bình và mức độ đầy đủ cho 7 ngày, 7 ngày trước đó và 30 ngày. Bước hôm nay chưa hết ngày nên đứng riêng. Đêm qua tính theo ngày thức dậy. Giờ ngủ là ước đoán. Thiếu số thì Z nói rõ. Không có số ở phần nào thì trả lời ngay trên máy.
- Từ 2.53.0, Z gửi câu hỏi và số tổng cho Gemini, Gemini lỗi thì Claude, theo [chia việc ba ngả](BA-NGA.md#câu-hỏi-sức-khỏe). AI không trả lời được thì Z hiện số ngay tại máy như [Đợt 02](XU-LY-TAI-MAY-02.md). Câu hỏi và câu trả lời sức khỏe vẫn là tin riêng trên máy. Đồng bộ bảng sức khỏe và tệp GPX là luồng riêng khi đã kết nối Drive.
- “Hôm nay mua gối ngủ 300k” vẫn mở MoneyFlow. Với câu chưa nhận diện được, Z giữ chữ để bạn sửa. Đổi phiên từ nơi khác sẽ tải lại lịch sử và giữ nội dung đang gõ.

### Tư liệu bản cũ trước Đợt 02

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

Cân nặng, giấc ngủ từ Health Connect, nhịp tim, huyết áp, calo, nhắc vận động, tự nhận ra chuyến đạp.

## Thử trên điện thoại

- [ ] Cài đè, mở Trang chủ và ô Sức khỏe.
- [ ] Từ Android 14, cho quyền bước chân, so số hôm nay với Health Connect.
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

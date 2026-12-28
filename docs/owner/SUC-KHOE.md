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
- Google Play services đếm trên máy từ lúc bật, không cần tài khoản Google hay dịch vụ chạy nền của Z. Ngày đầu có thể thiếu. Google chỉ giữ tối đa 10 ngày khi còn đăng ký. **Mở Z ít nhất một lần mỗi 10 ngày** để Z lưu số. Ngày bỏ lỡ có thể không lấy lại được.
- **Từ Android 14** · Cho Z đọc bước trong Health Connect. Mở Z ít nhất mỗi 30 ngày. Khi lên đời máy, Z tự chuyển nguồn. Ngày trống lấy từ kho, kể cả số đã chép về từ Drive. Chưa cho quyền vẫn xem được lịch sử trong **12 tháng**.
- Máy có cả hai nguồn thì Z giữ số lớn hơn của từng ngày, không cộng. Ngày chưa có số liệu để trống. Màn Sức khỏe, Chat, Z nổi, Phân tích và Drive dùng chung số theo ngày.
- Chọn **12 tháng** để xem cả ba biểu đồ trên máy, kể cả khi mất mạng. Chạm một cột để xem giá trị và số ngày có dữ liệu. Bước và giấc đêm tính trung bình, đạp xe cộng quãng đường theo ngày bắt đầu.
- Mục tiêu bước đặt trong menu ba chấm, để trống là không dùng.

### Khi đăng ký lại

Z đọc từ nửa đêm 9 ngày trước, lưu từng giờ rồi mới đăng ký lại khi khởi động máy, cập nhật app, được cấp lại quyền, mất đăng ký hoặc 24 giờ không có số mới. Google có thể chỉ trả số từ lần đăng ký gần nhất. Hai phần khác giờ vẫn cộng đủ. Trong cùng một giờ, Z lấy số cao hơn nên có thể thiếu một phần giờ đó. Nếu không đọc được trước lúc đăng ký lại, phần chưa lưu có thể mất. Nếu Google trả số nhưng kho trên máy ghi lỗi, Z hoãn đăng ký lại để thử đọc và lưu ở lượt sau. Z không hủy đăng ký.

Khi đổi sang múi giờ lệch thêm 15, 30 hoặc 45 phút, Z đọc từ đầu khoảng một giờ chứa mốc nửa đêm đó để các giờ vẫn khớp với kho. Một khoảng vắt qua nửa đêm được tính vào ngày bắt đầu khoảng đó. Giờ đã lưu giữ nguyên ngày, kể cả khi đọc lại từ múi giờ khác.

### Kiểm tra bằng số giả

`RecordingTest` dùng nguồn giả để thử đăng ký, lỗi ghi giữa giao dịch, chuyển ngày, cùng một lượt đi ở Việt Nam, Ấn Độ và Nepal, giới hạn 10 ngày, nâng kho, hai engine và chuyển sang Android 14. Để chụp lại thẻ ở 375 × 667, đặt `HEALTH_PREVIEW` trỏ tới thư mục trống có sẵn rồi chạy `flutter test test/health_test.dart`.

| Thẻ Bước chân | Sáng | Tối, chữ 160% |
|---|---|---|
| Trước thay đổi · a3c16bd | [Sáng](tu-dem-buoc/steps-denied.png) | [Tối](tu-dem-buoc/steps-denied-dark.png) |
| Chưa cấp quyền | [Sáng](tu-dem-buoc/steps-activity.png) | [Tối](tu-dem-buoc/steps-activity-dark.png) |
| Android không hỏi nữa | [Sáng](tu-dem-buoc/steps-blocked.png) | [Tối](tu-dem-buoc/steps-blocked-dark.png) |
| Cần cập nhật | [Sáng](tu-dem-buoc/steps-playServices.png) | [Tối](tu-dem-buoc/steps-playServices-dark.png) |
| Vừa bật | [Sáng](tu-dem-buoc/steps-counting.png) | [Tối](tu-dem-buoc/steps-counting-dark.png) |
| Ngày đầu có số | [Sáng](tu-dem-buoc/steps-ok.png) | [Tối](tu-dem-buoc/steps-ok-dark.png) |

Trên bản 2.43.0+4085, Flutter 3.50.1 phân tích không báo lỗi, 922 test Flutter và 2 test Apps Script đều đạt. Ba bộ test Android đạt 188 ca app (gồm 14 ca `RecordingTest`), 17 ca overlay và 20 ca petserve_android. Đã dựng APK debug. So với `a3c16bd`, manifest debug đã gộp giữ nguyên 22 khai báo quyền và danh sách dịch vụ. Receiver mới chỉ nhận các sự kiện khởi động và cập nhật như Giờ ngủ, không xuất ra ngoài.

Thư viện 21.2.0 có đúng tên lớp và hằng đã chọn, nhưng không công bố mã lỗi riêng cho mất đăng ký. Z nhận biết thông báo chưa đăng ký trong lỗi của Google và có thêm mốc 24 giờ không có số mới. Cần thử trên điện thoại để biết hành vi thực của Google Play services sau khi khởi động lại.

### Thử đếm bước trên điện thoại

- [ ] Cài đè, bấm **Bật đếm bước** nếu chưa có quyền, đi 100 bước, mở lại và so số.
- [ ] Khóa máy, bỏ túi, đi 10 phút rồi xem.
- [ ] Khởi động lại máy, đi thêm, xem số có tiếp tục tăng không.
- [ ] Hỏi “hôm nay mình đi bao nhiêu bước” trong Chat và Z nổi.

**Quay lại** · Hoàn nguyên PR rồi dựng bản có số phiên bản và số build cao hơn. Bản 2.42.0 mở kho v2 sẽ báo lỗi. Bản quay lại phải kèm `onDowngrade` cho v2 về v1, giữ nguyên bảng `days` và dữ liệu. Không xóa kho. Có thể giữ bảng `hours` để nâng lại.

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
| Chuyến đạp và đường đi | `rides.db` trên máy. Drive giữ thông số chuyến trong bảng và đường đi trong tệp GPX riêng |
| Bước chân | `health_days.db` v2 giữ số theo giờ 15 ngày và theo ngày lâu dài. Drive chỉ lưu số theo ngày |
| Mục tiêu bước | Cài đặt của app trên máy |
| Giờ ngủ | `sleep.db` trên máy. Drive giữ cả giấc phụ, nguồn và dấu thiếu đoạn. Đêm đã xóa được giữ ẩn 7 ngày để máy không ghi lại, rồi bỏ hẳn |

Quyền: `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `FOREGROUND_SERVICE_LOCATION`, `health.READ_STEPS`, `ACTIVITY_RECOGNITION`. Thư viện: `flutter_map`, `latlong2`, `connect-client`, `play-services-location`, `play-services-fitness:21.2.0` (Recording API trên máy). Android tối thiểu tăng từ 7 lên 8.

## Trên Drive

Từ 2.42.0+4084, đăng nhập Google trong Z là tự lưu. Chưa đăng nhập thì chạm **Trên Drive** cuối màn để tới phần đăng nhập. Không có yêu cầu về sức khỏe tới Drive khi đăng xuất. Tin Chat sức khỏe vẫn chỉ ở máy. Z không ghi số hay tọa độ vào nhật ký lỗi.

- App chính lưu khi mở hoặc trở lại sau 3 giờ, sau khi sửa, xóa hoặc kết thúc chuyến. Nếu kết thúc bằng thông báo lúc app đóng, mở lại để lưu. Z nổi có thể bổ sung lịch sử bước trên máy. Không đồng bộ nền. Kiểm tra dòng **Đã lưu lúc** trước khi đổi máy.
- **Mở bảng** hoặc vào **PetServe Z → Sức khỏe → PetServe Z sức khỏe** trên máy tính. Hai trang **Theo ngày** và **Chuyến đạp** dùng ngày và giờ địa phương lúc thức dậy hoặc bắt đầu chuyến. Có thể thêm cột, đổi thứ tự và vẽ biểu đồ. Giữ nguyên tên các cột Z, cả cột ẩn. Ô trống là chưa có số. Từ chuyến đầu tiên, ngày có hoạt động nhưng không ghi chuyến có 0 km và 0 chuyến.
- Thư mục **Đường đi** giữ GPX 1.1 theo giờ bắt đầu. Mỗi đoạn có tín hiệu là một đoạn riêng, không thêm giờ từng điểm. Chuyến đang ghi hoặc đang chờ chọn lưu chưa lên Drive.
- Máy thiếu số không làm mất bản trên Drive. Trước lần ghi đầu của máy này, Z lấy số bước lớn hơn và giữ giờ ngủ, chuyến đạp đã có trên Drive. Nếu đổi tài khoản, trùng tên, đổi tên, thiếu cột hay mất bảng hoặc thư mục, khôi phục đúng mục, tên và tài khoản rồi **Thử lại**.

### Xóa và lấy lại

Xóa chuyến sẽ bỏ dòng chuyến, tính lại tổng ngày và đưa đúng tệp GPX của Z vào thùng rác. Xóa giờ ngủ sẽ cập nhật các giấc còn lại hoặc xóa phần ngủ trong ngày. **Xóa hết giờ ngủ** khi đã đăng nhập cho chọn **Chỉ trên máy** hoặc **Xóa cả hai**. Bản chỉ giữ trên Drive không tự hiện lại. Giấc mới do máy đoán hoặc gửi lại không thay đêm đã giữ trên Drive. Bạn vẫn có thể sửa hay xóa đêm đó trong Z. Khi mất mạng hoặc đăng xuất, Z giữ lệnh xóa trên máy để làm nốt khi kết nối đúng tài khoản cũ. Không gỡ app khi còn lệnh chưa gửi.

Trên máy mới, đăng nhập cùng tài khoản rồi chọn **Lấy lại từ Drive**. Có thể bỏ qua gợi ý. Xem khoảng ngày, số ngày, chuyến, đường đi và dòng hỏng trước khi bấm **Chép về**. Z giữ số bước cao hơn của từng ngày giữa máy và Drive, kể cả khi Health Connect đã có số trước. Z bỏ qua giấc chồng giờ và chuyến trùng giờ bắt đầu. Đường đi hỏng hoặc mất vẫn giữ được chuyến. Dòng có lỗi hiện tên trang và số dòng. Nếu chỉ hỏng phần ngủ, Z vẫn lấy bước chân và ngược lại. Khi nhiều giấc trên Drive chồng giờ, Z chép giấc bạn đã sửa trước rồi ưu tiên giấc dài hơn. Nếu gián đoạn, chạy lại để chép phần thiếu.

Để quay lại, hoàn nguyên PR rồi dựng bản có số cao hơn. Bản cũ bỏ qua dữ liệu trên Drive và `health_days.db`, cả hai vẫn còn.

### Kiểm tra với dữ liệu giả

- `health_drive_test.dart` dùng HTTP giả cho Drive và Sheets, thử cả khi mất từng phản hồi. `health_restore_test.dart` kiểm tra chép lại, giữ số bước cao hơn, GPX hỏng và xem trước. Đặt `HEALTH_PREVIEW` trỏ tới thư mục trống có sẵn rồi chạy `flutter test test/health_restore_test.dart` để xuất ảnh, dữ liệu hai trang và GPX giả.
- `HealthDaysTest` thử mở lại kho ngày. `HealthRestoreTest` thử chép bước trước và sau khi đọc Health Connect trên Android 14, giấc chồng giờ, máy đoán lại và lỗi giữa lúc ghi điểm. Các test Android dùng Robolectric.

| Hộp thoại Chép về | Sáng | Tối, chữ 140% |
|---|---|---|
| Trước khi sửa | [Sáng](tu-dem-buoc/restore-before.png) | [Tối](tu-dem-buoc/restore-before-dark.png) |
| Sau khi sửa | [Sáng](tu-dem-buoc/restore.png) | [Tối](tu-dem-buoc/restore-dark.png) |

### Thử Drive trên điện thoại

- [ ] Cài đè, mở Z khi chưa đăng nhập rồi đăng nhập, kiểm tra đúng bảng riêng và đường đi. Đối chiếu Chat trong app và Z nổi.
- [ ] Thử 12 tháng khi mất mạng, thu quyền Health Connect, chữ lớn và nền tối. Chạm tháng có số và tháng trống.
- [ ] Kết thúc từ thông báo khi app đóng, mở lại, đối chiếu giờ bắt đầu và các đoạn trên bản đồ.
- [ ] Xóa khi mất mạng, đăng xuất rồi đăng nhập lại. Thử cả hai lựa chọn xóa hết giờ ngủ với số giả.
- [ ] Dùng máy thử trống, kiểm tra trước và sau Chép về hai lần, mất mạng giữa lượt, tệp GPX hỏng, bảng chuyển vào thùng rác và đổi tài khoản.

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

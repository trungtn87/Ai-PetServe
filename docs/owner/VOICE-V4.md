# Nói liền sau “Z ơi” · Bản thử V4

**2.43.0+4085** · Đã ghép V4 vào main, phát triển từ [V3 trên main](https://github.com/trungtn87/Ai-PetServe/commit/749e2936c60dbae2eef18945a4c8b933dc16a14e). Cả nói liền và ngắt lời vẫn mặc định tắt. Chờ thử máy.

## Thử ba việc

### 1. Gọi và nói lệnh trong một câu

1. Mở **Cài đặt → Z nổi → Gọi “Z ơi”**. Cấp quyền mic. Nếu chưa có mẫu [V3](VOICE-WAKE.md), bấm **Thu mẫu**, đọc “Zét ơi” rồi ngưng. Làm đủ ba lần. Bấm **Thử nhận giọng**. Cho phép thông báo để có nút **Dừng**.
2. Trên Android 13 trở lên, bật **Nói liền sau “Z ơi”**. Bấm **Bật nghe “Z ơi”**, đọc thông báo về Google, rồi chọn **Bật mic**. Mỗi phiên mới đều cần chọn lại.
3. Giữ máy mở khóa và nói liền **“Zét ơi đếm ngược một phút”**. Đợi Z trả lời. Thử **“Zét ơi còn bao lâu?”** rồi **“Zét ơi hủy bộ đếm”**. Nếu đã bật Hội thoại, có thể nói lệnh tiếp theo khi Z mở mic nghe tiếp mà không cần gọi tên.
4. Khi chỉ gọi tên, có khoảng nghỉ dài hoặc máy yêu cầu nói lại, chờ rung hoặc màn hình nghe rồi nói lệnh. Nếu Android chặn mở từ nền, chạm thông báo Gọi Z trong 12 giây. Khi máy liên tục yêu cầu nhắc lại, hãy tắt nói liền cho phiên sau.

### 2. Hỏi lịch rồi dời việc

Bật **Cài đặt → Menu giữ Z → Hội thoại khi ra lệnh** và cho phép thẻ hành động. Dùng **giữ Z → Ra lệnh** hoặc gọi Z. Chọn một ngày có đúng một lịch nhắc mẫu không lặp. Ví dụ, nếu ngày mai có “Họp nhóm mẫu” lúc 9 giờ, thử lần lượt các câu sau trong cùng phiên.

| Bạn nói | Z cần làm |
|---|---|
| “Mai mình có việc gì?” | Đọc số việc và tối đa ba lịch nhắc sắp tới theo thứ tự giờ. Cũng thử “Hôm nay mình có việc gì?”. |
| “Dời sang 10 giờ nhé” | Đọc tên, ngày, giờ cũ 09:00 và giờ mới 10:00. Lịch vẫn giữ nguyên. |
| “Dời sang 3 giờ chiều” | Đọc lại đề nghị cho 15:00. Nếu giờ sửa không hợp lệ, bỏ đề nghị cũ. |
| “Hủy” | Bỏ đề nghị. Dùng câu này khi chỉ muốn thử, không đổi giờ. |
| “Đúng rồi” | Ở một lượt riêng, chỉ nói sau khi đã nghe và muốn áp dụng đề nghị. Cũng có thể nói “Đồng ý” hoặc “Xác nhận”. Chỉ sửa một lần. |

- Mỗi lượt chờ nói tiếp tối đa 8 giây. Không dùng lại câu xác nhận ở phiên sau. Nếu đã thoát khi còn thẻ chờ, kiểm tra thẻ trong Chat. **Giữ Z → Nói** vẫn giúp nhập chữ. Chạm đơn và chạm đúp giữ nguyên.
- Z hỏi kho **Việc** trên máy về lần nhắc kế tiếp của từng việc đang hoạt động, theo ngày trên điện thoại. Không liệt kê những lượt lặp chưa đến sau lần kế tiếp, lịch Google hoặc khoản đến hạn. Câu “Hôm nay còn việc gì?” vẫn dùng thẻ tổng hợp cũ.
- Chỉ dời trong cùng ngày, tới một giờ khác còn ở tương lai. Phải có đúng một việc không lặp, dương lịch, tên đủ ngắn để đọc hết. Z đọc rõ giờ theo hệ 24 giờ. Nếu nhiều việc, lịch lặp hoặc cần sửa ngày, vào **Việc**.
- Đối chiếu lại danh sách, mã việc, phiên bản, tên, giờ và múi giờ khi đề nghị và khi xác nhận. Một thay đổi hoặc một việc mới cùng ngày sẽ chặn ghi nếu phát hiện lúc kiểm tra lại. Đường ghi cũ vẫn đối chiếu phiên bản của việc. Giữ ghi chú và chuông.

### 3. Nói chen khi Z đang đọc

1. Khi mic chờ đang tắt và đã học tiếng gọi, mở **Ngắt lời khi Z đọc**. Chọn **Dừng**, **Nói lại** hoặc **Nói ngắn thôi**. Thu riêng từng câu muốn dùng, mỗi câu ba lần. Bấm **Thử** để kiểm tra tại chỗ. Có thể chỉ học một câu.
2. Bật **Cho phép ngắt lời** rồi bật nghe. Trong lúc Z đọc câu trả lời dài, nói rõ một câu đã học rồi ngưng. **Dừng** kết thúc cả phiên gọi Z. **Nói lại** đọc lại câu trả lời gốc. **Nói ngắn thôi** đọc phần ngắn của câu trả lời dài. Câu xác nhận giữ đủ chi tiết.
3. Nếu Z không nghe, giảm âm lượng loa, đưa máy gần hơn hoặc dùng **Dừng** trên thông báo. Không dựa vào nhận giọng để tắt mic trong môi trường ồn. Khi đang đọc, Z không nhận phê duyệt bằng giọng. Đợi lượt nghe tiếp để xác nhận.

## Android 1 · Nghe chắc, hiểu cách nói thường · 2.51.0+4093

- **Nghe:** khi bộ nhận giọng đầu tiên báo lỗi, “Z ơi” và lượt nghe tiếp chuyển sang bộ dự phòng. Nếu câu đã bắt đầu thì máy rung lại để nói lại từ đầu. Hết bộ dự phòng thì lý do hiện ở thông báo đang nghe, chế độ chờ vẫn bật. Hội thoại dài không còn tự tắt chế độ chờ sau 3 phút.
- **Một cửa sổ khi nói:** nếu bộ nghe trong Z báo lỗi, Z thử nối lại một lần rồi mới mở màn nghe của Google. Lần nói sau Z mở thẳng màn nghe đó. Lý do hiện ở Cài đặt → Menu giữ Z, chạm để thử lại bộ nghe của Z. Chỉ lưu mã lỗi trên máy, không lưu câu nói.
- **Hiểu:** nhận “Zét ơi”, “nửa tiếng”, “1 tiếng rưỡi”, “30 phút nữa nhắc anh tắt bếp”, “hết 35.000”. “Hẹn giờ 2 rưỡi” và “hết 35” thì hỏi lại. “Dời sang 3 giờ” cho việc 9 giờ sáng thì hỏi sáng hay chiều.
- **Thẻ đang chờ:** đếm ngược, nhạc, xem báo thức và hỏi việc vẫn chạy, thẻ giữ nguyên. Muốn tạo thẻ mới thì nói “Hủy thẻ” trước hoặc mở Chat. Thẻ chưa rõ kết quả chỉ xử lý được trong Chat.
- **Z nghe:** câu Z vừa nghe hiện cạnh câu trả lời. Với “Z ơi” thì nằm ở thông báo. Không đọc to, không lưu vào nhật ký hay Drive, không hiện nội dung ghi chú riêng.

Thử trên máy:

1. Mở **Ra lệnh** năm lần, xem màn có tự đóng không. Nếu đóng, đọc lý do.
2. Gọi “Z ơi” mười lần ở chỗ yên và chỗ ồn, đếm số lần được việc.
3. Tạo một thẻ nhắc, để đó, rồi nói “Đếm ngược một phút”.
4. Khi Z không hiểu, đọc dòng **Z nghe** và ghi lại câu bị chép sai.
5. Bấm **Nói** hai lần. Lần đầu có thể còn qua hai cửa sổ, lần hai chỉ một. Mở Cài đặt → Menu giữ Z, đọc mã lỗi ở mục **Nói bằng màn nghe của Google**.

## Âm thanh và dữ liệu

- Cả hai công tắc mặc định tắt. Không thêm quyền Android, tài khoản, dịch vụ tính phí hay mô hình AI. Cần bộ nhận Google và giọng đọc tiếng Việt trên máy như V3. Người khác, loa hoặc tivi có thể kích hoạt. Người xung quanh có thể nghe thông tin Z đọc. Mẫu giọng không xác thực danh tính.
- Z xử lý tiếng gọi và các câu ngắt lời trên máy. Ba chuỗi đặc trưng phổ cho mỗi câu được lưu riêng trong `noBackupFilesDir`. Z không lưu bản thu, không đồng bộ mẫu. Ngữ cảnh tham chiếu việc chỉ nằm trong phiên. Nội dung thẻ hành động và việc được lưu theo cơ chế hiện có.
- Khi bật nói liền, **Google có thể nhận phần lệnh thu trước khi rung và dùng mạng**. Z chỉ chuyển phần sau điểm cắt ước lượng. Có thể kèm âm cuối của từ khóa hoặc thiếu âm đầu của lệnh. Dịch vụ nhận giọng có thể bỏ qua nguồn âm và mở mic trực tiếp. Tắt nói liền nếu chỉ muốn nói sau tín hiệu như V3.
- Tắt màn hình, khóa máy, có cuộc gọi mà Android báo cho Z, báo thức của Z, mất quyền hoặc đóng tác vụ sẽ kết thúc phiên. Khi mở khóa cần tự bật lại. Không tự khởi động lại mic.

## Cách xử lý

- Dùng khung PCM 16 kHz, mono, 16 bit, dài 20 ms. Tìm mẫu gọi ở đầu câu, cần ít nhất hai trong ba mẫu khớp. Z coi 260 ms im lặng là hết câu. Bỏ câu quá dài, giới hạn bộ đệm khoảng 8,3 giây. Phần sau điểm cắt ngắn dưới 200 ms sẽ quay về nghe trực tiếp.
- Chỉ mã phiên dùng một lần mới lấy được âm tạm. Thu hồi nếu chưa bàn giao sau 15 giây. Dùng ống truyền trong bộ nhớ và [EXTRA_AUDIO_SOURCE](https://developer.android.com/reference/android/speech/RecognizerIntent#EXTRA_AUDIO_SOURCE) từ Android 13. Không đưa PCM vào Intent mở màn hình hoặc Dart. Giải phóng khi hủy và xóa mảng lệnh sau khi ghi vào ống.
- Bỏ bản chép tạm. Nếu dịch vụ báo lỗi, chưa đọc hết nguồn âm khi trả kết quả hoặc hết 10 giây, hủy lượt đó và chuyển sang nghe trực tiếp. Bỏ kết quả muộn. Kiểm tra này không thể chứng minh dịch vụ Google đã sử dụng đúng đoạn âm trên mọi máy.
- Lúc Z đọc, yêu cầu chế độ mic có xử lý tiếng vọng khi phần cứng hỗ trợ. Tìm khoảng ngưng ở ba mức âm, chỉ chấp nhận đúng một câu điều khiển khớp mẫu. Âm lúc này không chuyển cho bộ nhận giọng. Đọc lại tối đa ba lượt, không thực hiện lệnh lần nữa.

## Kiểm tra khi ghép vào main · 2.43.0+4085

Giữ thay đổi Z Desk 0.6 và đếm bước từ [#138](https://github.com/trungtn87/Ai-PetServe/pull/138). Trên bản ghép, Flutter phân tích sạch, đạt 988/988 ca Flutter và 256/256 ca Android JVM. Apps Script đạt 17/17. APK debug ARM64, ARM 32-bit và x86_64 có chữ ký v2 hợp lệ, giữ danh sách quyền như APK V3. Đã đối chiếu mã V4 trong APK. Bản sửa kiểm thử Z Desk ở `92079b0` chỉ đổi một bài thử PC và tài liệu. Mã ứng dụng trùng với bản đã kiểm tra.

## Bằng chứng kiểm thử trên nhánh V4 trước khi ghép · 2.42.0+4084

| Phần kiểm tra | Kết quả trên bản thử |
|---|---|
| `flutter analyze --no-pub`, `dart format` | Phân tích sạch và cả 6 tệp Dart thay đổi đã định dạng. |
| `flutter test --no-pub` | 966/966, bao gồm 49 ca trong bốn tệp kiểm tra giọng nói. Thêm 20 ca so với V3. |
| `flutter test --no-pub packages/moneyflow/test` | 116/116 |
| `node --test apps_script/*.test.cjs` | 17/17 |
| Android JVM với JDK 21, Robolectric, Mockito | 238/238. App 201, overlay 17 và petserve_android 20. Thêm 10 ca so với V3. Mô phỏng luồng dịch vụ mic trên API 34. |
| Giao diện Flutter | Ảnh V3 và 8 trạng thái V4 với dữ liệu giả. Kiểm tra lời cảnh báo khi bật cả hai công tắc và trường hợp Android 12. |
| `flutter build apk --debug --no-pub` | APK 247.585.499 byte, Android 8 trở lên, ARM64, ARM 32-bit và x86_64. Chữ ký v2 hợp lệ, cùng chứng thư với APK debug V3 đã bàn giao. Danh sách quyền trùng V3. Đã đối chiếu 4 tệp Dart thay đổi và 10 lớp Android trong gói. |
| Điện thoại thật | Không có máy kết nối. Chưa cài, chưa gọi Google thật, chưa thử báo thức hoặc đổi việc thật. |

### Giọng tổng hợp

Dùng eSpeak NG qua `espeakng-loader 0.2.4` và FFmpeg. Mỗi giọng vi, vi-VN-x-central, vi-VN-x-south học riêng ba lần ở 138, 155, 174 từ/phút. Thử bộ A ở 145, 163, 180 và bộ B ở 140, 160, 185 từ/phút. Dùng A để chỉnh cách nhận câu ngắt lời, sau đó kiểm tra thêm B. Cùng một bộ tổng hợp được sử dụng lại. Các kết quả dưới đây chỉ đo so khớp và tách âm. Chưa có số liệu về độ chính xác của bản chép Google, người nói thật hay phòng thật.

| Tình huống | Bộ A | Bộ B |
|---|---|---|
| Gọi riêng “Zét ơi” | 9/9 | 9/9 |
| Nói liền có phần lệnh tách được | 45/45 | 27/27 |
| Nhận nhầm tiếng gọi trên câu khác | 0/90 | 2/180, đều là “dé ơi” |
| Đúng câu ngắt lời trong âm sạch | 27/27 | 27/27 |
| Nhận nhầm điều khiển trên tất cả lượt thử sạch | 0/144 | 6/216, đều là “dùng” thành “Dừng” |
| Đúng câu ngắt lời khi trộn thêm tiếng đọc ở 5% biên độ | 27/27 | 26/27 |
| Đúng câu ngắt lời khi trộn thêm tiếng đọc ở 15% biên độ | 6/27 | 16/27 |

- Với A, so thời điểm cắt với mốc từ đầu tiên của lệnh do eSpeak báo. Trung vị muộn 24 ms, sớm nhất 6 ms trước mốc, muộn nhất 79 ms sau mốc. Đây là độ lệch cắt âm. Chưa đo thời gian Z trả lời trên thiết bị.
- Thêm nhiễu đều ở mức ±80 và ±200 trên PCM 16 bit vẫn tách được 45/45 câu bộ A ở mỗi mức. Phép trộn tiếng đọc dùng thêm nhiễu ±80, một câu khác phát chồng và biên độ PCM nhân với tỉ lệ ghi trong bảng. Các tỉ lệ này không phải nấc âm lượng điện thoại. Cả hai bộ đều có thể bỏ sót nhiều câu khi loa vọng mạnh.
- Khi giọng bị nhận nhầm, học lại ở nơi yên tĩnh hoặc tắt tùy chọn. Thử cả từ dễ lẫn, nhất là “dùng”. Giảm âm lượng hoặc dùng tai nghe nếu loa át tiếng người. Vẫn có thể dừng từ thông báo.

## Nghiệm thu và quay lại

- [x] V4.1 · Tách câu liền, bỏ âm quá dài, không chạy bản chép tạm và chuyển về V3 khi bộ nhận giả bỏ qua âm được đưa vào.
- [x] V4.2 · Hỏi lịch, dời một việc, sửa giờ, hủy, xác nhận hai lần, nhiều việc, lịch lặp, thẻ thay đổi, phiên khác và lịch đã đổi đều có ca thử bằng dữ liệu giả.
- [x] V4.3 · Học, xóa và thử điều khiển trên máy. Không cho lệnh đọc lại thực thi lại thao tác hoặc lược bỏ chi tiết khi xác nhận. Đã đo giới hạn tiếng vọng bằng mô phỏng.
- [ ] Thử máy với Google khi đang mở Z và khi dùng ứng dụng khác, đo tỉ lệ hụt từ đầu, độ trễ, tiêu thụ pin. Thử máy không hỗ trợ nguồn âm ngoài, khóa màn hình, kết thúc cuộc gọi và báo thức trên thiết bị thử.
- [ ] Thử nói chen ở nhiều mức loa, dùng tai nghe và nghe trong phòng có tiếng tivi. Kiểm tra **Dừng** sau từng trường hợp.
- [x] Đã ghép vào main theo yêu cầu của Owner sau khi kiểm tra kỹ thuật.
- [ ] Owner nghiệm thu trên điện thoại. Chưa cài đặt hoặc phát hành.

**Trở về cách dùng cũ** · Bấm **Dừng** trên thông báo, mở lại Gọi Z và giữ hai công tắc tắt. Để dừng hỏi đáp liên tiếp, tắt **Hội thoại khi ra lệnh**. Muốn xóa một câu, vào **Ngắt lời khi Z đọc** và chọn câu đó rồi bấm **Xóa mẫu**. **Xóa mẫu giọng** ở cuối phần Gọi Z xóa cả tiếng gọi và tất cả mẫu ngắt lời. Để gỡ riêng mã V4 mà vẫn giữ các thay đổi khác trên main, hoàn tác commit ghép V4 theo nhánh cha thứ nhất. Nếu muốn giữ mẫu V3, chỉ xóa các mẫu ngắt lời trước khi quay lại.

**Lưu ý cài đặt** · APK debug dùng cùng mã gói và số phiên bản với V3, có thể khác khóa ký với bản cá nhân. Ưu tiên thiết bị thử. Không gỡ bản đang dùng để cài đè vì có thể mất dữ liệu.

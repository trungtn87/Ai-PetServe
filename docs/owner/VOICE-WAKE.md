# Gọi “Z ơi” · Bản thử V3

**2.42.0+4084 · Chờ thử trên điện thoại.** V1 và V2 đã ghép vào main ở `8d77e3e`. Đã ghép V3 từ nhánh `feature/wake-z-oi` vào main sau khi Owner duyệt. Mặc định tắt. Cử chỉ chạm, chạm đúp, giữ Z → Nói để soạn chữ và giữ Z → Ra lệnh để nói trực tiếp vẫn như cũ.

[Thử V4 trên nhánh riêng](VOICE-V4.md) · Tùy chọn nói liền và ngắt lời cần bật riêng. Khi tắt, tiếp tục chờ tín hiệu như hướng dẫn V3 bên dưới.

## Thử nhanh

1. Vào **Cài đặt → Z nổi → Gọi “Z ơi”**. Cho phép dùng mic. Tìm nơi yên tĩnh, giữ máy ở khoảng cách thường dùng. Bấm **Thu mẫu** rồi đọc rõ **“Zét ơi”** một lần và ngưng. Làm đủ ba lần. Đọc cùng cách và nhịp. Âm “di ơi” dễ nhầm với “dì ơi”.
2. Bấm **Thử nhận giọng**. Thử đúng câu và thử “chị ơi”, “sếp ơi”, “hết rồi”. Mỗi lượt chỉ so khớp trên máy. Nếu Z nhận nhầm, chọn **Xóa mẫu giọng** và học lại. Có thể dừng ở bước này mà chưa bật nghe nền.
3. Cho phép thông báo. Bấm **Bật nghe “Z ơi” → Bật mic**. Thông báo **Gọi Z** có nút **Dừng**. Khi chưa cấp quyền, vào cài đặt Android của PetServe Z để kiểm tra mic và kênh thông báo Gọi Z.
4. Giữ màn hình mở khóa. Gọi “Z ơi” bằng cách đọc đã học, **ngưng và chờ rung hoặc màn hình nghe**. Sau đó nói “Đếm ngược một phút”. Gọi và nói lệnh liền nhau có thể mất đầu câu hoặc khiến Z không nhận ra tiếng gọi. Thử lại khi dùng app khác. Nếu Android chặn mở màn nghe từ nền, chạm thông báo **Chạm để nói nếu mic chưa mở** trong 12 giây.
5. Z dùng [Ra lệnh](VOICE-COMMANDS.md) và đọc câu trả lời. Bật **Hội thoại khi ra lệnh** trong **Menu giữ Z** để nghe tiếp tối đa 8 giây mỗi lượt. Nếu tắt Hội thoại, gọi lại “Z ơi” trước lệnh sau. Thử “Còn bao lâu?” rồi “Hủy bộ đếm”. Mic chờ tiếng gọi được bật lại sau lượt nói.
6. Bấm **Dừng** trên thông báo hoặc trong phần Gọi “Z ơi”. Khi ở lượt nghe lệnh do V3 mở, có thể nói **“Dừng nghe”**. Khóa máy, tắt màn hình, cuộc gọi được Android báo qua chế độ âm thanh, báo thức của Z hoặc đóng tác vụ Z sẽ kết thúc phiên. Mở khóa không tự bật lại.

**Quay lại** · Dừng mic rồi chọn **Xóa mẫu giọng** và xác nhận. Tiếp tục dùng menu giữ Z. Bản debug có thể khác chữ ký bản đang dùng. Không gỡ bản cá nhân để cài thử. Khi quay lại mã nguồn, dùng mốc `8d77e3e` sau khi đã xóa mẫu trong V3.

## Quyền riêng tư và hoạt động

- Bước học và phát hiện dùng **AudioRecord**, 16 kHz, mono 16 bit. Chỉ giữ một cửa sổ ngắn trong RAM. Hai mẫu đầu ở bộ nhớ tạm. Khi đủ ba mẫu, Z lưu chuỗi đặc trưng phổ trong tệp riêng ở `noBackupFilesDir` bằng AtomicFile. Không ghi PCM ra đĩa, không gửi mẫu, không đưa vào Chat, nhật ký đồng bộ hay sao lưu. Mẫu vẫn là dữ liệu cá nhân, có thể xóa. Mẫu học âm thanh người dùng đã đọc, không kiểm tra chính tả hay xác thực danh tính.
- Lọc tiếng nền bằng những khung trước câu nói, so 13 hệ số phổ trên từng khung 20 ms bằng DTW. Cần ít nhất hai mẫu khớp. Âm dài, tiếng quá ngắn, tín hiệu bị cắt đỉnh nhiều hoặc đều một tần số bị loại. Yêu cầu quãng nghỉ khoảng 260 ms. Chưa có phép đo pin thực tế.
- Z nhả mic cục bộ trước tín hiệu và lượt nghe. Google có thể dùng mạng **sau tín hiệu** để nhận lệnh. Cần có bộ nhận Google và giọng đọc tiếng Việt ngoại tuyến. Người khác, tivi hoặc loa phát lại có thể gọi Z, và người xung quanh có thể nghe câu trả lời. Câu gọi không xác nhận hành động. Luồng này không mở Chat, không kết nối Z Desk và không tự gửi câu chưa hiểu cho AI. Các bước xác nhận vẫn theo V1 và V2.
- [Dịch vụ tiền cảnh loại microphone](https://developer.android.com/develop/background-work/services/fgs/service-types#microphone) chỉ khởi chạy từ màn hình Z có tiêu điểm, với quyền mic và thông báo. Thêm duy nhất `FOREGROUND_SERVICE_MICROPHONE`. Dùng lại RECORD_AUDIO, POST_NOTIFICATIONS và VIBRATE. Dịch vụ riêng, không xuất ra ngoài, không tự khởi động lại. Không dùng API nhận giọng liên tục. Chờ ít nhất 1,2 giây sau lượt V3 trước khi thu lại.
- [Giới hạn khởi chạy màn hình từ nền](https://developer.android.com/guide/components/activities/background-starts) khác nhau tùy Android và quyền nổi. Mã một lần gắn với đúng phiên nói. Hủy hoặc hết hạn vô hiệu hóa kết quả muộn. Khi máy [trả toàn số 0](https://developer.android.com/media/platform/sharing-audio-input) hoặc không đọc được dữ liệu trong 3,5 giây, Z ngừng nghe. Nếu máy thu hồi tiến trình hoặc không cấp mic, bật lại từ cài đặt. Không tự đánh thức màn hình.

## Bằng chứng kỹ thuật V3

| Kiểm tra trên dữ liệu giả | Kết quả |
|---|---|
| `flutter analyze --no-pub` và `git diff --check` | Sạch. Định dạng đạt ở 7 tệp Dart. Chênh lệch định dạng trong `lib/main.dart` chỉ ở hàm MoneyFlow có sẵn, giữ nguyên. |
| `flutter test --no-pub` | 946/946. Có 7 ca mới cho chế độ gọi, quyền và giao diện. |
| `flutter test --no-pub packages/moneyflow/test` | 116/116 |
| `node --test apps_script/*.test.cjs` | 17/17 |
| Android JVM, JDK 21, Robolectric và Mockito | 228/228. App 191 gồm 13 ca V3 mới, overlay 17, petserve_android 20. Mô phỏng dịch vụ mic trên API 34. |
| Ảnh trên Flutter | Cài đặt Z nổi trước và sau ở 390 × 780 dp, bốn trạng thái học, thử, xác nhận và dừng ở 370 × 690 dp. |
| `flutter build apk --debug --no-pub` | Android 8 trở lên, ARM64, ARM 32-bit và x86_64. Chữ ký v2 đạt. So với gói V1–V2 chỉ thêm quyền dịch vụ mic. Đối chiếu 7 tệp Dart cùng 9 lớp Android trong APK. |
| Điện thoại | Không có thiết bị Android kết nối. Chưa cài, chưa thử nghe thật hoặc chạy qua đêm. |

### So khớp tiếng gọi tổng hợp

Dùng eSpeak NG qua `espeakng-loader 0.2.4`, ba giọng vi, vi-VN-x-central, vi-VN-x-south. Mỗi giọng học riêng ở 138, 155, 174 từ/phút. FFmpeg chuyển thành PCM 16 kHz. Các tốc độ thử khác tốc độ học. Nhiễu trắng phân bố đều cộng vào mẫu 16 bit với biên độ đỉnh ghi trong bảng. Các lần thêm nhiễu dùng lại cùng câu, không phải người nói độc lập. Có dùng kết quả để điều chỉnh bộ lọc. Đây là kiểm tra kỹ thuật, chưa dùng để dự đoán tỷ lệ nhận đúng trên người thật.

| Câu đã học | Tốc độ thử (từ/phút) | Biên độ nhiễu | Nhận đúng | Kích hoạt nhầm |
|---|---|---|---:|---:|
| A · Zét ơi | 143, 163, 182 | 0 | 9/9 | 0/108 |
| A · di ơi | 143, 163, 182 | 0 | 9/9 | 26/108 |
| B · Zét ơi | 130, 148, 160, 170, 190 | 0, 25, 80, 160 | 60/60 | 0/720 |
| C · Zét ơi | 124, 141, 152, 168, 183, 195 | 0, 60, 200 | 54/54 | 0/648 |
| C · Zét ơi | Cùng sáu tốc độ | 400 | 14/18 | 0/216 |

Nhóm A và B có 12 câu đối chứng như “chị ơi”, “dì ơi”, “gì ơi”, “bé ơi”. Nhóm C gồm 12 câu như “sếp ơi”, “tết ơi”, “hết rồi”, “trễ rồi”. Chưa thử tiếng ồn thực tế nhiều người nói, tivi hoặc loa Z phát lại trong phòng. Không dùng giọng người thật. Gói bàn giao có mã tạo dữ liệu giả và bảng kết quả.

## Danh sách nghiệm thu

- [x] Tách học mẫu, thử tại chỗ và cấp phép nghe khi dùng app khác. Có thể hủy lấy mẫu và xóa hồ sơ.
- [x] Android mô phỏng kiểm tra ưu tiên mic, nhả mic trước khi mở lượt nghe, lệnh đến muộn, khóa, thu hồi quyền, thông báo, chuông và cuộc gọi.
- [x] Flutter mô phỏng lệnh trực tiếp, im lặng, lặp sự kiện, kết thúc bằng giọng nói và không chạy lệnh sau khi dừng.
- [ ] Máy thật Android 14, 15 và máy dùng hằng ngày. Thử hai trạng thái quyền nổi, quyền mic, thông báo, cuộc gọi, chuông thật, loa, tai nghe, Z đọc lại, giọng Google khi có và mất mạng, đóng app và khởi động lại.
- [ ] Đo nhầm lẫn, độ trễ, pin và nhiệt. Owner xác nhận dùng được.

## Tiêu chí đề xuất trước khi dùng hằng ngày

- Chốt cách đọc “Z” chủ máy hay dùng. Nếu được phép, lấy mẫu riêng cho huấn luyện và kiểm tra ở các ngày khác nhau, có cách xóa mẫu. Thử thêm “Chào Z” nếu câu ngắn dễ nhầm. Đưa “chị ơi”, “dì ơi”, “gì ơi”, “đi thôi”, tiếng Z đọc và tivi vào nhóm dễ nhầm.
- Đếm ít nhất 100 lần gọi mỗi điều kiện, khoảng cách 0,5–2 m. Mục tiêu ban đầu là nhận đúng ít nhất 95% trong yên tĩnh, 85% khi có tiếng nền. Ghi trung vị và phân vị 95 của thời gian từ cuối câu gọi tới lúc mic sẵn sàng, mục tiêu phân vị 95 dưới 1 giây.
- Chạy tối thiểu 24 giờ âm thanh đối chứng có sự đồng ý. Mục tiêu tối đa một lần gọi nhầm mỗi tám giờ và **không có lệnh ghi hoặc gửi nhầm**. Kiểm tra thu hồi mic, khóa máy, thông báo, nhạc, Bluetooth, đổ chuông, tiết kiệm pin và mất mạng.
- So ba cặp thử 60 phút bật và tắt tính năng trên cùng điện thoại, màn hình, độ sáng, tải và mạng. Đo mAh nếu máy hỗ trợ, nhiệt độ và CPU. Mục tiêu thử là mức hao pin tăng dưới một điểm phần trăm mỗi giờ. Chưa đo trên máy thật.

Các ngưỡng trên là mục tiêu đề xuất. Mức độ phù hợp để dùng hằng ngày còn chờ đo trên máy thật.

## Nghiên cứu trước khi triển khai

| Phương án | Quan sát | Quyết định thử |
|---|---|---|
| Bật lại liên tục Google SpeechRecognizer | [Android](https://developer.android.com/reference/android/speech/SpeechRecognizer) cảnh báo có thể truyền âm thanh tới máy chủ và API không dành cho nhận giọng liên tục vì điện năng và băng thông. | Giữ cho từng lượt có chủ ý sau khi gọi. |
| Chờ bản chép tiếng Việt của Vosk | [vosk-model-small-vn-0.4](https://alphacephei.com/vosk/models) có giấy phép Apache 2.0, công bố khoảng 32 MB nén. Từ điển thiếu cách viết tên Z. Đã thử trên máy phát triển bên dưới. | Loại cách so khớp chữ trực tiếp trong bản thử đầu. |
| Mô hình nhận từ khóa có sẵn | Danh mục [sherpa-onnx KWS](https://k2-fsa.github.io/sherpa/onnx/kws/pretrained_models/index.html) được kiểm tra liệt kê tiếng Anh, Trung và song ngữ Trung–Anh. [openWakeWord](https://github.com/dscripka/openWakeWord#pre-trained-models) tập trung vào tiếng Anh. | Chưa có bằng chứng mô hình đóng gói sẵn nhận tốt từ khóa tiếng Việt này. |
| Phân loại âm thanh bằng mô hình riêng | [MediaPipe Audio Classifier trên Android](https://ai.google.dev/edge/mediapipe/solutions/audio/audio_classifier/android) hỗ trợ luồng âm thanh và mô hình tương thích. Cần dữ liệu và công huấn luyện, có thể chạy không mất phí theo lượt. | Bản này thử so khớp mẫu âm thanh cá nhân. Có thể so với LiteRT nếu cần nghiên cứu thêm. |

### Phép thử chép chữ bằng Vosk

Đã kiểm tra bằng API `vosk_model_find_word` trên mô hình trên. Có “ơi”, “di”, “dê”, “trợ”, “lý”. Kết quả cho “z”, “zét”, “dét”, “zê”, “zee” và “zed” là `-1`. Ép danh sách câu nhận dạng không bổ sung cách phát âm còn thiếu.

Trên Linux, dùng eSpeak NG qua `espeakng-loader 0.2.4`, ba lựa chọn `vi`, `vi-VN-x-central` và `vi-VN-x-south`, tốc độ 135 và 175 từ/phút. Mỗi câu có sáu mẫu. FFmpeg chuyển sang PCM mono 16 kHz 16 bit. Vosk 0.3.45 nhận từng câu độc lập với từ điển mặc định. Không dùng ghi âm người thật, tài khoản hay mic.

| Nhóm câu | Số mẫu | Kết quả chép đúng nguyên văn |
|---|---:|---:|
| “Z ơi” | 6 | 0 |
| “dét ơi”, “zét ơi”, “di ơi” | 18 | 0 |
| “chào Z”, “trợ lý ơi” | 12 | 0 |
| Đối chứng “chị ơi”, “dì ơi”, “gì ơi”, “đi thôi” | 24 | 0 |

Ngay cả nhóm đối chứng cũng bị chép sai. Vì vậy chỉ có thể kết luận tổ hợp giọng tổng hợp và bộ chép chữ này không đủ tin cậy để bật mic. Ví dụ “di ơi” và “dì ơi” đều có lần ra “dưới đây”. Thêm các bản chép sai ấy vào danh sách kích hoạt dễ gọi nhầm. Chưa thể suy ra độ chính xác với giọng chủ máy, mức hao pin hoặc hiệu quả của mô hình nhận từ khóa. V1 và V2 dùng bộ nhận khác.

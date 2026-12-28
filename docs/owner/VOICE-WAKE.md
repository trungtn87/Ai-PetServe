# V3 · Gọi “Z ơi” khi đang dùng điện thoại

**Phạm vi nghiên cứu** · V1 và V2 vẫn bắt đầu bằng thao tác chạm. APK hiện tại không nghe nền, không có mô hình nhận từ khóa và không thêm quyền Android.

## Đề xuất

Thử mô hình nhỏ nhận riêng âm thanh “Z ơi” ngay trên máy. Bắt đầu khi **mở Z, màn hình sáng và đã mở khóa**. Khi phát hiện câu gọi, rung nhẹ hoặc phát tiếng báo ngắn. Chờ tín hiệu rồi nói câu lệnh. Nếu chủ máy nói liền một mạch, đoạn đầu có thể mất khi chuyển mic. Đo riêng lỗi này trước khi chọn trải nghiệm cuối cùng.

Bước đầu chỉ đo số lần phát hiện. Sau khi đạt ngưỡng mới nối với [Một lệnh hoặc Hội thoại](VOICE-COMMANDS.md). Gọi đúng tên chỉ được mở một lượt nghe. Giọng nói từ tivi, người khác hoặc bản phát lại đều có thể đánh lừa máy. Không lấy từ khóa làm bằng chứng nhận diện chủ máy, xác nhận giao dịch hay cho phép gửi sang PC.

## Vì sao cần mô hình riêng

| Phương án | Quan sát | Quyết định thử |
|---|---|---|
| Bật lại liên tục Google SpeechRecognizer | [Android](https://developer.android.com/reference/android/speech/SpeechRecognizer) cảnh báo có thể truyền âm thanh tới máy chủ và API không dành cho nhận giọng liên tục vì điện năng và băng thông. | Giữ cho từng lượt có chủ ý sau khi gọi. |
| Chờ bản chép tiếng Việt của Vosk | [vosk-model-small-vn-0.4](https://alphacephei.com/vosk/models) có giấy phép Apache 2.0, công bố khoảng 32 MB nén. Từ điển thiếu cách viết tên Z. Đã thử trên máy phát triển bên dưới. | Loại cách so khớp chữ trực tiếp trong bản thử đầu. |
| Mô hình nhận từ khóa có sẵn | Danh mục [sherpa-onnx KWS](https://k2-fsa.github.io/sherpa/onnx/kws/pretrained_models/index.html) được kiểm tra liệt kê tiếng Anh, Trung và song ngữ Trung–Anh. [openWakeWord](https://github.com/dscripka/openWakeWord#pre-trained-models) tập trung vào tiếng Anh. | Chưa có bằng chứng mô hình đóng gói sẵn nhận tốt từ khóa tiếng Việt này. |
| Phân loại âm thanh bằng mô hình riêng | [MediaPipe Audio Classifier trên Android](https://ai.google.dev/edge/mediapipe/solutions/audio/audio_classifier/android) hỗ trợ luồng âm thanh và mô hình tương thích. Cần dữ liệu và công huấn luyện, có thể chạy không mất phí theo lượt. | Ưu tiên thử mô hình LiteRT nhỏ, so cùng điều kiện với bộ so khớp mẫu âm thanh cá nhân. |

## Phép thử trên dữ liệu tổng hợp

Đã kiểm tra bằng API `vosk_model_find_word` trên mô hình trên. Có “ơi”, “di”, “dê”, “trợ”, “lý”. Kết quả cho “z”, “zét”, “dét”, “zê”, “zee” và “zed” là `-1`. Ép danh sách câu nhận dạng không bổ sung cách phát âm còn thiếu.

Trên Linux, dùng eSpeak NG qua `espeakng-loader 0.2.4`, ba lựa chọn `vi`, `vi-VN-x-central` và `vi-VN-x-south`, tốc độ 135 và 175 từ/phút. Mỗi câu có sáu mẫu. FFmpeg chuyển sang PCM mono 16 kHz 16 bit. Vosk 0.3.45 nhận từng câu độc lập với từ điển mặc định. Không dùng ghi âm người thật, tài khoản hay mic.

| Nhóm câu | Số mẫu | Kết quả chép đúng nguyên văn |
|---|---:|---:|
| “Z ơi” | 6 | 0 |
| “dét ơi”, “zét ơi”, “di ơi” | 18 | 0 |
| “chào Z”, “trợ lý ơi” | 12 | 0 |
| Đối chứng “chị ơi”, “dì ơi”, “gì ơi”, “đi thôi” | 24 | 0 |

Ngay cả nhóm đối chứng cũng bị chép sai. Vì vậy chỉ có thể kết luận tổ hợp giọng tổng hợp và bộ chép chữ này không đủ tin cậy để bật mic. Ví dụ “di ơi” và “dì ơi” đều có lần ra “dưới đây”. Thêm các bản chép sai ấy vào danh sách kích hoạt dễ gọi nhầm. Chưa thể suy ra độ chính xác với giọng chủ máy, mức hao pin hoặc hiệu quả của mô hình nhận từ khóa. V1 và V2 dùng bộ nhận khác.

## Thiết kế Android nếu triển khai

1. **Thử trong app.** Công tắc mặc định tắt. Chỉ mở mic khi màn hình Z đang hiện và có quyền. Dừng khi thoát, tắt màn hình, khóa máy, có cuộc gọi, báo thức, thu hồi quyền hoặc bấm Dừng. Không tự chạy sau khởi động máy.
2. **Xử lý trên máy.** Một chủ mic dùng AudioRecord. Thử khung âm thanh 20 ms và cửa sổ trượt khoảng 1 giây trong RAM. Chỉ lưu số đếm thử khi người dùng đồng ý. Không lưu âm nền, không gửi đoạn trước câu gọi. Đợi tín hiệu vượt ngưỡng ở nhiều khung liên tiếp. Tạm ngừng phát hiện khi Z đang nói và một khoảng ngắn sau đó để tránh tự gọi lại.
3. **Bàn giao mic.** Đóng AudioRecord trước khi bắt đầu nhận lệnh. Dùng cùng khóa phiên của app và Z nổi, bỏ tín hiệu cũ. Xử lý trường hợp [Android trả dữ liệu im lặng do ứng dụng khác dùng mic](https://developer.android.com/media/platform/sharing-audio-input). Nếu không thể mở lượt nghe, báo rõ và giữ cách chạm mic. Tách tùy chọn dùng Google cho câu lệnh sau tiếng báo vì dịch vụ có thể dùng mạng.
4. **Khi dùng app khác.** Cần duyệt riêng trước khi mở rộng. Tạo [dịch vụ tiền cảnh loại microphone](https://developer.android.com/develop/background-work/services/fgs/service-types#microphone) từ màn hình đang hiển thị, sau khi có RECORD_AUDIO. Với đích Android 14 trở lên cần khai báo FOREGROUND_SERVICE_MICROPHONE. Hiện trạng thái và nút Dừng dễ tìm cả trên Z và thông báo. Không dùng dịch vụ báo thức hoặc phát nhạc thay thế.
5. **Kiểm tra hạn chế Android.** Quyền dùng mic khi app đang hiện chịu [giới hạn khởi chạy dịch vụ từ nền](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start). Có cửa sổ nổi không bảo đảm được mở [Activity từ nền](https://developer.android.com/guide/components/activities/background-starts). Thử riêng Android 14, 15 và phiên bản trên máy đích. Khi hệ thống chặn, chỉ báo trên Z nổi hoặc thông báo để người dùng chạm mở mic. Không tự bật màn hình.

## Tiêu chí đề xuất trước khi dùng hằng ngày

- Chốt cách đọc “Z” chủ máy hay dùng. Nếu được phép, lấy mẫu riêng cho huấn luyện và kiểm tra ở các ngày khác nhau, có cách xóa mẫu. Thử thêm “Chào Z” nếu câu ngắn dễ nhầm. Đưa “chị ơi”, “dì ơi”, “gì ơi”, “đi thôi”, tiếng Z đọc và tivi vào nhóm dễ nhầm.
- Đếm ít nhất 100 lần gọi mỗi điều kiện, khoảng cách 0,5–2 m. Mục tiêu ban đầu là nhận đúng ít nhất 95% trong yên tĩnh, 85% khi có tiếng nền. Ghi trung vị và phân vị 95 của thời gian từ cuối câu gọi tới lúc mic sẵn sàng, mục tiêu phân vị 95 dưới 1 giây.
- Chạy tối thiểu 24 giờ âm thanh đối chứng có sự đồng ý. Mục tiêu tối đa một lần gọi nhầm mỗi tám giờ và **không có lệnh ghi hoặc gửi nhầm**. Kiểm tra thu hồi mic, khóa máy, thông báo, nhạc, Bluetooth, đổ chuông, tiết kiệm pin và mất mạng.
- So ba cặp thử 60 phút bật và tắt tính năng trên cùng điện thoại, màn hình, độ sáng, tải và mạng. Đo mAh nếu máy hỗ trợ, nhiệt độ và CPU. Mục tiêu thử là mức hao pin tăng dưới một điểm phần trăm mỗi giờ. Chưa đo trên máy thật.

Các ngưỡng là đề xuất để quyết định có tiếp tục. V3 chưa được triển khai hoặc duyệt thêm quyền.

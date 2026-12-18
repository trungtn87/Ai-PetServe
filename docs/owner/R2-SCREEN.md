# R2 · Xem và điều khiển app trên trạm

Điện thoại chính xem ảnh màn hình của app đang theo dõi trên trạm (ví dụ app tự gửi SMS của bạn), chạm lên ảnh để trạm chạm đúng chỗ đó, hoặc bấm nút theo tên. Ảnh mới về sau khoảng 1–2 giây.

## Giới hạn

- Chỉ làm trên app đã chọn ở phần **Theo dõi app tự gửi SMS** của trạm. Tên app không đi theo lệnh, nên lệnh không mở hay chạm được app khác.
- Đang hiện app khác trên trạm (ngân hàng, tin nhắn…) thì trạm không chụp và không chạm, chỉ báo để bạn bấm **Mở app**.
- Chỉ nhận lệnh có chữ ký từ điện thoại chính đã ghép cặp. AI trong chat không gọi được các lệnh này.
- Trạm cần đúng một cửa sổ app đang theo dõi. Khi có bàn phím mềm, chia đôi màn hình, hình trong hình, lớp phủ Trợ năng hoặc cửa sổ phía trên che vùng ảnh, trạm từ chối xem và chạm. Đóng phần che trên trạm rồi bấm **Làm mới**.
- Ảnh và điểm chạm cùng tính trong phần cửa sổ đã bỏ thanh trạng thái và thanh điều hướng. Android 14 trở lên chụp riêng cửa sổ. Android 11–13 cắt từ ảnh màn hình trong bộ nhớ. Trạm kiểm tra lại cửa sổ trước khi trả ảnh. Lớp phủ mà Android không báo cho Trợ năng hoặc chỉ xuất hiện giữa hai lần kiểm tra vẫn có thể lọt vào ảnh trên Android 11–13.
- Không chạm vào ô nhập chữ và ô mật khẩu. Nút chứa các ô này cũng bị loại khỏi danh sách và lệnh bấm theo tên. Không buộc dừng app.
- Ảnh chỉ đi qua Tailscale tới điện thoại chính và chỉ nằm trong bộ nhớ của màn hình điều khiển. Không lưu tệp, không đưa lên Drive, không gửi cho AI.
- Mỗi lần mở app, chạm hay bấm nút đều hiện trên trạm (giờ, điện thoại nào, việc gì), giữ 20 việc gần nhất cho tới khi tắt app.
- Trạm vẫn chỉ chạy khi điện thoại chính hỏi, không báo liên tục.

## Cài trên trạm (một lần)

Từ Z2, phần trạm chạy trong app **Z mini**: các bước dưới làm trong Z mini, và mục Trợ năng tên là **Z mini: điều khiển app trên trạm**. Xem [Z-MINI.md](Z-MINI.md).

Cần Android 11 trở lên.

1. Mở Máy tính, chọn Trạm ở nhà. Ở phần **Theo dõi app tự gửi SMS**, chọn app nếu chưa chọn.
2. Ở dòng **Cho điện thoại chính xem và chạm vào app**, bấm **Bật**. Cài đặt mở trang Trợ năng; chọn **PetServe Z: điều khiển app trên trạm** rồi bật.
3. Android 13 trở lên, nếu mục bị mờ hoặc báo "cài đặt bị hạn chế": vào Cài đặt, Ứng dụng, PetServe, bấm dấu ba chấm góc trên, chọn **Cho phép cài đặt bị hạn chế**, rồi làm lại bước 2. Trên MIUI/HyperOS mục này có thể nằm ở Thông tin ứng dụng.
4. Khóa màn hình của trạm phải là **Không có** hoặc **Vuốt**. Có mã PIN, hình vẽ hay mật khẩu thì trạm không mở khóa được và sẽ báo.

Khi điện thoại chính ra lệnh, trạm tự bật màn hình (sáng khoảng 1 phút) và vuốt mở khóa nếu chỉ khóa bằng vuốt.

## Dùng trên điện thoại chính

1. Mở Máy tính. Thẻ **App gửi SMS** có nút **Xem và điều khiển app**.
2. Màn hình điều khiển lấy ảnh ngay. Chạm lên ảnh để trạm chạm cùng chỗ; dấu tròn xanh cho biết chỗ vừa chạm.
3. Hàng nút bên dưới là các nút đọc được trên màn hình app; bấm để trạm bấm đúng nút đó.
4. **Làm mới** lấy ảnh mới. **Mở app** đưa app đang theo dõi lên trên cùng.

## Lệnh trong giao thức trạm

`screen.view`, `screen.open`, `screen.tap` (`x`, `y` từ 0 đến 1), `screen.press` (`text`, tối đa 80 ký tự). Kết quả có `screen`: ảnh JPEG base64 rộng tối đa 720 điểm, kích thước, các nút và giờ chụp. Lỗi màn hình (chưa bật Trợ năng, khóa mã, app khác ở trên, không thấy nút) không tính vào khóa 1 phút khi gửi lệnh sai.

## Thử

- Bật Trợ năng, chọn app, từ điện thoại chính bấm Làm mới: thấy đúng màn hình app.
- Chạm lên một nút trên ảnh: app trên trạm đổi theo, ảnh mới về.
- Trên trạm mở app khác: điện thoại chính báo app khác, không thấy ảnh app đó; bấm Mở app thì app theo dõi lên lại.
- Đặt khóa PIN trên trạm: điện thoại chính báo màn hình khóa bằng mã.
- Danh sách việc trên trạm có từng lần chạm và bấm.

### Kiểm tra giới hạn Trợ năng R2

- [x] Ngày 18/12/2026, Z mini qua 10 ca JVM (`:app:testDebugUnitTest`), `flutter analyze`, 3 ca `flutter test` và build APK debug. Hai tệp `screen_control_test.dart` và `screen_control_screen_test.dart` ở thư mục gốc qua 12 ca với Flutter 3.50.1.

- [ ] Trên máy trạm, mở bàn phím, chia đôi màn hình, bật hình trong hình hoặc cho thông báo nổi che app. Thử từng trường hợp với **Làm mới**, chạm và bấm theo tên. Trạm phải từ chối, không trả ảnh mới.
- [ ] Đóng lớp che và làm mới. Ảnh không có hai thanh hệ thống. Nút gần mép ảnh vẫn bấm đúng.
- [ ] Chạm ô nhập và ô mật khẩu. Bàn phím không mở. Nút chứa ô nhập không hiện và không bấm được theo tên.

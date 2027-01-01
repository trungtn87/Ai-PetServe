# Chuyển tệp và tải nhạc bằng Z Desk

## Kết nối lần đầu

Mở Z Desk trên PC, bật nhận lệnh và ghép cặp điện thoại trong mục điều khiển máy tính. Dùng địa chỉ Tailscale của PC khi hai thiết bị ở khác mạng. Cả hai thiết bị cần kết nối được với nhau. Nếu đang dùng Z Desk bản cũ, dừng bộ nhận lệnh cũ rồi bật lại từ bản mới.

## Gửi tệp

- **Điện thoại → PC.** Trên Trang chủ của Z, mở **Máy tính → Chuyển tệp → Chọn tệp gửi tới PC**. Bạn cũng có thể chọn tệp trong ứng dụng khác rồi chia sẻ cho Z. Xem thư mục đích trên giao diện PC hoặc đổi bằng **Chọn thư mục nhận trên PC…**.
- **PC → điện thoại.** Trong Z Desk, chọn điện thoại đã ghép cặp, kéo tệp vào vùng gửi hoặc dùng nút chọn tệp. Z tự nhận và kiểm tra SHA-256. Trên Android 10 trở lên, Z lưu vào **Download/PetServe** và thêm “ (2)”, “ (3)”… nếu trùng tên. Chạm thông báo hoàn tất để mở tệp hoặc dùng **Lưu bản sao vào…** trong Chuyển tệp. Trên Android cũ hơn, dùng **Lưu vào…** để chọn nơi lưu.
- Giữ Z Desk chạy. Z chuyển tiếp khi bấm Home, khóa màn hình hoặc vuốt khỏi đa nhiệm. Thông báo **Chuyển tệp** hiện tên, phần trăm và số việc còn lại. Chạm để xem hàng chuyển hoặc bấm **Hủy** để hủy đúng tệp trên cả hai máy. Khi mất mạng, Z báo **Chờ mạng** và tiếp tục từ phần đã chuyển khi kết nối lại.
- Trên điện thoại chính đã ghép, Android lên lịch kiểm tra tệp mới mỗi 15 phút khi có mạng. Không có tệp mới thì Z im lặng. Android có thể hoãn lịch khi máy ngủ hoặc tiết kiệm pin. Mở **Máy tính → Chuyển tệp** để làm mới ngay. Gỡ ghép để dừng lịch.

## MIUI · Tự khởi động

Trong Cài đặt, tìm **Tự khởi động** và bật cho PetServe Z để máy cho phép Z chạy lại sau khi khởi động. Bật thông báo **Chuyển tệp** để theo dõi tiến độ.

## Tải nhạc

Trên Windows x64, bấm **Cài bộ tải nhạc YouTube trên PC** một lần (khoảng 68 MB). Trong chat hoặc cửa sổ nổi của Z (kể cả khi đã đóng app chính), dán liên kết của một video rồi gửi. Từ 2.56.0 không cần thêm chữ nào và không dùng AI. Kèm chữ thường ngày như “tải giúp mình” hay chữ của nút Chia sẻ YouTube cũng được. Câu còn chữ lạ, ví dụ tên bài, thì Z hiện nút **Tải nhạc từ link này**. Câu bảo đừng tải thì Z không tải. PC cần Internet để tải. Theo dõi tiến độ ở **Máy tính → Chuyển tệp**. Khi hoàn tất, âm thanh xuất hiện trong thư viện nhạc trên điện thoại và có thể mở bằng **Phát ngay**.

Trên Android 10 trở lên, mở **File của bạn → Bộ nhớ trong → Music → PetServe** để đổi tên, chia sẻ hoặc xóa bài. Tệp ở đây vẫn còn sau khi gỡ Z. Với bài tải bằng phiên bản cũ hoặc trên Android đời trước, mở **Máy tính → Chuyển tệp → Lưu bản sao vào…** tại bài đã tải và chọn nơi lưu.

### Tên bài và thẻ nhạc

Khi phát nhạc, Android hiện thẻ nhạc trong thanh thông báo và trên màn hình khóa. Nếu thẻ không hiện, trang **Nhạc trên máy** ghi lý do.

Bài tải bằng Z Desk bản cũ có thể mất chữ có dấu trong tên. Mở **Nhạc trên máy** khi có mạng, Z dùng link video đã lưu trong lượt tải để hỏi YouTube tên gốc, mỗi bài một lần, rồi nhớ trên máy. Chỉ tên trong Z và trên thẻ nhạc đổi. Tệp trong Music/PetServe giữ nguyên tên cũ. Video đã gỡ, riêng tư hoặc không cho nhúng thì tên giữ như cũ; tải lại bài đó để có tên đúng.

- [ ] Phát một bài, kéo thanh thông báo xuống rồi khóa màn hình: thấy thẻ nhạc ở cả hai chỗ, nút dừng và chuyển bài chạy.
- [ ] Mở **Nhạc trên máy** khi có mạng: các bài vỡ chữ hiện lại tên đúng sau vài giây. Đóng app, tắt mạng, mở lại: tên vẫn đúng.

Trong chat điện thoại, Z dùng hội thoại gần đây và trạng thái phát để hiểu yêu cầu nhạc. Ví dụ, khi đang nghe nhạc, “cho qua bài này đi” có thể chuyển sang bài tiếp theo. Lúc mất mạng, các lệnh ngắn như “mở nhạc”, “tạm dừng nhạc” và “tắt nhạc” vẫn điều khiển trình phát.

## Kiểm tra và quay lại

Thử gửi một tệp nhỏ theo mỗi chiều, sau đó gửi tệp lớn hơn và ngắt kết nối giữa chừng. Mở lại ứng dụng và so kích thước hoặc mã SHA-256 của bản nhận với bản gốc. Với nhạc, thử phát sau khi điện thoại ngắt mạng. Nếu cần quay lại bản PC trước, dừng bộ nhận lệnh rồi mở lại bản cũ với cấu hình ghép cặp hiện có. Các tệp đã lưu nằm trong thư mục đích đã chọn.

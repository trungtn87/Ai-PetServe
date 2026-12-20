# Z mini · App riêng cho trạm ở nhà

Z mini là app gọn cho điện thoại phụ luôn bật ở nhà. Nó chỉ làm việc của trạm: nhận lệnh có chữ ký từ điện thoại chính qua Tailscale, gửi Wake-on-LAN để bật máy tính, theo dõi app tự gửi SMS, và cho điện thoại chính xem và chạm vào app đó (R2).

Z mini không có AI, chat, Drive, nhạc, báo thức hay Z nổi.

## Quyền

Chỉ các quyền trạm đã dùng trước đây trong PetServe Z:

- Internet, dịch vụ chạy nền có thông báo, thông báo, miễn tối ưu pin.
- Quyền truy cập dữ liệu sử dụng: biết app tự gửi SMS còn chạy không.
- Đọc SMS: chỉ đếm số tin đã gửi và giờ gửi gần nhất, không đọc nội dung hay số điện thoại.
- Trợ năng: chụp màn hình, đọc nút và chạm vào app đang theo dõi khi điện thoại chính ra lệnh.
- Nhận sự kiện khởi động máy: tự chạy lại trạm sau khi điện thoại khởi động lại.

Không có camera, mic hay quyền hiện trên app khác.

## Cài trên trạm (một lần)

1. Tải artifact **Z-mini-APK-N** từ lần build mới nhất của nhánh main trên GitHub Actions, giải nén và cài tệp `Z-mini-….apk`.
2. Cài Tailscale trên trạm nếu chưa có, đăng nhập cùng tài khoản với điện thoại chính.
3. Mở Z mini, gạt **Bật trạm** sang bật và cho phép thông báo. Nếu dòng pin báo **Tiết kiệm pin có thể làm trạm ngủ**, bấm **Bỏ**.
4. Ở phần **Theo dõi app tự gửi SMS**, chọn app, cấp quyền truy cập dữ liệu sử dụng và quyền đọc SMS khi được hỏi.
5. Ở dòng **Cho điện thoại chính xem và chạm vào app**, bấm **Bật**, chọn **Z mini: điều khiển app trên trạm** trong Trợ năng rồi bật.
6. Android 13 trở lên, nếu mục bị mờ hoặc báo "cài đặt bị hạn chế": vào Cài đặt, Ứng dụng, Z mini, bấm dấu ba chấm góc trên, chọn **Cho phép cài đặt bị hạn chế**, rồi làm lại bước 5.
7. Khóa màn hình của trạm để **Không có** hoặc **Vuốt**, như R2.

## Ghép lại điện thoại chính (một lần)

Z mini có khóa trạm riêng, nên điện thoại chính phải ghép lại:

1. Trên Z mini, ở phần **Ghép điện thoại chính**, bấm **Hiện mã QR** (trạm phải đang bật và thấy Tailscale). Mã dùng được một lần trong 5 phút.
2. Trên điện thoại chính, mở PetServe Z, vào Máy tính, mục Trạm ở nhà, quét mã QR như lần ghép đầu.
3. Đối chiếu tên máy và IP Tailscale trong hộp xác nhận với máy đang hiện QR. Nếu đúng, bấm **Ghép cặp**. Nếu lạ, bấm **Thôi** để không gửi yêu cầu. Bước này cũng áp dụng khi ghép Z Desk.
4. Bấm làm mới trạng thái trạm để kiểm tra.

## Chạy nền và khởi động lại

- Trạm chỉ mở cổng trên IP Tailscale và kiểm tra cả IP nguồn. Nếu Z mini tự chạy trước khi Tailscale có IP, trạm chờ và thử lại mỗi 10 giây. Có thể tắt công tắc để dừng chờ. Khi trạm đang chạy, cứ 30 giây trạm xem lại IP Tailscale. Nếu IP đổi, trạm đóng cổng cũ và mở lại trên IP mới. Mất IP tạm thời thì trạm giữ cổng cũ. Sau khi IP đổi, điện thoại chính cần quét lại mã QR của trạm.
- Lệnh tạo trước khi trạm bật lại sẽ bị từ chối. Nếu thấy báo lệch giờ, kiểm tra giờ tự động trên hai máy rồi gửi lệnh mới.
- Khi trạm bật, thanh thông báo có dòng **Z mini đang chạy**. Vuốt tắt màn hình app thì trạm vẫn chạy.
- Máy khởi động lại hoặc Z mini được cập nhật thì trạm tự chạy lại nếu lần trước đang bật. Gạt **Bật trạm** sang tắt thì sau khi khởi động lại trạm cũng không tự chạy.
- Một số máy (MIUI/HyperOS, ColorOS…) chặn app tự chạy sau khởi động. Nếu khởi động lại mà không thấy thông báo Z mini, bật **Tự khởi chạy** cho Z mini trong cài đặt của máy.

## Kiểm tra R1 và Z1 + Z2

- [x] Thử tự động bằng dữ liệu giả và kết nối nội bộ trên máy thử. Mã QR ngoài dải bị loại, mã hợp lệ chỉ dùng một lần trong 5 phút. Lệnh cũ bị từ chối sau khi tạo lại trạm. Gói sai từ IP khác không khóa điện thoại đã ghép.
- [ ] Đổi IP Tailscale của trạm khi trạm đang chạy (đăng xuất rồi đăng nhập lại Tailscale). Trong khoảng 30 giây, màn hình trạm hiện IP mới và nhận lệnh trên IP đó.
- [ ] Thử trên hai điện thoại. Đối chiếu IP rồi hủy và quét lại. Kiểm tra trạng thái qua Tailscale trước và sau khi khởi động lại trạm. Kiểm tra không kết nối được bằng IP Wi-Fi của trạm.

## PetServe Z trên máy trạm

Từ Z2, PetServe Z không còn chế độ trạm và bỏ các quyền đọc SMS, dữ liệu sử dụng, Trợ năng và bỏ tiết kiệm pin. Máy từng làm trạm trong PetServe Z sẽ tự chuyển về điện thoại chính và hiện lời nhắc cài Z mini. Thử Z mini xong, có thể gỡ PetServe Z khỏi máy trạm.

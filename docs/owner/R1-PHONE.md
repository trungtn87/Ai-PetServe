# R1 trên điện thoại: điều khiển máy tính từ xa

Phần máy tính (Z Desk) nằm ở PR R1 của thư mục `desktop/`. Phần này là app PetServe Z.

## Hai vai

- **Điện thoại chính**: mở biểu tượng máy tính trên thanh trên cùng. Từ đây bật máy, tắt máy,
  khởi động lại, cho ngủ, hủy lệnh và mở UltraViewer để lấy ID và mật khẩu.
- **Trạm ở nhà**: điện thoại phụ luôn cắm sạc, nối Wi-Fi nhà. Nó nhận lệnh có chữ ký qua
  Tailscale và gửi gói Wake-on-LAN vào mạng nhà để bật máy tính.

## Cài một lần

1. Cài Tailscale trên máy tính, điện thoại chính và điện thoại phụ, đăng nhập cùng một tài khoản.
2. Máy tính: bật Wake-on-LAN trong BIOS và trong cài đặt card mạng dây của Windows.
3. Máy tính: chạy `zdesk serve`, rồi `zdesk pair`. Trên điện thoại chính, màn hình Máy tính,
   bấm "Quét mã máy tính" và quét mã hiện ra.
4. Điện thoại phụ: mở PetServe Z, màn hình Máy tính, chọn "Trạm ở nhà", bật trạm, bấm "Bỏ"
   ở dòng tiết kiệm pin, rồi "Hiện mã QR".
5. Điện thoại chính: ở mục Trạm ở nhà, bấm "Quét mã" và quét mã trên điện thoại phụ.

Để app trên điện thoại phụ luôn mở (có thể tắt màn hình), đừng vuốt tắt app.
Mở lại app sau khi khởi động lại điện thoại phụ thì trạm tự chạy.

## Quyền Android thêm cho R1

- `CAMERA`: quét mã QR ghép cặp.
- `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`: điện thoại phụ xin bỏ tiết kiệm pin để trạm không ngủ.
- Dịch vụ nền loại `specialUse` cho trạm (quyền `FOREGROUND_SERVICE_SPECIAL_USE` đã có sẵn).

## An toàn

- Mỗi lệnh ký Ed25519, có giờ gửi (lệch tối đa 2 phút) và mã riêng. Lệnh gửi lại lần hai bị từ chối.
- Mã QR ghép cặp dùng một lần trong 5 phút. Mỗi máy nhận tối đa 5 điện thoại.
- Khóa của điện thoại nằm trong kho an toàn của Android, không lên Drive hay Git.
- ID và mật khẩu UltraViewer đi về dạng gói kín chỉ điện thoại chính mở được. App chỉ hiện
  trong hộp thoại, không lưu, không đưa qua AI.

## Còn lại

- Đường dự phòng qua Drive Hub khi Tailscale không nối được: chưa làm.

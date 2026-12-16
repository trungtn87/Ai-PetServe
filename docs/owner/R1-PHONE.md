# R1 trên điện thoại: điều khiển máy tính từ xa

Phần máy tính (Z Desk) nằm ở PR R1 của thư mục `desktop/`. Phần này là app PetServe Z.

## Hai vai

- **Điện thoại chính**: mở biểu tượng máy tính trên thanh trên cùng. Từ đây bật máy, tắt máy,
  khởi động lại, cho ngủ, hủy lệnh và mở UltraViewer để lấy ID.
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

## Theo dõi app tự gửi SMS trên trạm

Trạm còn theo dõi được một app trên chính nó, ví dụ app tự gửi SMS của bạn:

1. Trên điện thoại phụ, mở Máy tính, chọn Trạm ở nhà, phần **Theo dõi app tự gửi SMS**, bấm **Chọn app**.
2. Bấm **Cấp quyền** (mở Cài đặt, bật Usage access cho PetServe Z) và **Cho phép** (đọc SMS).
3. Chọn mốc **Báo khi im lặng quá** (1 giờ tới 2 ngày, mặc định 1 ngày).

Điện thoại chính có thẻ **App gửi SMS** ở màn hình Máy tính: app còn chạy không, số tin đã gửi
trong ngày và giờ tin cuối. Z hỏi trạm mỗi 15 phút khi app trên điện thoại chính còn chạy, và hiện
thông báo khi app bị buộc dừng, không chạy hay không gửi tin quá mốc đã chọn, hoặc khi trạm không
trả lời hai lần liền. Mỗi việc chỉ báo một lần, ổn lại rồi lặp lại mới báo tiếp.

Z chỉ đọc giờ gửi và app nào tạo tin. Không đọc nội dung tin, không đọc số nhận, không lưu gì
xuống máy hay Drive. Máy không cho biết app nào tạo tin thì Z đếm mọi tin đã gửi trên trạm và ghi
rõ như vậy.

## Quyền Android thêm cho R1

- `CAMERA`: quét mã QR ghép cặp.
- `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`: điện thoại phụ xin bỏ tiết kiệm pin để trạm không ngủ.
- Dịch vụ nền loại `specialUse` cho trạm (quyền `FOREGROUND_SERVICE_SPECIAL_USE` đã có sẵn).
- `PACKAGE_USAGE_STATS` (Usage access, bật tay một lần trong Cài đặt): trạm xem app tự gửi SMS còn chạy không.
- `READ_SMS`: trạm đếm tin đã gửi và giờ tin cuối. Chỉ đọc cột giờ và app tạo tin.
- Trợ năng (R2, bật tay trong Cài đặt): trạm chụp màn hình, đọc nút và chạm vào app đang theo dõi khi điện thoại chính ra lệnh. Xem [R2-SCREEN.md](R2-SCREEN.md).

## An toàn

- Mỗi lệnh ký Ed25519, có giờ gửi (lệch tối đa 2 phút) và mã riêng. Lệnh gửi lại lần hai bị từ chối.
- Mã QR ghép cặp dùng một lần trong 5 phút. Mỗi máy nhận tối đa 5 điện thoại.
- Khóa của điện thoại nằm trong kho an toàn của Android, không lên Drive hay Git.
- Z Desk chỉ đọc ID UltraViewer, không đọc mật khẩu: trong UltraViewer, tắt mật khẩu ngẫu nhiên và
  đặt mật khẩu riêng. ID đi về dạng gói kín chỉ điện thoại chính mở được, không đưa qua AI.
  (RustDesk dự phòng vẫn đặt mật khẩu mới mỗi lần; mật khẩu đó chỉ hiện trong hộp thoại, không lưu.)
- Điện thoại nhớ ID của lần đọc gần nhất (kèm giờ đọc) trong kho an toàn, hiện trên thẻ máy tính.
  Khi không lấy được ID mới (máy còn ở màn hình đăng nhập Windows, Z Desk chưa chạy), app hiện ID
  lần trước để bạn kết nối bằng mật khẩu riêng đặt trong UltraViewer. Bỏ ghép máy tính là quên ID.
  Một số bản UltraViewer có thể đổi ID sau khi khởi động lại, nên ID lần trước có thể cũ.

## Còn lại

- Đường dự phòng qua Drive Hub khi Tailscale không nối được: chưa làm.
- Báo khi app gửi SMS im lặng chỉ chạy lúc app trên điện thoại chính còn sống. Owner chọn không cần
  báo nền: máy chính hỏi thì trạm mới trả lời.

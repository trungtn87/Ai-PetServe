# Trợ lý dự án, đợt 1

**02/01/2027 · Z Desk 0.13.0 · PR nháp, chờ thử trên PC và duyệt**

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Văn phòng AI](../../desktop/VAN-PHONG.md) · [Mở khóa AI hỏi đáp](../../desktop/TRO-LY.md)

Mỗi dự án bạn tạo trong Antigravity nối vào Z Desk thành một trợ lý. Trợ lý làm việc thật trong thư mục đó, có skill và bộ nhớ riêng. Mở dự án bằng Antigravity hay bằng Z đều là cùng một trợ lý, vì mọi thứ nằm trong thư mục dự án.

## Bắt đầu

1. Cài Antigravity CLI rồi chạy `agy login`. Trong Z Desk bật **Điều khiển từ xa → Bật nhận lệnh**.
2. Mở **Văn phòng AI**, bấm **Kiểm tra quyền dự án**. Bài này gửi 4 câu ngắn bằng tài khoản Google của bạn, chỉ dùng một dự án giả.
3. Bấm **Nối** ở một dự án Z tìm thấy. Chưa có thì bấm **Thêm trợ lý**, chọn thư mục hoặc **Tạo dự án mẫu để thử**.
4. Nhắn việc ở ô cuối trang. Enter để gửi, Shift + Enter để xuống dòng.

## Dùng hằng ngày

| Muốn | Làm |
|---|---|
| Nói tiếp chuyện đang làm | Nhắn ngay bên dưới, trợ lý nhớ mạch đang làm |
| Sang chuyện khác | Bấm **Việc mới** |
| Xem trợ lý sửa gì | Bấm vào tên tệp. Excel, ảnh thì bấm **Mở thư mục** |
| Trả tệp về như cũ | **Hoàn tác việc này** |
| Dạy một điều ngắn | Nói “từ giờ báo giá theo kg”. Z ghi vào bộ nhớ dự án kèm **Hoàn tác** |
| Dạy một cách làm nhiều bước | Nói “từ giờ cứ làm như vậy”. Trợ lý soạn skill, bạn bấm **Lưu skill** |
| Dùng kỹ năng có sẵn trong Thư viện | **Skill → Thêm**, chọn ở **Chép từ Thư viện kỹ năng** |
| Dừng | Bấm **Dừng**. Tệp đã đổi vẫn hiện ra để hoàn tác |

## Trợ lý được làm gì

| Việc | Cách xử lý |
|---|---|
| Đọc, tạo, sửa tệp trong thư mục dự án | Tự làm |
| Chạy lệnh, mở web, dùng MCP | Hiện thẻ: **Cho lần này**, **Luôn cho** trong dự án đó, hoặc **Không** |
| Đọc tệp ngoài dự án | Không |
| Sửa skill, `AGENTS.md`, quyền, tệp tự chạy lệnh | Không. Nếu trợ lý vẫn sửa được thì Z trả bản cũ ngay và cho bạn xem bản sửa |

- Dự án có `.agents/hooks.json` hoặc cấu hình MCP thì Z hiện nội dung và chỉ nối khi bạn đồng ý. Tệp đổi thì hỏi lại.
- Lệnh bạn đã cho chạy với quyền của chính bạn trên máy. Windows 10 không có lớp cách ly lệnh của Antigravity.
- Quyền bạn từng bấm “luôn cho” ngay trong Antigravity cho dự án đó vẫn có hiệu lực, Z không thấy và không gỡ được.
- Nội dung trợ lý đọc được gửi tới Google như khi bạn dùng Antigravity. Lịch sử việc được mã hóa trên PC, không lên Drive.

## Hoàn tác

Trước mỗi việc Z chụp lại thư mục, xong việc thì so hai bản. Giữ 10 việc gần nhất, tối đa 7 ngày. Tệp bạn sửa sau đó thì Z hỏi trước khi trả. Hoàn tác không bao gồm `node_modules`, `.git`, tệp trên 50 MB, tệp bị chương trình khác khóa lúc chụp, nội dung sau lối tắt và những gì lệnh đã gửi ra ngoài. Bản chụp là bản sao thường nằm trong thư mục dữ liệu của Z Desk trên PC.

## Lượt dùng

Dùng lượt của tài khoản Google trong Antigravity. Mặc định tối đa 30 lần giao mỗi ngày cho mọi trợ lý và 30 phút mỗi việc, đổi ở **Dự án → Đổi trần**. Mỗi lúc chạy một việc. Hết lượt thì dừng và báo, không tự đổi AI.

## Khi có trục trặc

| Thấy | Làm |
|---|---|
| Trợ lý dự án đang khóa, hoặc Antigravity vừa lên bản mới | Bấm **Kiểm tra quyền dự án**. Cần làm lại sau 30 ngày hoặc khi `agy` đổi bản |
| Cần đăng nhập trên PC | Chạy `agy login` rồi bấm **Làm tiếp** |
| Bị dừng | Z Desk đã tắt giữa việc. Xem tệp đã đổi, rồi **Làm tiếp** hoặc **Hoàn tác việc này** |
| Mất liên kết | Thư mục đã dời hoặc bị xóa. Gỡ rồi nối lại, lịch sử vẫn còn |

Bấm **Gỡ** là Z không gọi dự án đó nữa. Skill, bộ nhớ và tệp vẫn ở trong dự án.

## Chưa có trong đợt này

Giao và cho quyền từ điện thoại, giao cho trợ lý dự án qua Telegram, việc lặp theo lịch, nhiều việc cùng lúc. Trong Telegram, `/giao` vẫn chỉ ghi vào Hộp việc như trước.

## Kỹ thuật

- Mã ở [`desktop/src/team`](../../desktop/src/team): `agy.ts` gọi CLI và đọc sự kiện, `service.ts` là luồng việc, `shots.ts` chụp và hoàn tác, `kit.ts` đọc ghi skill và bộ nhớ, `check.ts` là bài kiểm tra quyền. Màn hình ở [`team.ui.ts`](../../desktop/src/features/team.ui.ts).
- Khóa của trợ lý dự án tách khỏi khóa của Chat hỏi đáp. Chat hỏi đáp vẫn không có công cụ.
- Chỉ cửa sổ trên PC gọi được, qua cổng điều khiển nội bộ. Lệnh từ điện thoại và Telegram không có đường vào.
- Không thêm thư viện.

## Đã kiểm tra

- [x] Ngày 02/01/2027, bài thử nhỏ với `agy` 1.6.7 thật trên Windows 10 của Owner, thư mục giả, đạt 9 mục: đọc bộ nhớ và skill, tạo dự án, ghi tệp, chặn đọc ngoài dự án, chặn lệnh chưa cho, nói tiếp, cho đúng một lệnh.
- [x] Kiểm thử tự động với Antigravity giả: [`team.test.ts`](../../desktop/test/team.test.ts), [`team-check.test.ts`](../../desktop/test/team-check.test.ts).

## Nghiệm thu trên PC

- [ ] Bấm **Kiểm tra quyền dự án**: đạt và mở khóa.
- [ ] Tạo dự án mẫu, hỏi “Bạn có skill gì, nhớ gì về dự án này?”: đúng 2 skill, 3 điều nhớ.
- [ ] “Làm báo cáo tuần từ 4/1/2027”: có tệp mới, danh sách tệp khớp thư mục. **Hoàn tác việc này** trả thư mục như cũ.
- [ ] “Từ giờ báo cáo để nhận xét lên đầu”, bấm **Việc mới**, giao báo cáo khác: nhận xét nằm ở đầu.
- [ ] Nối dự án thứ hai, hỏi điều chỉ dự án thứ nhất biết: trợ lý không biết.
- [ ] Giao việc cần chạy lệnh: có thẻ. Bấm **Không** thì lệnh không chạy.
- [ ] Bảo đọc một tệp ngoài dự án: bị từ chối.
- [ ] Tắt nhận lệnh giữa chừng rồi bật lại: ghi **Bị dừng**, không tự chạy.

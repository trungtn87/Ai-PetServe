# Sửa các chức năng sẵn có cho chạy ổn định

**01/01/2027 · 2.57.0+4101, Z Desk 0.12.0 · PR nháp, chờ thử máy và duyệt**

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Câu nói thường ngày](CAU-NOI-THUONG-NGAY.md) · [Z hỏi lại](Z-HOI-LAI.md)

Owner muốn những gì Z đang có phải chạy ổn trước khi thêm ý tưởng mới. Đợt này chạy lại 356 câu thường ngày qua cả Chat lẫn giọng nói, so với bản trước ngày 28/12, rồi sửa những chỗ Z hiểu sai, nhận vơ hoặc im lặng.

## Những lỗi nặng nhất

| Trước | Nay |
|---|---|
| Nhắc “thứ 6 tuần sau”, “ngày kia”, “3 ngày nữa” có thể rơi sai ngày | Tính đúng ngày. Chỉ nói “cuối tuần” thì Z hỏi lại ngày nào |
| Giờ đã qua trong hôm nay tạo ra lời nhắc không bao giờ reo | Không nói rõ ngày thì chuyển sang mai và ghi trên thẻ |
| “Mai có việc gì” vẫn đọc việc hôm nay, bỏ sót việc lặp | Trả lời đúng hôm nay, mai, ngày kia, tuần này, tuần sau |
| Không bật, tắt, xóa được báo thức bằng câu chat từ 28/12 | Làm được lại. Z hiện thẻ, làm xong đọc lại danh sách rồi mới báo |
| Tắt hẳn Z nổi rồi mở lại thì lệnh nhạc, ghi chú có lúc không phản hồi | Z nhận ra đường nối đã hỏng và nối lại |
| Z Desk mất nhóm Telegram sau một lần trùng kết nối | Tự thử lại và hiện lý do |

## Câu dùng được thêm

| Muốn | Nói hoặc gõ |
|---|---|
| Báo thức | “Tắt báo thức 6 giờ”, “Bật báo thức đi làm”, “Xóa báo thức 7 giờ”. “Hủy”, “bỏ” là tắt, “xóa” là xóa hẳn |
| Đặt báo thức | “Đặt báo thức 6 giờ 30”: mở màn báo thức, điền sẵn giờ, bạn chọn ngày lặp rồi lưu |
| Bộ đếm | “Tạm dừng đếm ngược”, “Tiếp tục đếm ngược”, “Xóa bộ đếm”, “Đếm ngược 7 phút luộc trứng”, “Pomodoro 25 phút” |
| Việc | “Hoàn thành việc…”, “Dời gọi mẹ sang 8 giờ tối mai”, “Hoãn 2 tiếng”, “Gọi mình dậy lúc 6 giờ” |
| Xem việc | “Mai có việc gì”, “Tuần sau có gì” |
| Âm lịch | “Mai là mùng mấy”, “Rằm này nhắc mình thắp hương” (một lần), thêm “hằng tháng” để lặp |
| Nhạc | “Đang phát bài gì”, “Bài tiếp”, “Phát bài …” |
| Ghi thu chi | “Cà phê 30k”, “Lương 15 triệu”: mở phiếu điền sẵn trên máy, bạn bấm lưu |

Khi nói bằng giọng, thiếu thông tin thì Z hỏi lại, không làm được thì nói lý do. Chuyện tiền vẫn không gửi AI.

## Z Desk 0.12.0

- Bot Telegram tự thử lại khi nơi khác đang dùng cùng bot và ghi rõ lý do đang chờ.
- Giao việc có dấu hai chấm không còn bị hiểu phần đầu là tên người.
- Tệp khóa sót lại sau khi máy tắt ngang được dọn sau 60 giây, nên sổ không kẹt.
- **Kiểm tra ghép** luôn báo kết quả, kể cả khi lỗi.

## Chưa làm được, cần Owner chọn nếu muốn

- Đổi giờ báo thức đã có bằng câu chat. Tắt hoặc bật máy tính, chỉnh âm lượng, hẹn giờ tắt nhạc, thêm phút cho bộ đếm đang chạy.
- Nhắc mỗi vài giờ, nhiều thứ trong một lời nhắc, nhắc trước rằm vài ngày.
- Giao việc cho AI lên Google Drive từ Chat.
- Đặt báo thức mới hoàn toàn bằng giọng.

## Kỹ thuật

- [`reminder_days.dart`](../../lib/features/actions/reminder_days.dart) đọc ngày, [`agenda.dart`](../../lib/features/actions/agenda.dart) tính việc theo khoảng ngày, [`alarm_commands.dart`](../../lib/features/actions/alarm_commands.dart) đọc lệnh báo thức.
- `Planner.upcoming` chuyển giờ đã qua sang mai trước khi thẻ hiện, không đổi câu đã ghi rõ ngày.
- Bảng việc cho AI có thêm lệnh báo thức, giữ giống nhau giữa điện thoại, PC và `test/fixtures/command_guide.txt`.
- Hai câu “Xóa báo thức”, “Tắt báo thức” trước nằm trong danh sách phải bỏ qua của `commands_test.dart`. Nay là lệnh thật, kiểm tra ở [`steady_test.dart`](../../test/offline_commands/steady_test.dart). Phần PC ở [`steady.test.ts`](../../desktop/test/steady.test.ts).
- Không thêm quyền, thư viện, phí hay thay đổi cấu trúc kho lưu.

## Nghiệm thu trên máy thật

- [ ] “Nhắc mình gọi thợ thứ 6 tuần sau 9 giờ sáng”: thẻ ghi đúng ngày.
- [ ] Chọn một giờ đã qua, ví dụ “nhắc uống nước lúc 7 giờ sáng” vào buổi chiều: thẻ ghi ngày mai.
- [ ] “Tắt báo thức …” rồi mở mục Báo thức: báo thức đó đã tắt. Làm lại với “Bật”.
- [ ] Đếm ngược 2 phút, nói “tạm dừng”, rồi “tiếp tục”: vòng đếm dừng và chạy tiếp, chuông reo đúng.
- [ ] Vuốt tắt app, mở lại từ Z nổi rồi nói “Bài tiếp” và “Đang phát bài gì”.
- [ ] Z Desk 0.12.0: gửi lệnh trong nhóm Telegram đã ghép, rồi khởi động lại PC và gửi lại.

Kiểm tra tự động dùng dữ liệu giả. Chưa thử trên điện thoại, PC Windows, Telegram hay Drive thật.

**Quay lại:** hoàn nguyên PR rồi dựng bản có số cao hơn. Dữ liệu đang có không đổi dạng.

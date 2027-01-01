# Hẹn giờ và nhắc việc bằng câu nói thường ngày

**01/01/2027 · 2.55.0+4099 · PR nháp, chờ thử máy và duyệt**

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Chia việc ba ngả](BA-NGA.md)

Owner báo hai lỗi ngày 01/01/2027: Z nói “Đã bắt đầu đếm ngược 15 phút” mà không có bộ đếm nào chạy, và câu nhắc hằng ngày đơn giản không được nhận ra.

## Nguyên nhân

- **Đếm ngược.** Z chỉ nhận câu mở đầu bằng “đếm ngược” hoặc “hẹn giờ”, nên “tạo bộ đếm ngược…” bị bỏ qua. Câu “Đã bắt đầu” trong ảnh nhiều khả năng do AI của bản cũ tự viết. Phần đếm ngược trên máy chỉ báo đã chạy sau khi Android đặt được lịch.
- **Nhắc việc.** Z chưa hiểu “lên lịch nhắc”, và chưa coi số 23 trong “vào 23 hàng ngày” là giờ.

## Câu dùng được

| Muốn | Nói hoặc gõ |
|---|---|
| Đếm nhiều lượt | “Tạo bộ đếm ngược 15p liên tục 8 lượt”, “8 lượt đếm ngược 15 phút” |
| Có nghỉ giữa lượt | “Đếm ngược 15 phút nghỉ 2 phút 8 lượt” |
| Đếm một lượt | “Bật đồng hồ đếm ngược 20 phút”, “Đặt timer 5 phút” |
| Nhắc hằng ngày | “Lên lịch nhắc nhập thu chi vào 23 hàng ngày”, “Tối nào cũng nhắc mình khóa cửa lúc 22 giờ” |
| Nhắc theo tuần, tháng, năm | “Nhắc mình họp nhóm thứ 2 hàng tuần lúc 8 giờ sáng”, “Nhắc đóng tiền điện ngày 5 hàng tháng lúc 9 giờ sáng” |
| Nhắc một lần | “Hẹn 15 phút nữa nhắc mình tắt bếp”, “Lên lịch họp 9 giờ sáng mai” |

- Đếm ngược chạy ngay. Nhắc việc hiện thẻ để xem lại rồi bấm xác nhận.
- Thiếu thời lượng hoặc số lượt thì Z hỏi lại, không tự đoán.
- Nhắc lặp theo khoảng giờ, nhắc nhiều giờ hoặc nhiều thứ trong một câu: Z nói rõ là chưa làm được.

Từ 2.56.0, không cần nhớ các mẫu này. Câu Z chưa hiểu thì [AI đọc giúp rồi Z hỏi lại](Z-HOI-LAI.md).

## AI không được nhận vơ

AI trong Chat chỉ viết chữ. Khi bạn nhờ hẹn giờ, nhắc việc, báo thức hoặc mở nhạc mà AI trả lời kiểu “Đã bắt đầu đếm ngược”, Z thay bằng câu nói rõ là chưa làm và gợi ý câu mẫu. Lượt cũ kiểu này cũng không gửi lại cho AI hay chuyển sang PC. Phần nhận ra lời nhận vơ dựa trên mẫu câu, nên có thể còn sót cách nói lạ.

## Kỹ thuật

- [`phrases.dart`](../../lib/features/actions/phrases.dart) đưa câu nói về câu mẫu, [`action_claim.dart`](../../lib/features/ai_brain/action_claim.dart) chặn lời nhận vơ. Kiểm thử ở [`everyday_test.dart`](../../test/offline_commands/everyday_test.dart).
- Không thêm quyền, thư viện, lượt gọi AI hay thay đổi cấu trúc kho lưu.

## Nghiệm thu trên điện thoại

- [ ] “Tạo bộ đếm ngược 1 phút liên tục 2 lượt”: vòng đếm hiện và chuông reo đúng hai lượt.
- [ ] Tắt quyền Thông báo rồi thử lại: Z nói lý do, không báo đã chạy.
- [ ] “Lên lịch nhắc nhập thu chi vào 23 hàng ngày”: thẻ ghi 23:00, lặp hằng ngày.

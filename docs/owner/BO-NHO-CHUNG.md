# Bộ nhớ chung của Z · Đợt 1

**31/12/2026 · 2.52.0+4096, Z Desk 0.7.0 · PR nháp, chờ thử máy và duyệt**

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Z Desk](../../desktop/README.md#điều-z-nhớ)

Điện thoại và PC mỗi bên giữ đủ một bản **Điều Z nhớ**. Hai bản gặp nhau qua thư mục PetServe Z trên Google Drive, và qua Tailscale khi cả hai cùng bật. Đợt này chạy không cần AI. Từ Z Desk 0.8.0, AI trên PC dùng danh sách khi soạn báo cáo, sau khi [mở khóa trên PC](../../desktop/TRO-LY.md#mở-khóa-ai-trên-pc). Từ 2.53.0, câu hỏi trong Chat và giọng nói cũng kèm danh sách này, xem [chia việc ba ngả](BA-NGA.md). Từ 2.54.0, Z tự lưu điều đáng nhớ và nói tiếp chuyện giữa hai máy, xem [Đợt 2](BO-NHO-CHUNG-2.md).

## Cách dùng

- **Nhớ.** Trong Chat hoặc Z nổi, gõ `Nhớ giúp mình: báo cáo tuần viết dưới 80 từ`, `Ghi nhớ …` hoặc `Z nhớ là …`. Z lưu ngay, cho đổi nhóm và có **Hoàn tác**. Nói bằng giọng cũng được.
- **Hỏi.** `Z nhớ gì về báo cáo?` hiện đúng các điều liên quan. Có dấu hay không dấu đều được.
- **Quên.** `Quên chuyện báo cáo` hiện các điều khớp để chọn. Có 7 ngày để lấy lại, sau đó chữ bị xóa ở cả hai máy và hai tệp trên Drive. Lịch sử phiên bản của Drive có thể còn giữ bản cũ khoảng 30 ngày.
- **Màn Điều Z nhớ.** Điện thoại: Cài đặt → Google Drive → Điều Z nhớ. PC: trang Điều Z nhớ, cần bật nhận lệnh. Sửa, ghim, tắt tạm, gia hạn, quên và chọn khi có hai bản.
- **Bốn nhóm.** Về bạn, Cách làm, Dự án, Đang làm. Nhóm Đang làm tự hết hạn sau 14 ngày.
- **Ghi nhớ cũ.** Lần đầu mở màn, Z tách trang MemoryCore thành từng điều để chọn. Bấm Lưu xong, Z không đọc trang đó nữa. Google Sheet không bị sửa.

## Bên kia biết sau bao lâu

| Tình huống | Khi nào khớp |
|---|---|
| Cả hai cùng bật, app đang mở | Vài giây |
| Cả hai cùng bật, app không mở | Theo lượt hỏi PC chạy nền, khoảng 15 phút hoặc lâu hơn |
| Một bên đang tắt | Khi bên đó mở lại, lấy từ Drive |
| Mất mạng | Dùng bản trên máy, có mạng thì ghép |

## Giới hạn và cách bảo vệ

- Mỗi điều tối đa 300 ký tự, 300 điều đang dùng, mỗi tệp trên Drive dưới 512 KB. Phần gửi kèm AI tối đa 2.000 ký tự: điều ghim và Về bạn tối đa 1.000, thêm tối đa 5 điều khớp câu hỏi.
- Bộ lọc chặn khóa, mật khẩu, mã OTP, số thẻ, khoản thu chi và số đo sức khỏe trước khi ghi, trên cả hai máy. Câu hỏi sức khỏe, MoneyFlow và ghi chú riêng không đọc và không ghi vào danh sách này.
- Phần kèm AI được đánh dấu là thông tin tham khảo, không bỏ được bước duyệt nào. Khi soạn báo cáo trên PC, danh sách chỉ giúp hiểu tên và cách viết, không làm nguồn số liệu.
- Đồng bộ, nhớ, hỏi và quên không gọi AI.
- Tệp hỏng, sai phiên bản hoặc khác tài khoản Google thì dừng phần đó, giữ bản trên máy và hiện lý do. Không ghi bản trống đè lên bản có dữ liệu.
- Không thêm quyền Android, thư viện, dịch vụ hay phí.

## Kỹ thuật

- Mã: [điện thoại](../../lib/features/shared_memory/), [PC](../../desktop/src/memory/). Hai bên chạy chung [bộ bài thử ghép](../../test/fixtures/shared_memory_vectors.json).
- Điện thoại tạo sẵn `memory/chung-dien-thoai.v1.json` và `memory/chung-may-tinh.v1.json`, vì quyền `drive.file` chỉ thấy tệp do app tạo. Z Desk ghi đè nội dung trong tệp thứ hai, không tạo tệp mới hay đổi tên.
- Mỗi điều có bộ đếm sửa riêng cho từng máy (`p` và `d`) thay cho một số `rev` cộng mốc khớp gần nhất như phiếu thiết kế. Kết quả với người dùng như nhau: hai bên cùng sửa thì giữ cả hai bản, một bên sửa thì lấy bên đó dù đồng hồ lệch.
- Quên thắng sửa. Sau 7 ngày xóa chữ, giữ mã 180 ngày để máy lâu không mở không làm điều đó sống lại.
- Đường Tailscale dùng lệnh `memory.sync` trong kết nối đã ghép cặp. Z Desk bản cũ chưa có lệnh này thì điện thoại chỉ đi đường Drive.

## Nghiệm thu

Kiểm tra bằng dữ liệu giả đã đạt trên máy ảo Linux. Các dòng dưới chờ thử trên điện thoại và PC thật.

- [ ] **N1.** Nói "Nhớ giúp mình…" trên điện thoại, mở Z Desk thấy đúng điều đó.
- [ ] **N2.** Thêm trên Z Desk, tắt PC, mở app thấy đúng điều đó. Cần Google Drive cho máy tính và đã chọn thư mục PetServe Z.
- [ ] **N3.** Thêm 20 điều khi tắt mạng, có mạng lại đủ 20, không trùng.
- [ ] **N4.** Sửa một điều ở cả hai máy khi mất mạng, sau đó hiện "Có 2 bản", không mất chữ nào.
- [ ] **N5.** Quên ở một máy, máy kia mất theo.
- [ ] **N6.** Khóa, mật khẩu, OTP, số thẻ giả không lọt vào kho hay tệp Drive.
- [ ] **N7.** Thu chi, ghi chú riêng và sức khỏe không vào danh sách.
- [ ] **N8.** Với 300 điều giả, phần kèm AI không quá 2.000 ký tự và có đúng điều liên quan.
- [ ] **N9.** Đồng bộ, nhớ, hỏi, quên tạo 0 yêu cầu tới AI.
- [ ] **N10.** Ghi nhớ cũ hiện ra để xem lại, Google Sheet không đổi chữ nào.

**Chưa kiểm chứng:** Google Drive cho máy tính có giữ nguyên tệp khi Z Desk ghi đè để điện thoại đọc được hay không. Nếu không, hai bên vẫn khớp qua Tailscale khi cùng bật, và phần Drive cần sửa lại.

**Quay lại:** danh sách nằm trong tệp riêng, không đổi bảng dữ liệu đang có. Cài bản cũ thì Z đọc lại MemoryCore như trước.

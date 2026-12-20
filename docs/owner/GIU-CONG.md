# Giữ Cổng — Đấu AI · v0.1

[Lộ trình](../ROADMAP.md) · [Phiếu chốt](DECISIONS.md) · [Nghiệm thu](VALIDATION.md)

Game thủ cổng nhỏ trong PetServe Z, mở từ ô **Giữ Cổng** trên Trang chủ (sau Lịch sử chat). Bản v0.1 có 3 map vẽ tay và một AI chọn phương án theo luật; chưa gọi Gemini. Mục đích duy nhất của bản này: đọc đúng báo trước thì thắng được, và đội hình thắng ở map này có lý do rõ để chơi kém ở map khác.

## Đã chốt

Owner duyệt cả giai đoạn v0.1 ngày 20/12/2026 theo 7 đề xuất: robot nhanh 1 điểm; robot giáp chặn 6 sát thương mỗi phát; Pháo 80 điện, 30 sát thương mỗi 1,4 giây; được chỉnh số liệu và ô map trong khoảng 20%; thắng đẹp là lõi còn từ 8/12, chơi kém là thua hoặc mất thêm từ 4 máu; được gỡ tháp vừa đặt trong lượt chuẩn bị, hoàn đủ tiền; lối vào là ô thứ 10 trên Trang chủ; bàn giao bằng PR nháp, không thêm quyền Android.

Cùng ngày, Owner chọn **tăng máu cả ba loại robot lên 3 lần** (thường 105, nhanh 66, giáp 285) vì với số thiết kế, 2 tháp đã giữ trọn 12/12 máu và 56–74% cách xây ngẫu nhiên thắng. Tốc độ, điểm AI, tháp và điện giữ nguyên.

## Chỉnh trong quyền 20%

| Chỗ | Theo tài liệu | Bản này | Lý do |
|---|---|---|---|
| Map Đường chéo | ô xây ở (3,7) | dời sang (0,8) | Ô (3,7) phủ cả hai đường sát lõi, làm 16% cách xây ngẫu nhiên thắng; dời đi còn 8%. 1/8 ô xây. |
| Phương án AI | điền sau khi chốt giá | xem `assets/maps/*.json` | Đợt 1 chia 6/6 robot thường. Đợt 2–3 dồn hẳn một cánh, đúng ngân sách 18 và 25 điểm. |
| Khoảng cách robot ra cửa | chưa có | 0,8 giây, lệch tối đa 3 nhịp theo seed | Không thuộc số đã chốt. |

## Cách làm trong repo

| Phần | Thư mục |
|---|---|
| Lõi mô phỏng (Dart thuần, 30 nhịp/giây, seed cố định) | `packages/giu_cong/lib/core/` |
| Số liệu và 3 map | `packages/giu_cong/assets/` |
| Bot đo cân bằng | `packages/giu_cong/tool/balance.dart`, `test/balance_test.dart` |
| Giao diện (một CustomPainter, không ảnh) | `packages/giu_cong/lib/ui/` |
| Lối vào và nơi lưu kết quả | `lib/features/control_panel/`, `lib/features/giu_cong/` |

Chạy bot đo: `cd packages/giu_cong && dart run tool/balance.dart`. CI chạy `flutter test` trong `packages/giu_cong` và in bảng đo vào log.

Kết quả tốt nhất mỗi map và bản ghi 20 ván gần nhất lưu trên máy (SharedPreferences, khóa `giu_cong.records.v1`). Không lên Drive, không gửi AI, không gọi mạng.

## Thử trên điện thoại

- [ ] Mở Giữ Cổng từ Trang chủ, chơi hết mỗi map một ván (khoảng 3–5 phút ở ×1).
- [ ] Ở mỗi map, nói được vì sao mình thắng hoặc thua sau khi đọc màn kết quả.
- [ ] Mang cách xây đã thắng ở một map sang map khác, thấy nó kém đi và hiểu lý do.
- [ ] Đặt một báo thức reo giữa ván: game tự dừng, chuông và nhiệm vụ báo thức chạy như cũ, quay lại vẫn chơi tiếp được.
- [ ] Bàn vẽ mượt, không nóng máy rõ rệt trong một ván.

## Quay lại

Game không đổi dữ liệu nào khác của app. Gỡ bằng cách revert PR; kết quả ván trên máy chỉ bị bỏ lại.

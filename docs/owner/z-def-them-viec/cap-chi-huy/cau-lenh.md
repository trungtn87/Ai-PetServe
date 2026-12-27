# Câu lệnh cho Codex · Z def "Cấp chỉ huy"

Repo `trungtn87/ai-petserve`, gói `packages/z_def`. Đọc `AGENTS.md`, `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md` trước. Cách tách nhánh ở `../cau-lenh.md`.

Cùng thư mục có `mau-cap-chi-huy.png`, chụp từ bản thử dựng bằng đúng bộ nút và tranh của game. Con số trong hình là ví dụ, lấy theo câu lệnh này.

**Mục tiêu:** ván nào cũng lên cấp, thắng hay thua, ở chế độ nào. Mỗi cấp một món: học thuyết đổi lối đánh hoặc màu sơn cho tháp.

**Không làm:** thêm linh kiện hay lõi, đổi giá nâng cấp, đổi Cây tiến hóa, âm thanh, màn hướng dẫn, tranh mới.

## 1. Kinh nghiệm và cấp

| Việc | Kinh nghiệm |
|---|---:|
| Trận chiến dịch thắng / thua | 100 / 40 |
| Mỗi đợt Đánh tiếp đã qua | 10 |
| Máy đánh giúp, mỗi trận thắng | 30 |
| Lái máy thắng / thua, Săn trùm mỗi trùm đã hạ | 100 / 40, 60 |
| Khu Sinh tồn qua / chưa qua | 100 / 40 |

- Từ cấp L lên L+1 cần `300 + 60 × L`. Bắt đầu ở cấp 1. Sau cấp 24 vẫn lên cấp, mỗi cấp cần 1.740, không có quà.
- Bỏ trận giữa chừng thì không được gì. Mỗi trận chỉ cộng một lần, cả khi mở lại màn kết quả.
- **Tiến trình cũ được tính lại một lần:** mỗi bài chiến dịch đã thắng 100, mỗi tầng Lái máy đã qua 100, mỗi khu Sinh tồn đã qua 100. Vào game là có cấp và quà ngay. Màn Chỉ huy hiện một dòng "Đã tính từ tiến trình cũ" ở lần đầu.
- Đo từ bot thường chỉ chơi chiến dịch: cấp 6 ở Chương 8, cấp 12 ở Chương 16–17, cấp 18 ở Chương 27–28, cấp 24 ở Chương 42.

## 2. Quà mỗi cấp

- Học thuyết ở cấp 2, 4, 6, 8, 10, 14, 16, 18. Cấp 12 mở ô mang thứ hai.
- Màu sơn ở cấp 3, 5, 7, 9, 11, 13, 15, 17 và 19 tới 24.
- Món đã mở suy ra từ cấp, không lưu riêng.

## 3. Tám học thuyết

Mang tối đa một cái, từ cấp 12 là hai. Chọn ở màn Chỉ huy hoặc màn Chuẩn bị, đổi miễn phí, chốt lúc vào trận. Có tác dụng ở mọi bài chiến dịch từ Chương 6, cả Đánh tiếp và Máy đánh giúp. Sinh tồn và Lái máy không dùng.

| Cấp | Học thuyết | Được | Mất |
|---:|---|---|---|
| 2 | **Diệt trùm** | Tháp gây thêm 30% lên quái đầu đàn, trùm và bộ phận trùm | Quái khác chịu ít hơn 5% |
| 4 | **Đánh xa** | Tháp gây thêm 14% lên quái ở hàng 1–7 | Ít hơn 9% ở hàng 8–13 |
| 6 | **Thợ máy** | Máy của khu nạp 14 giây thay vì 20 | Không kích, Vá tường, Xung điện hồi chậm hơn 30% |
| 8 | **Ít mà tinh** | Đội mang tối đa 4 loại tháp: tháp gây thêm 11% | Mang từ 5 loại: ít hơn 6% |
| 10 | **Dồn hỏa lực** | Siêu tháp gây thêm 50% | Tháp khác ít hơn 6% |
| 14 | **Vốn sớm** | Đầu trận thêm 75 năng lượng | Năng lượng từ mỗi quái hạ được ít hơn 15%, làm tròn |
| 16 | **Bùng liên hồi** | Bùng sức hồi 13 giây thay vì 20 | Bùng sức đắt hơn 10%, làm tròn |
| 18 | **Phản công** | Tường dưới 60%: tháp gây thêm 35% | Tường trên 90%: ít hơn 5% |

- Các hệ số nhân với nhau, tính một lần ở đầu `_apply` khi có tháp nguồn, trước giáp và màng nhầy. Không áp cho kỹ năng, máy của khu hay máy chiến đấu.
- "Bùng sức" là `Order.overload`. "Siêu tháp" là `tower.surged`. Tên kỹ năng lấy đúng theo `Skill.label` đang có.
- Không mang học thuyết nào thì trận y hệt trước, từng số một.

## 4. Mười bốn màu sơn

Sơn riêng từng loại tháp, chọn ở màn Chỉ huy. Chỉ đổi màu tranh, không đổi sức. Dùng `ColorFilter.matrix` lúc vẽ, không thêm tranh. Chín số dưới đây là ba hàng đỏ, lục, lam, mỗi hàng ba hệ số R, G, B. Cột bù và độ trong giữ mặc định.

| Cấp | Tên | Hệ số |
|---:|---|---|
| 3 | Đồng cổ | `0.837, 0.468, -0.278, 0.021, 0.78, 0.102, 0.241, 0.002, 0.517` |
| 5 | Băng xanh | `0.558, 0.278, 0.028, 0.104, 0.941, 0.035, 0.126, 0.424, 0.767` |
| 7 | Đỏ lửa | `0.925, 0.386, 0.039, 0.066, 0.691, 0.022, 0.06, 0.2, 0.44` |
| 9 | Rừng sâu | `0.463, 0.231, 0.023, 0.104, 0.946, 0.035, 0.071, 0.237, 0.429` |
| 11 | Tím đêm | `0.683, 0.285, 0.029, 0.065, 0.673, 0.022, 0.105, 0.353, 0.777` |
| 13 | Cát vàng | `0.819, 0.483, 0.049, 0.124, 1, 0.042, 0.081, 0.27, 0.405` |
| 15 | Thép trắng | `0.375, 0.768, 0.077, 0.233, 0.932, 0.079, 0.24, 0.806, 0.235` |
| 17 | Hồng neon | `1.027, 0.355, 0.036, 0.059, 0.709, 0.02, 0.09, 0.302, 0.815` |
| 19 | Ngọc lam | `0.48, 0.2, 0.02, 0.102, 1.063, 0.035, 0.095, 0.32, 0.704` |
| 20 | Than đen | `0.254, 0.332, 0.033, 0.099, 0.487, 0.033, 0.107, 0.359, 0.204` |
| 21 | Đảo màu | `-0.653, 1.501, 0.151, 0.447, 0.401, 0.151, 0.447, 1.501, -0.949` |
| 22 | Lục bảo | `-0.021, -0.071, 1.093, 0.37, 0.869, -0.239, -0.653, 1.502, 0.151` |
| 23 | Hồng ngọc | `0.447, 1.501, -0.949, 0.056, 0.561, 0.383, 1.079, -0.072, -0.007` |
| 24 | Hoàng kim | `0.786, 0.748, 0.075, 0.178, 1.049, 0.06, 0.072, 0.241, 0.205` |

- Áp cho tháp trên sân, thẻ chọn tháp, cây và bảng đóng góp. Tháp đã ghép lấy sơn của loại tháp gốc. Tháp mờ lúc đặt, tháp bị khóa và lớp nháy khi bắn vẫn phải nhận ra được.
- Hai lớp màu chồng nhau thì gộp thành một ma trận, không `saveLayer`. Số lệnh vẽ không tăng.

## 5. Gắn vào code

- Tệp mới `lib/core/command.dart` (kinh nghiệm, cấp, danh sách quà, `Doctrine`, `Paint` đặt tên khác để khỏi trùng Flutter) và `lib/ui/command_view.dart`.
- `Game` nhận `Set<Doctrine> doctrines`, mặc định rỗng. `PlayScreen`, `Deputy` và bot chiến dịch truyền vào. `AreaGame` luôn rỗng.
- **Bản ghi:** `'rules': 16`, lưu tên các học thuyết. Bản ghi 15 trở xuống không có.
- **Bản lưu:** schema 10, một trường tùy chọn `command`: `{xp, doctrines, paints}`. Thiếu trường thì tính lại từ tiến trình cũ như mục 1. Tên học thuyết hay sơn lạ, hoặc chưa mở, thì bỏ qua chứ không làm hỏng bản lưu. Sao lưu Drive mang theo trường này.
- Cộng kinh nghiệm ở đúng chỗ đang gọi `Progress.finish`, `finishDeputy`, kết thúc Lái máy, và chốt khu Sinh tồn.

## 6. Giao diện

- **Màn Chỉ huy** theo hình mẫu: huy hiệu cấp, thanh kinh nghiệm, món của cấp sau. Hai tab Học thuyết và Sơn tháp. Tab Sơn tháp có hàng chọn tháp cuộn ngang, chỉ hiện tháp đã mở.
- **Lối vào:** một nút tròn ghi số cấp ở căn cứ, cạnh huy hiệu. Có món mới chưa xem thì có chấm đỏ.
- **Màn Chuẩn bị:** một hàng "Học thuyết" hiện cái đang mang, chạm để đổi ngay tại chỗ. Dưới tên có cả được và mất. "Ít mà tinh" ghi rõ đội hiện tại đang được hay mất.
- **Màn kết quả** của cả ba chế độ: một dải "Chỉ huy cấp 13 · +100" với thanh chạy từ mức cũ lên mức mới. Lên cấp thì hiện tên món vừa mở, chạm để tới màn Chỉ huy. Bật giảm hiệu ứng thì hiện luôn mức cuối.
- Trong trận: màn tạm dừng ghi học thuyết đang mang.
- Vừa màn 320 × 568 và 412 × 915, chữ ×1,3. Ô chạm cao ít nhất 44 điểm.

## 7. Đã đo

Bản thử trên #128 cộng Trùm ba hồi, bot thường, hạt 3 và 4, thắng ngay lần đầu, học thuyết bật suốt từ Chương 12.

| Mang | Chương 12–60 | Chương 61–120 |
|---|---:|---:|
| Không mang | 68,2% | 56,7% |
| Diệt trùm | 70,6% | 60,0% |
| Đánh xa | 67,8% | 55,7% |
| Thợ máy | 68,2% | 56,8% |
| Ít mà tinh | 71,0% | 59,5% |
| Dồn hỏa lực | 67,6% | 55,7% |
| Vốn sớm | 70,0% | 61,2% |
| Bùng liên hồi | 69,8% | 56,2% |
| Phản công | 70,0% | 58,5% |
| Diệt trùm + Vốn sớm | 72,0% | 60,7% |
| Diệt trùm + Ít mà tinh | 73,9% | 60,7% |
| Vốn sớm + Ít mà tinh | 71,2% | 63,5% |

Không bài nào kẹt. Bot không đổi cách đánh theo học thuyết, nên người chơi biết dùng sẽ lời hơn. Chưa đo ở Chương 6–11.

**Phải đạt**, ít nhất 3 hạt: mỗi học thuyết lệch không quá 5 điểm so với không mang, hai cái cùng lúc không quá 8 điểm, không bài kẹt tới Chương 120. In thêm Chương 6–11. **Nếu lệch,** chỉnh phần được trước rồi tới phần mất, trong ±30% của từng số. Cần hơn thế thì dừng và báo trong PR.

## 8. Test

- Từng dòng kinh nghiệm, mốc lên cấp, lên nhiều cấp một lúc, sau cấp 24, không cộng hai lần.
- Bản lưu cũ có cấp đúng theo tiến trình, lưu lại rồi mở không tính lại lần nữa. Trường `command` hỏng không làm mất tiến trình.
- Từng học thuyết: đúng mức được và mất, đúng ranh giới hàng 7 và 8, 4 và 5 loại tháp, tường 60% và 90%. Hai cái nhân đúng.
- Không mang gì thì kết quả từng nhịp trùng bản trước. Sinh tồn và Lái máy không đổi.
- Không chọn được món chưa mở, không mang quá số ô.
- Phát lại một trận mỗi học thuyết ra cùng sao và máu tường. Bản ghi 9–15 ra đúng như cũ.
- Sơn: ma trận đúng số trong bảng, tháp ghép, tháp mờ. Số lệnh vẽ khi cả đội có sơn bằng khi không sơn.
- Ảnh chuẩn 412 × 915: hai tab màn Chỉ huy, hàng học thuyết ở Chuẩn bị, dải lên cấp ở kết quả, một trận có bốn tháp sơn khác nhau.

## Quy tắc

- Không thêm quyền Android, gọi mạng, thư viện hay âm thanh. Chữ trong game là tiếng Việt, câu ngắn.
- Mọi test cũ vẫn xanh. Chỉ sửa ảnh chuẩn của căn cứ, Chuẩn bị và kết quả, ghi rõ đã sửa test nào.
- Cập nhật `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md`, `docs/ROADMAP.md`.
- PR nháp, không tự merge.

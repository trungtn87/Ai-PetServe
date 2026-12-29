# Câu lệnh cho Codex · Z def, sửa giao diện mới

Repo `trungtn87/ai-petserve`, gói `packages/z_def`. Đã soát giao diện mới trên main (`08b2f93`, gộp ở `13034f0`): luật chơi và bản lưu giữ nguyên, bố cục và tranh mới giữ lại. Câu lệnh này chỉ sửa phần còn lỗi. Hình minh họa: `loi-giao-dien.jpg` cùng thư mục.

**Không làm:** đổi luật, chỉ số, bản lưu, bố cục vòng của Cây tiến hóa, âm thanh, thư viện mới.

## Phần A · Bốn lỗi, làm trước, một commit

**A1. Lọc "Có thể nâng" nhảy sang tháp khác** (`lib/ui/tree.dart`). Danh sách nhánh được tính lại sau mỗi lần nâng. Nhánh vừa nâng hết điều kiện thì biến mất, `DefaultTabController` dựng lại, màn nhảy sang nhánh khác và nút Nâng nằm gần đúng chỗ cũ. Ví dụ: 200 linh kiện, Súng liên thanh cấp 6, nâng Thân xong thì màn nhảy sang Đại bác. Bấm nhanh hai lần là tốn linh kiện cho nhầm tháp.
- Chốt danh sách lúc bấm bộ lọc. Nâng xong thì nhánh đang xem ở nguyên, chỉ tính lại khi bấm lọc lại hoặc mở lại màn.
- Đổi bộ lọc mà nhánh đang xem vẫn có trong danh sách mới thì giữ nhánh đó. Hiện từ tab 5, bấm "Đã mở" rồi "Tất cả" là về tab 2.
- Test: nâng trong bộ lọc này, nhánh đang xem không đổi, bấm Nâng lần hai không trừ linh kiện của nhánh khác.

**A2. Mắt chúa đổi về tranh cũ giữa trận** (`lib/ui/boss_look.dart`, `mob_eye.webp`). `eye_0..7` vẫn là tranh cũ, còn `eyestalk_` và `eyeshut_` là tranh mới. Khi `split` là đúng, mở mắt ra con mắt cũ, nhắm mắt lại về hình mới có đủ mắt nhỏ. Gặp ở chiến dịch, Sinh tồn và Lái máy lúc trùm giận.
- Vẽ lại `eye_0..7` theo hình mới, giữ vương miện, bỏ hết mắt nhỏ quanh thân.
- Thêm `eyesolo_0..2`: cùng con đó, nhắm mắt, không có mắt nhỏ. Dùng khi `split && shut`.
- Test: khi `split`, cả mở và nhắm đều không dùng khung có mắt nhỏ.

**A3. Chữ trên cổng Lái máy bị che** (`lib/ui/mech_painter.dart`). Đạn, quái và đá rơi vẽ đè lên tên món. Tách chữ, biểu tượng và nhãn "Ghép" của cổng thành một lớp vẽ sau quái và đạn của mình. Vệt báo đòn và đạn của địch vẫn nằm trên chữ. Xem ảnh chuẩn `mech_combo_gate.png` và `pilot_crate.png`.

**A4. Mũi tên lúc kéo ghép bị trống** (`lib/ui/fusion_drag.dart`). Phông BeVietnamPro không có ký tự `→`, ảnh chuẩn `fusion_drag.png` để hở một khoảng. Dùng `Icon(Icons.arrow_forward)` như ở Cây tiến hóa.

## Phần B · Trả lại chuyển động cho quái, commit riêng

Bộ tranh cũ có 967 hình khác nhau, bộ mới còn 180. Cả tám nhịp đi và bốn nhịp đánh của mỗi loài đang dùng chung một hình, chỉ đổi vị trí, nên quái trượt xuống như miếng dán.

- Vẽ thêm dáng thật, giữ đúng con, màu, nét viền và cỡ của tranh mới. Mỗi hình là một vùng riêng trong tấm tranh.
- **Dáng đi, ít nhất 4 hình khác nhau** (chân hoặc cánh đổi rõ), xếp vào tám khung hiện có theo thứ tự 1-1-2-2-3-3-4-4: `soldier`, `runner`, `heavy`, `swarm`, `flying`, `breaker`, `engineer`, `shielder`, `digger`, `larva`, `moth`, và mười quái khu trong `assets/herds` (gồm cả `crabx`, `chainb`).
- **Dáng đánh, ít nhất 2 hình khác dáng đi** (lấy đà, đập xuống) cho mọi loài đang có khung `_a0..3`. Quái đào đất cần hình chui lên cho `digger_e`.
- **Trùm:** Nữ chúa, Mắt chúa, Khổng lồ độc, Chó ba đầu, Cỗ máy điên có ít nhất 4 dáng đi hoặc thở. Nữ chúa có hình riêng lúc đẻ (`queen_c`, `queenx_c`). Chó ba đầu có hình há miệng phun lửa, dùng khi `roar > 0`.
- **Đầu đàn:** năm con `chief_` có 4 dáng đi và 2 dáng đánh. Hiện `_frame` trả về một hình cho mọi lúc và `_action` bị tắt.
- **Lái máy:** bốn máy và `road_thief` có 4 dáng chạy.
- Tháp đứng yên thì giữ một hình như hiện nay.
- Nhân tiện: Bể axit đang có biểu tượng bông tuyết, đổi thành giọt axit. Cáp móc đang là mũi lao, đổi đầu thành móc cho khớp với dây bắn ra.

**Thứ tự:** làm `soldier`, `runner`, `heavy`, `swarm`, `flying` trước, tự xem ở đúng cỡ trong trận. Dáng phải liền nhau, không nhấp nháy, không đổi mặt hay đổi cỡ. Đạt rồi mới làm tiếp. **Nếu không vẽ được dáng khác nhau cho cùng một con thì dừng và báo**, không thay bằng cách nhích hay bóp méo một hình.

**Phải đạt:**
- Test mới trong `phase12_test.dart`: đếm vùng ảnh khác nhau, mỗi loài đủ số dáng nói trên.
- Tổng `assets/art` và `assets/herds` không quá 6,2 MB (nay 3,7). Tranh sau giải nén không quá 110 MB (nay 69, trước là 159).
- 160 quái: không quá 900 lệnh vẽ, một nhịp luật dưới 1 ms.
- `render_parity_test.dart` và mọi test cũ vẫn xanh.
- Kèm trong PR một ảnh ghép bốn dáng đi và hai dáng đánh của từng loài.

## Quy tắc

- Làm **sau khi #134 đã vào main**, vì cả hai cùng sửa `index.json`. Tách nhánh mới từ main mới nhất. Lấy tài liệu bằng `git checkout origin/docs/z-def-giao-dien -- docs/owner/z-def-giao-dien`. Một PR nháp vào main, hai commit A và B. Không tự merge, không push thẳng main, không force push.
- Phiên bản: xem `pubspec.yaml` trên main và các PR đang mở, lấy nấc minor kế tiếp và số build kế tiếp chưa ai dùng.
- Ảnh chuẩn đổi thì mở từng ảnh ra xem trước khi ghi. Sửa test cũ nào thì ghi rõ lý do.
- Chữ trong game là tiếng Việt, câu ngắn. Cập nhật `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md`, `docs/ROADMAP.md`.

Báo lại khi xong: số PR, commit, phiên bản, CI, dung lượng, số lệnh vẽ, ảnh ghép các dáng và điều chưa đạt.

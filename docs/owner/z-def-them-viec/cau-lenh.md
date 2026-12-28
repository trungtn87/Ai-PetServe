# Câu lệnh cho Codex · Z def, thêm hai phần

Làm sau ba phần của `docs/owner/z-def-mot-luot/cau-lenh.md`, hoặc làm ngay khi các phần đó đang chờ CI hay chờ duyệt. Không dừng lại hỏi.

| Thứ tự | Phần | Câu lệnh | Tệp chính |
|---|---|---|---|
| 4 | Trùm ba hồi | `docs/owner/z-def-them-viec/trum-ba-hoi/cau-lenh.md` | `core/mother`, `core/boss_battle`, `core/game`, `ui/board_painter` |
| 5 | Cấp chỉ huy | `docs/owner/z-def-them-viec/cap-chi-huy/cau-lenh.md` | `core/progress`, `core/game`, `ui/base`, `ui/result` |

## Cách làm

- Phần 4 dùng luật của Máy của khu, nên tách nhánh từ `feat/z-def-zone-machines` (PR #128) sau khi hai chỗ cần sửa ở đó đã xong. #128 đã vào main thì tách từ main.
- Phần 5 tách từ nhánh của phần 4, vì số đo của nó tính cả trùm ba hồi.
- PR nháp của phần 4 đặt đích là nhánh #128, phần 5 đặt đích là nhánh phần 4, để mỗi PR chỉ hiện phần của nó. Nhánh dưới vào main rồi thì đổi đích sang main, gộp main mới, chạy lại test.
- Lấy tài liệu bằng `git checkout origin/docs/z-def-them-viec -- docs/owner/z-def-them-viec`.
- Phiên bản: xem `pubspec.yaml` trên main và các PR đang mở, lấy nấc minor kế tiếp và số build kế tiếp chưa ai dùng.
- Sẽ xung đột với phần Rương sao ở `core/progress`, `ui/base` và các tệp tài liệu. Giữ cả hai bên.
- Mỗi phần một PR. Đã có PR cho phần nào thì làm tiếp PR đó, không mở cái thứ hai.
- Không tự merge, không push thẳng main, không force push.

## Báo lại một lần khi xong

Số PR, commit, phiên bản, CI, các bảng đo so với mục "Phải đạt", số đã chỉnh, test đã sửa và điều chưa đạt của từng phần.

# Câu lệnh cho Codex · Z def, làm một lượt ba phần

Ba phần gần như không đụng tệp nhau, làm liền một mạch. **Mỗi phần một PR nháp riêng**, để Owner chơi thử và merge từng cái.

| Thứ tự | Phần | Câu lệnh | Tệp chính |
|---|---|---|---|
| 1 | Máy của khu | `docs/owner/z-def-may-cua-khu/cau-lenh.md` | `core/game`, `ui/play_screen`, `ui/board_painter` |
| 2 | Lái máy mới và Săn trùm | `docs/owner/z-def-mot-luot/lai-may/cau-lenh.md` | `core/pilot`, `ui/mech_screen`, `ui/mech_painter` |
| 3 | Rương sao và lỗi điểm khu | `docs/owner/z-def-mot-luot/ruong-sao/cau-lenh.md` | `core/progress`, `ui/base`, `ui/area_map` |

## Cách làm

- Mỗi phần một nhánh riêng tách từ main mới nhất, không chồng lên nhánh của phần trước. Lấy đúng thư mục tài liệu của phần đó từ nhánh `docs/z-def-mot-luot` bằng `git checkout origin/docs/z-def-mot-luot -- <thư mục>`. Dòng này thay cho dòng tách nhánh trong câu lệnh Máy của khu.
- Phần nào đang làm dở hoặc đã có PR thì làm tiếp phần đó, không mở PR thứ hai.
- Xong một phần thì mở PR nháp, chờ CI đạt rồi sang phần sau, không dừng lại hỏi. Một phần bị kẹt thì ghi rõ trong PR, chuyển sang phần kế.
- **Số phiên bản:** PR #126 đang giữ 2.32.0+4073. Ba phần dự kiến 2.33.0+4074, 2.34.0+4075, 2.35.0+4076 theo đúng thứ tự trên. Số nào đã có người dùng thì lấy số kế tiếp.
- **Chỗ sẽ xung đột khi merge:** `pubspec.yaml`, `ROADMAP.md`, `DECISIONS.md`, `Z-DEF.md`, `assets/art/index.json` (phần 1 và 2 mỗi phần thêm một mục, giữ cả hai) và `coresEarned` trong `core/hangar.dart` (phần 2 và 3 mỗi phần cộng thêm một khoản, giữ cả hai). Khi Owner merge một PR thì gộp main mới vào các PR còn lại, chạy lại test.
- Không tự merge, không push thẳng main, không force push. Không sửa các PR đang mở khác.

## Báo lại một lần khi xong cả ba

Số PR, commit, phiên bản, CI, các bảng đo so với mục "Phải đạt", số đã chỉnh, test đã sửa và điều chưa đạt của từng phần.

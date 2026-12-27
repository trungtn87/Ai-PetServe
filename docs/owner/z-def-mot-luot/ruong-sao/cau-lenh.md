# Câu lệnh cho Codex · Z def "Rương sao"

Repo `trungtn87/ai-petserve`, gói `packages/z_def`. Đọc `AGENTS.md`, `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md` trước. Cùng thư mục có `mau-ruong-sao.png` là hình mẫu, chụp từ bản thử chạy trong màn thật.

Con số trong hình là ví dụ, lấy theo câu lệnh này.

**Mục tiêu:** có lý do quay lại lấy đủ sao, và nhảy tới chương nào cũng nhanh.

**Không làm trong bản này:** luật trận, cân bằng, cây tiến hóa, vẽ lại đường đi của chương, âm thanh, màn hướng dẫn. Không sửa `core/game.dart`, `core/pilot.dart`, `ui/play_screen.dart`, `ui/mech_screen.dart`.

Một PR nháp, ba commit: (A) luật rương và bản lưu; (B) giao diện; (C) sửa lỗi điểm khu ở Sinh tồn.

## A · Rương và lõi khu

- Từ Chương 4, mỗi chương có một rương hai phần. Tổng sao của năm bài trong chương từ **10** thì mở được phần một, đủ **15** thì mở được phần hai.
- Phần một trả 30%, phần hai trả 25% của `battleWorth` bài 5 chương đó, làm tròn xuống. Tính lúc bấm mở.
- Mỗi phần chỉ mở một lần. Mở là cộng linh kiện và lưu trong cùng một lần ghi. Bấm hai lần liền nhau chỉ nhận một lần.
- Chương đã đủ sao từ trước khi cài bản này cũng mở được.
- **Lõi khu:** đếm số chương đủ 15 sao trong từng khu (`BossKind.zone`, từ Chương 4). Đủ 1 chương và đủ 3 chương thì mỗi mốc được một lõi của trùm khu đó, `BossKind.at(khu)`. Cả game tối đa 10 lõi. Suy từ sao trong `coresEarned`, không lưu riêng, nên không cần bấm nhận.
- **Bản lưu:** thêm một trường không bắt buộc `chests`, bản đồ số chương → số phần đã mở (1 hoặc 2). Thiếu thì là rỗng. Bỏ qua mục sai chương, sai số hoặc nhiều hơn số sao cho phép, không làm hỏng cả bản lưu. Giữ schema 10 và khóa `z_def.save.v10`. Phần hai không mở được trước phần một; đủ 15 sao mà chưa mở gì thì một lần bấm nhận cả hai.
- "Chơi lại Chương 1" và khôi phục từ Drive đi cùng bản lưu như các trường khác, không phát lại rương.

## B · Giao diện

**Màn chương**

- Dưới đường đi có tấm rương: tên chương, thanh sao với vạch ở mốc 10, dòng "Thêm 2 sao mở phần một" hoặc "Thêm 1 sao mở phần hai", nút **Mở** ghi số linh kiện sẽ nhận. Chưa đủ thì nút mờ. Mở hết thì ghi "Đã mở đủ", không còn nút.
- Mở rương: hộp nảy, linh kiện đếm lên như ở hộp quà. Bật Giảm rung thì số đổi ngay. Dùng lại tranh `giftbox` và cách đếm của `gifts_view.dart`, không thêm tranh.
- Chương 1–3 không hiện tấm rương.
- Chạm tên chương ở đầu màn thì mở **Mục lục chương**. Có biểu tượng lưới cạnh dòng sao để biết là bấm được. Hai nút mũi tên giữ nguyên.

**Mục lục chương**, tấm trượt lên:

- Hai nút trên cùng. **Bài gần đủ sao nhất** đưa tới bài đã thắng, chưa đủ 3 sao, thuộc chương thiếu ít sao nhất để tới mốc rương kế tiếp; bằng nhau thì lấy chương cao hơn, rồi bài thiếu ít sao hơn, rồi số bài nhỏ hơn. Không còn bài nào thì ẩn. **Mở N rương** mở mọi phần đang mở được và cộng một lần; không có thì ẩn.
- Một hàng năm khu, mỗi khu mặt trùm và số chương đủ sao "2/3". Dưới có một dòng: "Đủ 15 sao ở 1 và 3 chương của khu thì nhận lõi trùm của khu."
- Lưới bốn cột, chương mới nhất ở trên. Mỗi ô: số chương, tên khu, số sao, dấu rương khi có phần mở được. Đủ 15 sao viền vàng, chương đang xem viền xanh. Chỉ dựng ô đang thấy, 200 chương vẫn cuộn mượt.
- Chạm ô thì đóng tấm và sang chương đó.

Dòng "Cách lấy sao" thêm một câu về rương.

## C · Sinh tồn: khu vừa qua ghi 0 điểm

Qua một khu giữa ván rồi về bản đồ khi ván còn dở thì ô khu ghi "0". Lý do: `_tile` trong `ui/area_map.dart` lấy `e.best` khi khu đã qua, mà điểm chỉ vào bảng lúc chốt ván.

- Khu đã qua, chưa có điểm nào trong bảng và đang là khu của ván dở: hiện điểm của ván dở, chữ nhỏ "Đang chơi" thay cho "Kỷ lục". Huy chương cũng tính theo điểm đó.
- Đã có kỷ lục cũ thì vẫn hiện kỷ lục.
- Xem luôn `area_rank.dart` và tấm thông tin khu có chỗ nào cùng lỗi thì sửa cùng cách.
- Không đổi luật chấm điểm, cách chốt ván hay bản lưu.

## Đã đo

Người máy đánh Chương 4–60 trên 2.31.0, linh kiện rương so với tổng thưởng trận:

| | Trận | Chương từ 10 sao | Chương đủ 15 sao | Linh kiện thêm |
|---|---:|---:|---:|---:|
| Thường | 434 | 56/57 | 1 | 5,4% |
| Đội cố định | 497 | 53/57 | 2 | 4,5% |
| Giỏi | 538 | 57/57 | 36 | 6,8% |

**Phải đạt:** linh kiện thêm không quá 10% ở cả ba. Bảng người máy chiến dịch trùng từng số với main khi người máy không mở rương.

## Test

- `chests_test.dart`: mốc 9, 10, 14, 15 sao; mở từng phần, mở cả hai, bấm hai lần; lưu và mở lại; trường thiếu, sai chương, sai số; chương đủ sao từ trước; lõi khu ở mốc 1 và 3, không quá 10; mở hết một lần bằng đúng tổng từng cái.
- Chọn bài gần đủ sao: có hòa, không còn bài, chương chưa mở.
- Giao diện: từ chương mới nhất về Chương 5 không quá ba chạm ở 60 chương; 200 chương không dựng hết ô; cỡ 412×915, 360×640 chữ 1,3 lần, 320×568.
- Sinh tồn: qua khu giữa ván, về bản đồ thấy điểm ván dở, chốt ván thì thấy kỷ lục, có kỷ lục cũ thì giữ.
- Ảnh chuẩn cho màn chương và mục lục. `flutter analyze` sạch, chạy đủ test của gói.

## Khi xong

- Phiên bản: xem `pubspec.yaml` trên main và các PR đang mở, lấy nấc minor kế tiếp và số build kế tiếp chưa ai dùng.
- Cập nhật `Z-DEF.md`, `ROADMAP.md`, `DECISIONS.md`. Ghi "chưa thử điện thoại".
- PR nháp vào main, không tự merge. Báo lại: số PR, commit, phiên bản, bảng linh kiện, ảnh hai màn, điều chưa đạt.

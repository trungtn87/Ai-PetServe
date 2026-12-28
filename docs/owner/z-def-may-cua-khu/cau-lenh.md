# Câu lệnh cho Codex · Z def 1B "Máy của khu"

Repo `trungtn87/ai-petserve`, gói `packages/z_def`. Viết trên main mới nhất (lúc soạn là `ef6c4a6`, 2.31.0+4072). Đọc `AGENTS.md`, `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md` trước.

Hai tệp nằm cùng thư mục này (`docs/owner/z-def-may-cua-khu/`, nhánh `docs/z-def-may-cua-khu`): `zone_machines.webp` là tranh dùng trong game, `mau-may-cua-khu.png` là hình mẫu giao diện.

**Mục tiêu:** từ Chương 6, mỗi khu có một cỗ máy. Dưới sân có thêm một nút. Máy tự nạp, trữ được 3 lượt. Chạm một lần là máy chạy. Càng đông quái trong vùng máy thì càng mạnh, nên người chơi có việc để tính: bấm ngay hay chờ dồn quái, tiêu sớm hay để dành cho đợt cuối.

**Không làm trong bản này:** Sinh tồn, Lái máy, trùm nhiều hồi, âm thanh, màn hướng dẫn, nâng cấp máy, đổi tháp hay đổi quái.

Làm trong một PR nháp, hai commit: (A) luật, bot, cân bằng, bản ghi; (B) tranh và giao diện.

## 1. Luật chung

- Có ở mọi bài chiến dịch từ Chương 6, kể cả bài đã mở, bài đã lưu, bài trùm và Đánh tiếp. Khu lấy bằng `BossKind.zone(chapter)`. Chương 1–5, Sinh tồn (`AreaGame`) và Lái máy không có máy.
- **Nạp:** 20 giây giao chiến được một lượt, trữ nhiều nhất 3 lượt. Đầu trận bằng 0. Nạp cả lúc máy đang chạy. Lúc nghỉ, lúc chọn thẻ và lúc tạm dừng thì đứng yên, lượt đang trữ còn nguyên sang đợt sau và sang Đánh tiếp.
- **Sức máy**, chốt lúc bấm: cộng theo quái đang trong vùng, tối đa 150%.

| Trong vùng | Cộng |
|---|---:|
| Mỗi quái thường | 10% |
| Bầy ký sinh, Ấu thể | 5% |
| Quái đầu đàn | 50% |
| Thân trùm | 100% |
| Bộ phận bên của trùm | 0% |

- **Bấm được khi:** đang giao chiến, còn ít nhất một lượt, sức máy trên 0, Van axit và Máng gang không còn đang chạy, ba máy kia cách lần trước ít nhất 1 giây. Không tốn năng lượng.
- **Không tính là trong vùng:** quái đã chết, Nấm xác đang nằm, quái đang chui đất.
- **Sát thương của máy** tính theo phần trăm máu tối đa của từng con, nhân sức máy. Đầu đàn chỉ nhận một phần tư. Thân trùm và bộ phận trùm nhận 2% máu tối đa ở Máy ép; ở Van axit và Máng gang nhận `2/60` mức của quái thường. Van khí lạnh và Kén nổ không ảnh hưởng tới trùm.
- Bỏ qua giáp. Màng nhầy, khối băng của Cua băng, xích của Cặp xích, soi và Giòn lạnh vẫn tính như với đòn không có tháp nguồn.
- Quái chết vì máy thì trả năng lượng, linh kiện, đếm hạ và chạy luật chết như thường: Bọc nổ vẫn nổ, Kẻ ăn sắt vẫn ăn xác.
- Sát thương của máy **không** cộng vào tháp nào, không vào thông thạo, không vào tổng khi tính thử thách "Đánh vào điểm yếu".
- Thử thách "Không dùng kỹ năng" và "Không dùng Bùng sức": bấm máy không vi phạm.

## 2. Năm máy

Hàng đếm từ trên xuống, hàng 13 sát tường. Số dưới đây ở sức 100%.

| Khu | Máy | Vùng | Tác dụng |
|---|---|---|---|
| 0 Nhà máy | **Máy ép** | Hàng 6–8, chỉ quái đất | Mất ngay 60% máu |
| 1 Kho lạnh | **Van khí lạnh** | Hàng 5–11, cả đất và bay | Đóng băng 4 giây, mất ngay 15% máu. Đầu đàn đóng băng nửa thời gian |
| 2 Nhiễm độc | **Van axit** | Hàng 8–10, chỉ quái đất | Ngập 6 giây. Đứng trong đó mất 11% máu mỗi giây và mất 4 giáp. Nấm xác chết vì axit thì không mọc lại |
| 3 Lò luyện | **Máng gang** | Một cột, hàng 3–13, lệch cột không quá 0,6, chỉ quái đất | Cháy 5 giây, mất 6% máu mỗi giây |
| 4 Hang nữ chúa | **Kén nổ** | Cột 1–2 và 6–7, hàng 3–13, cả đất và bay | Lùi 2 ô về phía cửa, mất ngay 5% máu |

- Sức máy nhân vào phần trăm máu, số giây đóng băng và số ô lùi. Không nhân vào thời gian chạy của axit và gang, cũng không nhân vào 4 giáp.
- **Van axit, Máng gang:** sức chốt lúc bấm, nhưng tác dụng lên mọi quái đi vào vùng khi máy còn chạy. Trừ máu theo từng nhịp.
- **Máng gang** tự chọn cột: cột có tổng điểm cao nhất, bằng điểm thì lấy cột nhỏ hơn. Điểm: quái thường 1, quái từ 150 máu gốc trở lên 2, đầu đàn 4, Bầy ký sinh và Ấu thể 0,5, bộ phận trùm 1. Giữ nguyên cột tới khi hết chạy.
- **Kén nổ:** lùi theo đường đi (`follow(travel - …)`) nếu bài có đường, không thì theo `distance`; quái bay gọi lại `glide()`. Không lùi quá cửa vào. Gã khổng lồ và đầu đàn lùi một nửa. Giun khổng lồ, Ổ trứng và trùm không lùi. Quái đã chạm tường bị hất ra thì đi vào lại như thường, không tính chạm tường lần hai.
- Mất giáp dùng `cracked` như Bể axit, lấy mức lớn hơn, không cộng dồn.

## 3. Đợt cuối trâu hơn để bù

Có thêm máy mà giữ nguyên quái thì bài dễ đi, nên ba đợt cuối trâu thêm. Đổi mức `M` trong `Scenario.campaign`:

| Chương | Nay | Bản này |
|---|---:|---:|
| 4–11 | 2 | 2 |
| 12–60 | 4,3 | **6** |
| Từ 61 | 2 | **3,4** |

Hệ số Đánh tiếp 2,0 / 1,8 / 2,1 giữ nguyên. **Không đổi** máu quái cả trận, tháp, module hay ghép súng. Linh kiện mỗi trận không đổi cách tính.

## 4. Gắn vào code

- Tệp mới `lib/core/zone_machine.dart` (`part` của `game.dart`): enum năm máy có tên và câu luật, trạng thái nạp, danh sách quái trong vùng, sức máy.
- Thêm `Order.machine` ở **cuối** enum. Lệnh không mang tham số, cột của Máng gang tính lại từ trận.
- Bước mỗi nhịp đặt sau khi quái mới vào sân, trước vòng di chuyển. Bấm xong gọi `_resolveDefeats()`, vì cú bấm có thể hạ con cuối cùng.
- Sát thương đi qua `_apply(r, …, null, transferred: true)` để không cộng vào `_skillDamage`. `_defeated` nhận tháp nguồn null nên phải báo riêng cho Nấm xác biết là chết vì axit.
- Máy chỉ bật bằng cờ của `Game`, mặc định tắt. `PlayScreen`, `Deputy` và bot chiến dịch bật. Đừng suy ra từ `freeFusion`, vì `AreaGame` cũng bật cờ đó.
- **Bản ghi:** `'rules': 14`, lưu thêm cờ máy. Bản ghi 13 trở xuống không có máy và dùng `M` đã ghi trong bản ghi đó.
- Danh sách quái trong vùng và cột của Máng gang được cả luật, nút và hình hỏi nhiều lần: tính một lần mỗi nhịp rồi dùng lại.
- Bản lưu giữ schema 10 và khóa `z_def.save.v10`. Không thêm trường nào.
- **Máy chỉ huy** (`SiegeCommander`) và bot chiến dịch bấm theo cùng một cách: khi trữ đủ 3 lượt, hoặc đang ở đợt cuối, hoặc có quái còn dưới 3 ô tới tường; và sức máy từ 60% trở lên, hoặc trong vùng gần như là những con cuối cùng của đợt.

## 5. Giao diện

Theo `mau-may-cua-khu.png`.

- **Nút** nằm trong hàng kỹ năng, sau các kỹ năng, trước nút Gọi máy của Đánh tiếp. Trong nút: hình máy, tên, ba chấm là số lượt đang trữ, và một số.
  - Còn lượt: số là sức máy lúc này, ví dụ `80%`. Có quái trong vùng thì nút có viền sáng màu của khu.
  - Hết lượt: số là giây còn lại, phần tối thu dần như nút kỹ năng.
  - Màu: `#FFC21F`, `#7FE0FF`, `#9DFF3C`, `#FFA24A`, `#FF8AE0` theo thứ tự khu.
- Bốn nút cùng hàng trong Đánh tiếp vẫn đọc được ở máy rộng 360 điểm, chạm được ít nhất 44 điểm chiều cao.
- **Trên sân:** máy đứng ở hai vách ngang vùng của nó, không che ô đặt tháp. Còn lượt thì vùng máy có nền mờ khoảng 10% và viền gạch đứt. Máng gang treo ở mép trên, trượt theo cột đông nhất.
- **Khi chạy:**
  - Máy ép: tấm `zm_plate` rơi xuống hàng 6–8 trong khoảng 0,2 giây, nằm 0,3 giây rồi nhấc lên và mờ đi.
  - Van khí lạnh: sương trắng từ hai vách, tan dần khi hết đóng băng.
  - Van axit: nền xanh trong suốt có bọt, mờ dần nửa giây cuối.
  - Máng gang: dòng cam chảy từ trên xuống hết cột.
  - Kén nổ: vòng hồng nổ ở hai vách, quái trượt lùi chứ không nhảy.
- Tháp giữa sân, thanh máu và số sát thương vẽ **trên** tấm ép, sương, axit và gang. Chạm sân vẫn chọn được tháp khi máy đang chạy.
- Bấm thì rung nhẹ. Bật giảm hiệu ứng thì không rung, không bọt chạy, tấm ép hiện rồi tắt, vùng axit và gang vẫn phải thấy rõ.
- Màn Trinh sát có một dòng: tên máy, vùng và tác dụng, ví dụ "Máy ép · Dập hàng 6–8, mất 60% máu. Càng đông càng mạnh." Giữ nút thì hiện cùng câu đó. Không làm màn hướng dẫn.
- Bảng đóng góp cuối trận có một dòng riêng cho máy: số lần chạy và sát thương đã gây. Van khí lạnh ghi thêm số giây đóng băng.

### Tranh

Chuyển (`git mv`) `docs/owner/z-def-may-cua-khu/zone_machines.webp` vào `packages/z_def/assets/art/`, không để hai bản. Thêm đúng mục dưới đây vào `assets/art/index.json`, không ghi đè cả tệp. Tranh đã nạp thử trong game, đúng cỡ, không cắt mép.

```json
{"zone_machines":{"zm_acid_0":[360,323,114,166,47,28,208,208],"zm_acid_1":[476,323,114,166,47,28,208,208],"zm_chute_0":[0,323,126,171,41,23,208,208],"zm_chute_1":[178,496,126,159,41,35,208,208],"zm_cocoon_0":[306,496,147,142,34,46,208,208],"zm_cocoon_1":[0,496,176,160,16,28,208,208],"zm_plate":[0,0,722,321,21,71,764,440],"zm_press_0":[128,323,114,169,47,25,208,208],"zm_press_1":[244,323,114,169,47,25,208,208],"zm_vent_0":[455,496,114,142,47,52,208,208],"zm_vent_1":[571,496,114,142,47,52,208,208]}}
```

- `zm_<tên>_0` là lúc chờ, `zm_<tên>_1` là lúc chạy, tên gồm `press vent acid chute cocoon`. Vẽ rộng khoảng 1,3–1,7 ô.
- `zm_plate` có khung 764 điểm cho 7,3 cột, nên vẽ rộng `7,3 / 7` bề ngang sân.
- Thêm `zone_machines` vào `sheetsFor` khi trận có máy.
- Nếu không thấy tệp `.webp` thì vẽ hình đơn giản bằng code, giữ đúng tên khung trên, và ghi rõ trong PR.

## 6. Bot và cân bằng

Bản thử trên đúng `ef6c4a6`, cách đo giống `test/fusion_measure.dart`. "Nay" là 2.31.0.

| | Nay | Có máy |
|---|---:|---:|
| **Chương 12–60** | | |
| Bot thường thắng ngay (6 hạt giống) | 69,3% | 69,3% |
| Bot thường bấm ngay mỗi khi có lượt (6 hạt) | | 66,3% |
| Bot thường không bấm lần nào (6 hạt) | | 64,1% |
| Đội cố định 3★ lần đầu (3 hạt) | 47,2% | 43,9% |
| Bot giỏi 3★ trong ba lượt (3 hạt) | 92,1% | 93,9% |
| Số lần chạy máy mỗi trận, thường / giỏi | | 3,1 / 4,0 |
| Trận dài ở ×1, bot thường | 301 giây | 316 giây |
| **Chương 61–120** | | |
| Bot thường thắng ngay (3 hạt) | 56,6% | 58,6% |
| **Số đợt Đánh tiếp qua được, bot thường (2 hạt)** | 2,77 | 2,83 |
| **Bài kẹt khi có dùng máy** | 1 (bài 469) | 0 |

Sáu hạt "không bấm" có một lần kẹt ở bài 65.

Sức từng máy, đo bằng mức máu quái còn giữ được tường trên 60 bài mỗi máy, đội tháp cố định. Không có máy là 0,378.

| Máy ép | Van khí lạnh | Van axit | Máng gang | Kén nổ |
|---:|---:|---:|---:|---:|
| 0,484 | 0,449 | 0,487 | 0,487 | 0,457 |

**Phải đạt**, đo ít nhất 3 hạt giống rồi lấy trung bình:

- Chương 12–60: bot thường thắng ngay 60–70% và lệch nay không quá 3 điểm; đội cố định 3★ lần đầu không quá 60%; bot giỏi 3★ trong ba lượt ít nhất 90%.
- Chương 61–120: bot thường lệch nay không quá 3 điểm.
- Không bấm lần nào: bot thường thắng ngay ít nhất 60% ở Chương 12–60.
- Để dành phải lợi hơn bấm bừa: bot bấm ngay thấp hơn bot để dành ít nhất 1 điểm.
- Từng máy cho mức máu trong khoảng 1,15–1,35 lần so với không có máy.
- Không bài nào kẹt tới Chương 120 khi có dùng máy. Mọi trận đều kết thúc.
- Số đợt Đánh tiếp lệch nay không quá 0,5.
- In kết quả theo từng khu.

**Nếu lệch,** chỉnh theo thứ tự: phần trăm máu và số giây trong bảng mục 2 (±30%), rồi `M` (Chương 12–60 trong 5–7, từ 61 trong 2,5–4). Giữ 20 giây một lượt, trữ 3 lượt và cách tính sức. Cần hơn thế thì dừng và báo trong PR.

## 7. Test

- Nạp: đúng 20 giây một lượt, dừng ở 3 lượt, đứng yên lúc nghỉ, chọn thẻ và tạm dừng, còn nguyên sang đợt sau và Đánh tiếp.
- Bấm: từ chối khi hết lượt, vùng trống, đang nghỉ, đang chọn thẻ, axit hay gang đang chạy, trước Chương 6, trong Sinh tồn.
- Sức máy: từng dòng trong bảng cộng, trần 150%.
- Mỗi máy một test cho vùng và tác dụng, có quái ngay mép vùng, quái bay, quái chui đất, đầu đàn, trùm.
- Riêng: Bọc nổ bị ép vẫn nổ; Nấm xác chết trong axit không mọc lại, bị ép thì mọc lại; màng nhầy và khối băng đỡ trước; Kén nổ trên bản đồ một đường, nhiều đường và bản đồ rộng; quái đang đánh tường bị hất ra; bấm hạ con cuối cùng thì đợt kết thúc đúng một lần.
- Không cộng vào tháp, thông thạo và thử thách điểm yếu. Hai thử thách ở mục 1 không hỏng.
- Phát lại một trận mỗi khu có bấm máy ra cùng sao và cùng máu tường. Bản ghi 9–13 ra đúng như cũ.
- Máy đánh giúp vẫn thắng những bài nó đang thắng trong test hiện có, và có bấm máy.
- Ảnh chuẩn 412 × 915: mỗi khu một ảnh lúc máy đang chạy, một ảnh nút hết lượt, một ảnh Đánh tiếp đủ bốn nút ở bề rộng 360.
- 160 quái có máy đang chạy: một nhịp luật trung bình dưới 1 ms trên CI, vẽ sân không quá 900 lệnh.
- Mọi test cũ vẫn xanh. Chỉ được sửa số đo bot, `M` và ảnh chuẩn của màn trận từ Chương 6. Ghi rõ đã sửa test nào.

## Quy tắc

- Nhánh riêng tách từ `docs/z-def-may-cua-khu`, gộp main mới nhất vào trước khi làm, PR nháp vào main. Không push thẳng vào main, không tự merge: chỉ merge khi Owner bảo.
- Phiên bản: PR #126 đang giữ 2.32.0+4073. Xem `pubspec.yaml` trên main và các PR đang mở lúc mở PR, lấy nấc minor kế tiếp và số build kế tiếp chưa ai dùng.
- Không thêm quyền Android, không thêm gọi mạng, không thêm thư viện, không âm thanh.
- Chữ trong game là tiếng Việt, câu ngắn. Tên game giữ "Z def".
- Cập nhật `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md`, `docs/ROADMAP.md`.
- Báo lại: số PR, nhánh, commit, phiên bản, các bảng bot, sức từng máy, số đã chỉnh, test đã sửa, ảnh năm máy, điều gì chưa đạt và chưa thử được trên điện thoại.

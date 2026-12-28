# Câu lệnh cho Codex · Z def "Bài có việc khác"

Repo `trungtn87/ai-petserve`, gói `packages/z_def`. Đọc `AGENTS.md`, `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md` trước. Số đo dưới đây lấy trên main `55b4e71` (Z def 2.38.0+4079).

Cùng thư mục: `missions.webp` là tranh, `mau-viec-khac.jpg` là hình mẫu chụp từ bản thử chạy trong màn thật. Con số trong hình là ví dụ, lấy theo câu lệnh này.

**Mục tiêu:** bài 2 và bài 4 của mỗi chương từ Chương 6 có thêm một việc ngoài giữ tường. Đặt tháp, nâng, ghép, máy của khu vẫn y như cũ. Không thêm nút, không phải điều khiển xe.

**Không làm:** Sinh tồn, Lái máy, bài trùm, âm thanh, màn hướng dẫn. Không đổi tháp, máy của khu, bảng máu quái theo chương.

## 1. Bài nào có việc gì

- Cờ mới `Game.missions`, mặc định tắt. `PlayScreen`, `Deputy` và bot chiến dịch bật. `AreaGame`, Lái máy và bản ghi cũ luôn tắt.
- Có việc khi: chương từ 6, bài 2 hoặc 4, `scenario.lanes != null`, không phải bài trùm. Gồm cả chương đã mở và bài đã thắng. Sao đã có giữ nguyên.
- Việc suy ra từ số bài, không lưu vào bản lưu:

| Chương chia 4 dư | Bài 2 | Bài 4 |
|---|---|---|
| 0 | Hộ tống xe | Phá ổ |
| 1 | Giữ máy khoan | Chặn kẻ trộm |
| 2 | Phá ổ | Hộ tống xe |
| 3 | Chặn kẻ trộm | Giữ máy khoan |

- Máu quái ở bài có việc nhân **0,9** (trong `waveHealth`, đợt thường, không tính Đánh tiếp). Quái đầu đàn giữ nguyên.
- Vỡ tường vẫn thua. Mỗi việc có thêm cách thua riêng, trừ Phá ổ.
- Đánh tiếp sau khi thắng: không còn việc, xe và máy khoan biến mất.

Ký hiệu: `n` là số đường, `W` là số đợt của bài (6 hoặc 7, đã gồm hai đợt thêm), `wave` đếm từ 1.

## 2. Bốn việc

**Hộ tống xe.** Thua khi xe hỏng.
- Xe đi theo đường `level % n`, vào sân lúc bắt đầu đợt 2. Mỗi đợt đi một chặng bằng `1/(W-1)` quãng đường trong khoảng 18 giây, rồi đỗ chờ đợt sau. Chặng cuối của đợt cuối là tới cổng, tới nơi thì an toàn.
- Máu xe bằng **50%** máu tường tối đa.

**Giữ máy khoan.** Thua khi máy khoan hỏng.
- Đứng yên ở ô cuối cùng thuộc hàng 8 của đường `level % n`, có từ lúc chuẩn bị.
- Máu máy bằng **25%** máu tường tối đa. Qua mỗi đợt là đào xong một mẻ.

**Quái cắn xe và máy khoan** (chung cho hai việc trên):
- Quái đi đất chưa tới tường, cách không quá 0,7 cột và 0,8 hàng, thì dừng lại cắn. Mỗi con cắn tổng cộng nhiều nhất 3 giây rồi đi tiếp. Cùng lúc nhiều nhất **4 con** cắn, con thứ năm đi qua luôn.
- Mỗi giây cắn trừ bằng `type.dps` (quái đầu đàn ×3). Đang đóng băng thì không trừ. Quái bay, đang đào đất, đang nằm chờ sống lại thì bỏ qua.
- Tháp và không kích không làm hại xe hay máy khoan.

**Phá ổ.** Chỉ thua khi vỡ tường.
- Đầu đợt 2, 4, 6 mọc một ổ trên đường `(level + wave ~/ 2) % n`, ở ô thứ `(level * 7 + wave) % số ô` trong các ô thuộc hàng 6–9 của đường đó.
- Máu ổ bằng Gã khổng lồ của đợt đó **×5,5**. Đứng yên 40 giây, mỗi 5 giây nở một quái bầy, tối đa 8 con.
- Sau 40 giây chưa bị phá thì ổ **nở thành Gã khổng lồ** với đúng số máu còn lại rồi đi xuống. Vì vậy trận luôn kết thúc.
- Đợt chỉ sạch khi ổ đã bị phá hoặc đã nở và bị hạ.

**Chặn kẻ trộm.** Có 3 lõi. Thua khi mất cả ba.
- Từ đợt 2, giây thứ 8 của mỗi đợt có một kẻ trộm vào đường `(level + wave) % n`.
- Máu bằng Gã khổng lồ của đợt đó **×4**, từ Chương 61 là **×2**. Chạy xuống với `speedTenths` 12, tới sát cổng thì ôm một lõi rồi chạy ngược lên theo đúng đường đó với `speedTenths` 8. Không đánh tường.
- Hạ được thì lõi về chỗ cũ. Chạy thoát khỏi mép trên thì mất lõi đó.
- Chậm, đóng băng, trói, độc và ngắm mục tiêu áp dụng như quái đi đất.

Quái bầy từ ổ, ổ và kẻ trộm đều là `summoned: true`, nên linh kiện nằm trong trần 40 đang có.

## 3. Gắn vào code

- Tệp mới `lib/core/missions.dart`, `part` của `game.dart`: `enum MissionKind`, `missionAt(level)`, lớp `Mission` giữ máu, quãng đường, số lõi mất, số ổ đã phá, số ổ đã nở.
- Xe và máy khoan **không phải `Robot`**, để tháp, máy của khu và Không kích không nhắm vào. Ổ và kẻ trộm là `Robot` có thêm một trường vai trò. **Không thêm giá trị vào `RobotType`**: `gardenPest`, mồi ngọc và bộ sinh chương dựa vào danh sách đó.
- Không gọi `_rng` hay `_gardenRng` cho việc nào, để quái thường ra đúng như cũ. Số thứ tự `_robotId` được dùng chung.
- `Robot.follow()` chạy ngược được, chỉ cần giảm `travel`. Kẻ trộm phải xử lý riêng trước đoạn chạm tường, và phải quay đầu trước cổng một phần tư ô.
- Hỏng việc thì `phase = Phase.lost` dù tường còn máu. Sửa mọi chỗ đang coi thua là vỡ tường: `challenge_result.dart` ("Tường thép đã vỡ"), `lossHint`, đoạn chậm lúc ngã ngũ, màn kết quả, sổ số liệu.
- **Lối thoát:** bài có việc mà thua đủ 5 lượt thì hiện thêm nút "Về bài giữ tường". Nút này không tốn lượt bỏ luật. Mã `mission` lưu trong `eased`, nên bài tối đa 2 sao như luật hiện nay. Khi đã về bài giữ tường thì máu quái không còn nhân 0,9.
- **Bản ghi:** `'rules': 17` kèm `'missions': true`. Bản ghi 16 trở xuống không có việc.
- **Làm tốt:** lần đầu thắng mà xe hoặc máy khoan còn từ 50% máu, phá đủ 3 ổ, hoặc không mất lõi nào, thì cộng thêm **20%** linh kiện của ván đó. Lưu một danh sách số bài đã nhận, thiếu thì coi là rỗng, schema giữ 10. Bài đã thắng từ trước vẫn nhận được một lần.
- **Bot và Máy đánh giúp:** tháp với tới ổ hoặc kẻ trộm thì ngắm vào đó, xong việc thì ngắm như cũ. Để một cờ tắt phần này cho phép đo.

## 4. Giao diện

- **Thanh việc** ở đầu sân, dưới hai nhãn bản đồ và thời tiết: tên việc, tiến độ và các vạch. Chữ: "Hộ tống xe · Chặng 3/5 · Xe còn 71%", "Giữ máy khoan · Mẻ 3/7 · Máy còn 72%", "Phá ổ · Đã phá 1/3", "Chặn kẻ trộm · Còn 2/3 lõi". Vẽ **sau** số sát thương và hiệu ứng, vì bản thử bị số che mất chữ.
- Thẻ giới thiệu quái mới lùi xuống dưới thanh này, không đè lên.
- Xe và máy khoan vẽ sau quái để không bị đám đông che, có thanh máu xanh ở trên. Dưới 30% máu thì thanh đổi đỏ và nháy.
- Ổ có vòng đếm lùi 40 giây và chữ "Nở sau 26s". Vòng đỏ khi còn dưới 30%.
- Kẻ trộm có chữ "Kẻ trộm", lúc ôm lõi đổi thành "Đang ôm lõi!" màu vàng. Lõi mất thì vạch tương ứng tắt, rung nhẹ một lần.
- Màn Trinh sát, danh sách bài và bản đồ chiến dịch có biểu tượng cùng tên việc. Trinh sát thêm một câu:
  - Hộ tống xe: "Quái gặp xe sẽ dừng lại cắn. Dựng tháp dọc đường xe đi."
  - Giữ máy khoan: "Máy khoan đứng yên giữa sân. Dựng tháp che chỗ đó."
  - Phá ổ: "Phá ổ trong 40 giây, không thì nó nở thành Gã khổng lồ."
  - Chặn kẻ trộm: "Nó lấy lõi rồi chạy ngược lên. Hạ nó trước khi thoát."
- Trinh sát tô sáng đường xe đi hoặc chỗ đặt máy khoan trên hình bản đồ.
- Màn kết quả ghi việc xong hay hỏng, ví dụ "Xe tới nơi, còn 71%", và "Làm tốt, thêm 20% linh kiện" khi có.
- Bật giảm hiệu ứng: không rung, không nháy, chữ và vòng vẫn còn.

### Tranh

`git mv` `missions.webp` vào `packages/z_def/assets/art/`, thêm đúng mục này vào `assets/art/index.json`, chỉ thêm, không ghi đè cả tệp:

```json
{"missions":{"driller_0":[172,0,170,178,45,63,260,260],"driller_1":[344,0,170,178,45,63,260,260],"driller_2":[0,201,170,178,45,63,260,260],"driller_3":[172,201,170,178,45,63,260,260],"driller_x":[0,0,170,199,45,42,260,260],"hive_0":[0,381,195,157,32,81,260,260],"hive_1":[197,381,195,157,32,81,260,260],"hive_2":[0,540,195,157,32,81,260,260],"hive_3":[197,540,195,157,32,81,260,260],"hive_x":[166,994,195,137,32,101,260,260],"thief_0":[344,1273,86,117,87,75,260,260],"thief_1":[332,1134,90,135,87,75,260,260],"thief_2":[385,699,92,141,87,76,260,260],"thief_3":[424,1134,90,135,87,75,260,260],"thief_4":[432,1273,86,117,87,75,260,260],"thief_5":[0,1273,86,135,87,75,260,260],"thief_6":[296,699,87,142,87,75,260,260],"thief_7":[88,1273,86,135,87,75,260,260],"thiefc_0":[176,1273,82,120,88,68,260,260],"thiefc_1":[0,854,87,138,83,68,260,260],"thiefc_2":[123,699,89,145,81,68,260,260],"thiefc_3":[89,854,87,138,83,68,260,260],"thiefc_4":[260,1273,82,120,88,68,260,260],"thiefc_5":[178,854,80,138,90,68,260,260],"thiefc_6":[214,699,80,145,90,68,260,260],"thiefc_7":[260,854,80,138,90,68,260,260],"truck_0":[394,540,121,153,70,73,260,260],"truck_1":[0,699,121,153,70,73,260,260],"truck_x":[344,201,121,169,70,57,260,260],"truckl_0":[342,854,164,138,50,86,260,260],"truckl_1":[0,994,164,138,50,86,260,260],"truckr_0":[0,1134,164,137,46,87,260,260],"truckr_1":[166,1134,164,137,46,87,260,260]}}
```

- `truck_0..1` đi xuống, `truckl_` sang trái, `truckr_` sang phải (theo hướng ô kế tiếp), `truck_x` hỏng. `driller_0..3` đang khoan, `driller_x` hỏng. `hive_0..3` đang đập, `hive_x` xác ổ. `thief_0..7` chạy xuống, `thiefc_0..7` ôm lõi chạy lên.
- Mọi khung cỡ 260, cùng tâm. Bề rộng vẽ: xe, máy khoan và ổ 2,35 ô, kẻ trộm 2,2 ô.
- Thêm `missions` vào `sheetsFor` khi bài có việc. Thêm 33 khung vào `phase12_test`, giới hạn riêng cho tấm này 130.000 byte.

## 5. Đã đo

Bản thử đúng các luật trên, cách đo như `test/fusion_measure.dart`, tỷ lệ thắng ngay lần đầu. Đây là bot, chưa có người chơi thật.

| Chương 4–60 | Bot thường, 3 hạt | Bot giỏi, 2 hạt | Đội cố định, 2 hạt |
|---|---:|---:|---:|
| Hộ tống xe | 64,3 → 63,1% | 83,9 → 85,7% | 78,6 → 69,6% |
| Giữ máy khoan | 82,7 → 79,0% | 88,9 → 87,0% | 85,2 → 75,9% |
| Phá ổ | 75,0 → 73,8% | 92,9 → 82,1% | 96,4 → 94,6% |
| Chặn kẻ trộm | 69,1 → 75,3% | 96,3 → 90,7% | 85,2 → 81,5% |
| Bài không có việc | 70,9 → 72,0% | 87,4 → 87,4% | 89,7 → 89,4% |

| Chương 61–120, 2 hạt | Bot thường | Bot giỏi |
|---|---:|---:|
| Hộ tống xe | 56,9 → 60,3% | 77,6 → 77,6% |
| Giữ máy khoan | 74,6 → 69,3% | 86,0 → 81,6% |
| Phá ổ | 66,4 → 62,9% | 81,0 → 75,9% |
| Chặn kẻ trộm | 62,3 → 68,4% | 84,2 → 81,6% |

- Thua vì hỏng việc, bot thường Chương 4–60: xe 1%, máy khoan 7%, kẻ trộm 7%. Ổ kịp nở 0,42 trên 3.
- Làm tốt khi thắng, bot thường: xe 81%, máy khoan 92%, phá ổ 54%, kẻ trộm 67%.
- Không bài nào kẹt trong 40 lượt. Phần thưởng 20% **chưa đo**.
- **Có sẵn trên main, không sửa ở PR này:** bot thường cần 38 lượt ở bài 469 và tới 32 lượt ở bài 209, cả khi không có việc.

**Phải đạt**, ít nhất 3 hạt:

- Gộp bốn việc: mỗi nhóm bot lệch so với main không quá 6 điểm. Riêng bot thường không quá 3 điểm, từng việc không quá 6 điểm.
- Bài không có việc lệch không quá 2 điểm.
- Mỗi việc trừ Phá ổ làm bot thường thua 1–12% số lượt đầu.
- Không bài nào kẹt tới Chương 120. Mọi trận đều kết thúc.
- Linh kiện cả chiến dịch tăng không quá 6%.

**Nếu lệch,** chỉnh máu xe (40–70%), máu máy khoan (20–35%), máu ổ (×4,5–6,5), máu kẻ trộm (×3–5, chương xa ×1,5–3), hệ số 0,9 (0,85–0,95). Phần thưởng chỉnh trong 10–25%. Cần hơn thế thì dừng và báo trong PR.

## 6. Sửa kèm một lỗi nhỏ

Sinh tồn: chốt ván khi chưa qua đợt nào vẫn được 40 kinh nghiệm chỉ huy. Sửa thành 0, thêm một test.

## 7. Test

- Bảng việc: đủ bốn việc trong hai chương liền nhau, không có ở Chương 1–5, bài 1, 3, 5, bài không có đường, Sinh tồn, Lái máy.
- Xe: đúng quãng mỗi đợt, tới cổng ở đợt cuối, cả bản đồ một, hai, ba và bốn đường. Bỏ qua lúc nghỉ thì xe không nhảy cóc.
- Cắn: đúng 3 giây mỗi con, đúng 4 con cùng lúc, đóng băng không trừ, quái bay bỏ qua.
- Ổ: đúng ba ổ, đúng 8 quái bầy, nở đúng giây 40 với máu còn lại, bị phá đúng lúc sắp nở.
- Kẻ trộm: quay đầu, bị hạ khi ôm lõi thì lõi về, thoát thì mất, mất đủ ba thì thua, không trừ máu tường.
- Thua vì hỏng việc: chữ đúng ở màn kết quả, không ghi "Tường thép đã vỡ", không có sao, vẫn tính một lượt thua cho lối thoát.
- Về bài giữ tường: hiện sau 5 lượt, không tốn lượt bỏ luật, tối đa 2 sao, còn nguyên sau khi đóng mở app.
- Thưởng làm tốt chỉ một lần mỗi bài. Bản lưu cũ mở được.
- Phát lại một trận mỗi việc ra cùng sao, máu tường và trạng thái việc. Bản ghi 9–16 ra như cũ.
- Ảnh chuẩn 412 × 915: mỗi việc một ảnh đang đánh, một ảnh Trinh sát, một ảnh thua vì hỏng việc.
- 160 quái và mỗi việc: một nhịp luật dưới 1 ms, vẽ sân không quá 900 lệnh.

## Quy tắc

- Tách nhánh mới từ main mới nhất, lấy tài liệu bằng `git checkout origin/docs/z-def-viec-khac -- docs/owner/z-def-viec-khac`. Một PR nháp vào main. Không tự merge, không push thẳng main, không force push.
- Phiên bản: xem `pubspec.yaml` trên main và các PR đang mở, lấy nấc minor kế tiếp và số build kế tiếp chưa ai dùng.
- Không thêm quyền Android, gọi mạng, thư viện hay âm thanh. Chữ trong game là tiếng Việt, câu ngắn.
- Mọi test cũ vẫn xanh. Sửa test nào thì ghi rõ lý do.
- Cập nhật `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md`, `docs/ROADMAP.md`.

## Báo lại khi xong

Số PR, commit, phiên bản, CI, các bảng đo so với mục "Phải đạt", số đã chỉnh, test đã sửa và điều chưa đạt.

# Câu lệnh cho Codex · Z def "Trùm ba hồi"

Repo `trungtn87/ai-petserve`, gói `packages/z_def`. Đọc `AGENTS.md`, `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md` trước. Cách tách nhánh ở `../cau-lenh.md`.

Cùng thư mục: `mob_mad.webp` là tranh trùm mới, `mau-trum-ba-hoi.png` là hình mẫu chụp từ bản thử chạy trong màn thật. Con số trong hình là ví dụ, lấy theo câu lệnh này.

**Mục tiêu:** trùm hiện sống khoảng 24 giây và đánh gần một kiểu từ đầu tới cuối. Bản này chia trùm thành ba hồi. Đầu hồi 2 và hồi 3 trùm nạp một đòn lớn, người chơi dồn sức chặn được. Khu Nhà máy có trùm riêng là Cỗ máy điên.

**Không làm:** Sinh tồn, Lái máy, thêm loại lõi trùm, dáng hồi 3 cho bốn trùm cũ, âm thanh, màn hướng dẫn. Không đổi máu quái thường, hệ số ba đợt cuối, tháp hay máy của khu.

## 1. Bật ở đâu

- Cờ mới `Game.bossActs`, mặc định tắt. `PlayScreen`, `Deputy` và bot chiến dịch bật. `AreaGame` và Lái máy luôn tắt.
- Có ở mọi bài trùm của chiến dịch, kể cả bài đã mở và đã lưu.
- **Cỗ máy điên** thay hình và chiêu của Nữ chúa khi khu là Nhà máy và từ Chương 12: `BossKind.zone(chapter) == 0 && chapter >= 12`. `scenario.bossKind` vẫn là `queen`.
- **Bẫy:** `BossKind` cũng là danh sách loại lõi, sổ trùm và huy hiệu. Đừng thêm giá trị vào enum đó. Thêm một cờ `mad` trong `Mother` và một hàm lấy tên, màu, tranh theo trùm đang đánh. Hạ Cỗ máy điên vẫn tính và rơi lõi Nữ chúa.

## 2. Ba hồi

- **Máu trùm ×1,6** khi bật cờ, tính trên `scenario.bossHealth` trước khi chia bộ phận.
- Còn **70%** máu thì sang hồi 2, còn **35%** thì sang hồi 3. Luật màng nhầy ở 70% và hở bụng ở 35% của Nữ chúa giữ nguyên.
- Vừa sang hồi mới thì trùm **nạp đòn lớn trong 7 giây**: đứng yên, không ra chiêu khác, không đào xuống, không đẻ thêm. Nạp vẫn chạy khi trùm bị đóng băng hay bị trói.
- **Chặn được** nếu trong 7 giây đó thân trùm mất thêm **24% máu tối đa** (Nữ chúa 20%, vì có màng nhầy). Tính từ máu lúc bắt đầu nạp. Trùm choáng 3 giây: đứng yên, không ra chiêu, nhận thêm 50% sát thương.
- **Không chặn được** thì đòn lớn đánh ra.
- Rớt qua cả hai mốc trong một lần nạp thì xong lần đầu mới nạp lần hai.
- Trùm đứng ở tường mà đang nạp hoặc choáng thì không đánh tường.

| Trùm | Đòn lớn | Thêm từ hồi 2 |
|---|---|---|
| **Cỗ máy điên** | **Húc tường:** tường mất 18% máu tối đa | Cứ 6 giây lao tới một hàng |
| **Mắt chúa** | **Tia khóa tháp:** ba tháp gây nhiều sát thương nhất ngừng bắn 4 giây | Sáu mắt con rụng ở 70% thay vì 50% |
| **Khổng lồ độc** | **Mưa độc:** tường mất 9%, hai tháp gây nhiều sát thương nhất ngừng bắn 4 giây | Ném vũng độc vào hai tháp thay vì một |
| **Chó ba đầu** | **Biển lửa:** tường mất 18% | Gọi 4 Kẻ chạy điên ở cột 2, 3, 5, 6 ngay lúc sang hồi, phun lửa mỗi 5 giây thay vì 6 |
| **Nữ chúa** | **Đẻ rộ:** 16 ấu thể ở cột 2–6 và 2 Gã khổng lồ ở cột 2 và 6 | Như nay |

- Tên gọi quái lấy theo `RobotType` đang có: Kẻ chạy điên là `runner`, ấu thể là `larva`, Gã khổng lồ là `heavy`.
- Đòn vào tường đi qua `_hurtWall(..., core)` để lá chắn và tường hai cổng vẫn đúng.
- **Cỗ máy điên:** hai cụm máy ở cột 3 và 5 dùng chỗ và máu của hai túi trứng. Phá một cụm thì thân mất 6% máu tối đa (không giết được trùm) và trùm choáng ít nhất 2 giây. Không có màng nhầy, không đứng nghỉ 6 giây ở mốc 70%, không dùng `queenMoves`. Vẫn đẻ quái mỗi 8 giây như Nữ chúa.
- Hồi 3 của mọi trùm giữ luật `exposed` hiện nay: đi nhanh gấp đôi, nhận gấp đôi sát thương (Mắt chúa và Chó ba đầu theo luật riêng đang có).

## 3. Gắn vào code

- Tệp mới `lib/core/boss_acts.dart`, `part` của `game.dart`. Kiểm mốc trong chỗ thân trùm vừa mất máu (`_updateMother`, `_hurtBoss`), đếm lùi trong `_factoryStep`.
- Khối gọn của bản thử, đặt lại tên cho hợp:

```dart
void _actHit(Mother m) {
  if (!bossActs || m.core.hp <= 0) return;
  if (m.casting) {
    if (m.core.hp <= m.castGoal) { m.castLeft = 0; m.stagger = 3 * hz; m.blocked++; }
    return;
  }
  if (m.act == 3 || m.core.hp * 100 > m.core.maxHp * (m.act == 1 ? 70 : 35)) return;
  m
    ..act += 1
    ..castLeft = 7 * hz
    ..castGoal = m.core.hp - m.core.maxHp * (m.kind == BossKind.queen && !m.mad ? 20 : 24) ~/ 100;
  for (final p in [m.core, ...m.pods]) { p.hidden = 0; }
}
```

- `Mother.kind` của Cỗ máy điên vẫn là `queen`, nên chỗ nào rẽ theo `kind == queen` phải xem lại cờ `mad`.
- **Bản ghi:** `'rules': 15`, lưu cờ `bossActs`. Bản ghi 14 trở xuống không có ba hồi, máu trùm như cũ.
- Bản lưu giữ schema 10, không thêm trường.
- **Bot và Máy đánh giúp** khi trùm đang nạp: bấm Không kích vào hàng của trùm, bấm máy của khu nếu thân trùm trong vùng, cho tháp với tới ngắm vào thân trùm và Bùng sức. Ngoài lúc nạp thì đánh như cũ. Để một cờ tắt phần này cho phép đo.

## 4. Giao diện

- **Thanh máu trùm** ở đầu sân, dưới hai nhãn bản đồ và thời tiết: tên, số hồi, hai vạch chia ở 70% và 35%. Màu đậm dần theo hồi. Khi có thanh này thì bỏ thanh nhỏ trên đầu thân trùm, giữ thanh của bộ phận.
- **Đang nạp:** phần máu cần bắn hết tô vàng ngay trên thanh. Quanh trùm có vòng đếm lùi. Dưới vòng ghi tên đòn, số giây còn lại và "Bắn thêm N để chặn". Trùm ở từ hàng 9 trở xuống thì chữ nằm trên vòng. Dòng nhắc dưới sân: "Chặn đòn lớn! Dồn Không kích, máy và Bùng sức vào trùm".
- **Chặn được:** chữ "Chặn được! Nhận thêm 50%", sao xoay trên đầu, rung nhẹ một lần. Không chặn được thì tường rung và rung mạnh hơn.
- **Lúc đòn đánh ra** phải nhìn thấy được: Húc tường lao xuống rồi về chỗ, Biển lửa phủ ngang tường, Tia khóa tháp nối từ mắt tới ba tháp, Mưa độc rơi xuống tường, Đẻ rộ nổ túi trứng. Vẽ bằng code, mỗi cái dưới 0,8 giây.
- Thân trùm vẽ sau các quái khác để không bị che.
- Màn ra mắt trùm, tên trên thanh trận, thẻ trùm ở màn Trinh sát và câu mách đều dùng tên và hình Cỗ máy điên khi đúng khu. Màu của nó là `#FFB02E`. Câu mách: "Phá hai cụm máy ở hai bên trước".
- Màn Trinh sát của bài trùm có thêm dòng: "Ba hồi · Đầu hồi 2 và 3 trùm nạp đòn lớn 7 giây, bắn mất 24% máu là chặn được" (Nữ chúa ghi 20%).
- Màn kết quả của bài trùm ghi "Chặn được 1/2 đòn lớn".
- Bật giảm hiệu ứng: không rung, không sao xoay, vòng đếm lùi và chữ vẫn còn.

### Tranh

`git mv` `mob_mad.webp` vào `packages/z_def/assets/art/`, thêm đúng mục này vào `assets/art/index.json`:

```json
{"mob_mad":{"engl":[235,873,83,132,81,60,420,420],"engl_x":[405,873,83,108,81,84,420,420],"engr":[320,873,83,131,256,60,420,420],"engr_x":[490,873,83,107,256,84,420,420],"mad_0":[940,293,233,287,94,82,420,420],"mad_1":[235,293,233,288,94,81,420,420],"mad_2":[705,0,233,289,94,80,420,420],"mad_3":[470,293,233,288,94,81,420,420],"mad_4":[0,584,233,287,94,82,420,420],"mad_5":[705,584,233,286,94,83,420,420],"mad_6":[0,873,233,285,94,84,420,420],"mad_7":[940,584,233,286,94,83,420,420],"madx_0":[0,0,233,291,94,78,420,420],"madx_1":[940,0,233,289,94,80,420,420],"madx_2":[0,293,233,289,94,80,420,420],"madx_3":[705,293,233,288,94,81,420,420],"madx_4":[235,584,233,287,94,82,420,420],"madx_5":[470,584,233,287,94,82,420,420],"madx_6":[470,0,233,290,94,79,420,420],"madx_7":[235,0,233,291,94,78,420,420]}}
```

- `mad_0..7` là hồi 1 và 2, `madx_0..7` là hồi 3. `engl`, `engr` là hai cụm máy còn chạy, `engl_x`, `engr_x` là đã phá.
- Mọi khung cùng cỡ 420, cùng tâm. Vẽ hai cụm máy trước rồi tới thân, bề rộng khoảng 3,7 ô. Đang nạp thì thân rung nhẹ sang hai bên.
- Thêm `mob_mad` vào `sheetsFor` khi đánh trùm này. Thêm 20 khung vào `phase12_test`, giới hạn riêng cho tấm này 180.000 byte.

## 5. Đã đo

Bản thử trên #128, cách đo như `test/fusion_measure.dart`, thắng ngay lần đầu.

| | #128 | Ba hồi |
|---|---:|---:|
| Bot thường, bài trùm Chương 12–60 (6 hạt) | 69,7% | 68,7% |
| Bot thường, bài thường Chương 12–60 (6 hạt) | 68,4% | 67,9% |
| Bot thường, bài trùm Chương 61–120 (2 hạt) | 40,0% | 39,2% |
| Bot giỏi, bài trùm (3 hạt) | 100% | 98,0% |
| Đội cố định, bài trùm (3 hạt) | 93,2% | 92,5% |
| Trùm sống, đội cố định | 39 giây | 42 giây |
| Bot thường chặn được, Chương 12–60 | | 84% |
| Bot thường không dồn vào trùm, chặn được (2 hạt) | | 64% |
| Bot thường không dồn vào trùm, thắng bài trùm (2 hạt) | | 65,3% (có dồn: 68,4%) |
| Bài kẹt | 0 | 0 |

Các số Chương 12–60 của bot thường và đội cố định đo khi tháp bị khóa 6 giây. Chương 61–120 và bot giỏi đo đúng 4 giây như bảng ở mục 2.

**Phải đạt**, ít nhất 3 hạt:

- Bài trùm và bài thường: mỗi nhóm bot lệch so với #128 không quá 3 điểm.
- Bot thường chặn 65–90% số đòn. Bot tắt phần dồn vào trùm chặn ít hơn ít nhất 10 điểm.
- Không bài nào kẹt tới Chương 120. Mọi trận đều kết thúc. Số đợt Đánh tiếp lệch không quá 0,5.
- In kết quả riêng từng trùm.

**Nếu lệch,** chỉnh mức chặn (18–28%) rồi tới máu trùm (×1,4–1,8). Cần hơn thế thì dừng và báo trong PR.

## 6. Test

- Mốc 70% và 35%, mỗi mốc đúng một lần nạp, kể cả khi một phát đánh qua cả hai mốc.
- Chặn đúng mức, thiếu 1 máu thì không chặn. Hết 7 giây thì đòn đánh ra đúng một lần. Trùm chết lúc đang nạp thì không đánh ra.
- Từng đòn lớn: đúng máu tường, đúng tháp bị khóa, đúng số quái gọi ra. Có lá chắn và tường hai cổng.
- Choáng: đứng yên, nhận thêm 50%, không ra chiêu.
- Cỗ máy điên: đúng khu và chương, hai cụm máy, lao mỗi 6 giây ở hồi 2, không có màng nhầy, rơi lõi Nữ chúa, sổ trùm và huy hiệu không đổi.
- Sinh tồn và Lái máy: không có hồi, máu trùm như cũ.
- Phát lại một trận mỗi trùm ra cùng sao, máu tường và số đòn chặn. Bản ghi 9–14 ra đúng như cũ. Bật cờ tắt thì mọi test trùm cũ giữ nguyên.
- Ảnh chuẩn 412 × 915: Cỗ máy điên ở hồi 1, đang nạp, vừa chặn, hồi 3. Mỗi trùm còn lại một ảnh đang nạp.
- 160 quái và trùm đang nạp: một nhịp luật dưới 1 ms, vẽ sân không quá 900 lệnh.

## Quy tắc

- Không thêm quyền Android, gọi mạng, thư viện hay âm thanh. Chữ trong game là tiếng Việt, câu ngắn.
- Mọi test cũ vẫn xanh. Chỉ sửa ảnh chuẩn của bài trùm chiến dịch và số khung tranh, ghi rõ đã sửa test nào.
- Cập nhật `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md`, `docs/ROADMAP.md`.
- PR nháp, không tự merge.
